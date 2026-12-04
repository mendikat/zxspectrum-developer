using System.IO.Compression;
using System.Text;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Snapshots;

/// <summary>
/// .szx snapshots (ZX-State, used by Fuse, Spectaculator, ZXSpin...): an 8-byte header followed by blocks
/// of id (4 letters) + length + data. Only the registers (Z80R), the ULA (SPCR) and the RAM pages (RAMP,
/// usually zlib-compressed) matter for a 48K; any other block is skipped.
/// </summary>
public static class SzxSnapshot
{
    private const byte MajorVersion = 1, MinorVersion = 4;
    private const int HeaderSize = 8, PageSize = 0x4000;
    private const int Z80RegsSize = 37;
    private const ushort PageCompressed = 1;
    private const byte FlagHalted = 2;

    private static readonly string[] Machines =
    [
        "16K", "48K", "128K", "+2", "+2A", "+3", "+3e", "Pentagon 128", "TC2048", "TC2068",
        "Scorpion", "SE", "TS2068", "Pentagon 512", "Pentagon 1024", "48K NTSC", "128Ke",
    ];

    public static SnapshotFile Read(byte[] data)
    {
        if (data.Length < HeaderSize || Encoding.ASCII.GetString(data, 0, 4) != "ZXST")
            throw new InvalidDataException(Loc.T("No es un archivo .szx (falta la firma ZXST).", "It is not a .szx file (the ZXST signature is missing)."));

        int machine = data[6];
        string hardware = machine < Machines.Length ? Machines[machine] : Loc.T($"máquina {machine}", $"machine {machine}");
        bool is48K = machine is 0 or 1 or 8 or 15; // 16K, 48K, TC2048 and 48K NTSC have the 48K memory map

        byte[]? regs = null;
        int border = 7;
        byte port7ffd = 0;
        var pages = new Dictionary<int, byte[]>();

        int i = HeaderSize;
        while (i + 8 <= data.Length)
        {
            string id = Encoding.ASCII.GetString(data, i, 4);
            long size = BitConverter.ToUInt32(data, i + 4);
            int start = i + 8;
            if (start + size > data.Length)
                throw new InvalidDataException(Loc.T($"El bloque {id.TrimEnd('\0')} del .szx está incompleto.", $"The {id.TrimEnd('\0')} block of the .szx is incomplete."));
            var block = data.AsSpan(start, (int)size);

            switch (id)
            {
                case "Z80R" when size >= Z80RegsSize - 2: // version 1.3 had no MEMPTR
                    regs = block.ToArray();
                    break;
                case "SPCR" when size >= 2:
                    border = block[0] & 7;
                    port7ffd = block[1];
                    break;
                case "RAMP" when size >= 3:
                    int flags = block[0] | block[1] << 8;
                    pages[block[2]] = (flags & PageCompressed) != 0 ? Inflate(block[3..]) : block[3..].ToArray();
                    if (pages[block[2]].Length < PageSize)
                        throw new InvalidDataException(Loc.T($"La página de memoria {block[2]} del .szx está incompleta.", $"Memory page {block[2]} of the .szx is incomplete."));
                    break;
            }
            i = start + (int)size;
        }

        if (regs == null) throw new InvalidDataException(Loc.T("El .szx no tiene los registros del Z80 (bloque Z80R).", "The .szx has no Z80 registers (Z80R block)."));

        // What the CPU sees: page 5 at 0x4000, page 2 at 0x8000, and page 0 (48K) or the paged one (128K) at 0xC000.
        var memory = SnapshotFile.NewImage();
        CopyPage(pages, 5, memory, 0x4000, required: true);
        CopyPage(pages, 2, memory, 0x8000, required: machine != 0);
        CopyPage(pages, is48K ? 0 : port7ffd & 7, memory, 0xC000, required: machine != 0);

        var state = new MachineSnapshot(
            memory,
            AF: Word(regs, 0), BC: Word(regs, 2), DE: Word(regs, 4), HL: Word(regs, 6),
            AFAlt: Word(regs, 8), BCAlt: Word(regs, 10), DEAlt: Word(regs, 12), HLAlt: Word(regs, 14),
            IX: Word(regs, 16), IY: Word(regs, 18), SP: Word(regs, 20), PC: Word(regs, 22),
            I: regs[24], R: regs[25], IFF1: regs[26] != 0, IFF2: regs[27] != 0,
            InterruptMode: regs[28] & 3,
            Halted: (regs[34] & FlagHalted) != 0,
            BorderColor: border);

        return new SnapshotFile
        {
            Memory = memory,
            State = state,
            Format = $".szx v{data[4]}.{data[5]}",
            Hardware = hardware,
            Is128K = !is48K,
        };
    }

    /// <summary>Writes a 48K snapshot with its three RAM pages compressed.</summary>
    public static byte[] Write(MachineSnapshot s)
    {
        using var output = new MemoryStream();
        output.Write("ZXST"u8);
        output.Write([MajorVersion, MinorVersion, 1 /* 48K */, 0]);

        var creator = new byte[36];
        Encoding.ASCII.GetBytes("ZX Developer").CopyTo(creator, 0);
        var version = typeof(SzxSnapshot).Assembly.GetName().Version;
        SetWord(creator, 32, (ushort)(version?.Major ?? 1));
        SetWord(creator, 34, (ushort)(version?.Minor ?? 0));
        WriteBlock(output, "CRTR", creator);

        var regs = new byte[Z80RegsSize];
        SetWord(regs, 0, s.AF); SetWord(regs, 2, s.BC); SetWord(regs, 4, s.DE); SetWord(regs, 6, s.HL);
        SetWord(regs, 8, s.AFAlt); SetWord(regs, 10, s.BCAlt); SetWord(regs, 12, s.DEAlt); SetWord(regs, 14, s.HLAlt);
        SetWord(regs, 16, s.IX); SetWord(regs, 18, s.IY); SetWord(regs, 20, s.SP); SetWord(regs, 22, s.PC);
        regs[24] = s.I;
        regs[25] = s.R;
        regs[26] = (byte)(s.IFF1 ? 1 : 0);
        regs[27] = (byte)(s.IFF2 ? 1 : 0);
        regs[28] = (byte)s.InterruptMode;
        // 29-32: T-states since the interrupt (0: at the start of a frame); 33: interrupt length (0 = default).
        regs[34] = (byte)(s.Halted ? FlagHalted : 0);
        WriteBlock(output, "Z80R", regs);

        var ula = new byte[8];
        ula[0] = (byte)(s.BorderColor & 7);
        ula[3] = (byte)(s.BorderColor & 7); // last value written to port 0xFE
        WriteBlock(output, "SPCR", ula);

        foreach (var (page, address) in new[] { (5, 0x4000), (2, 0x8000), (0, 0xC000) })
        {
            using var block = new MemoryStream();
            block.Write([(byte)PageCompressed, 0, (byte)page]);
            using (var zlib = new ZLibStream(block, CompressionLevel.Optimal, leaveOpen: true))
                zlib.Write(s.Memory, address, PageSize);
            WriteBlock(output, "RAMP", block.ToArray());
        }
        return output.ToArray();
    }

    private static void CopyPage(Dictionary<int, byte[]> pages, int page, byte[] memory, int address, bool required)
    {
        if (pages.TryGetValue(page, out var bytes)) Array.Copy(bytes, 0, memory, address, PageSize);
        else if (required)
            throw new InvalidDataException(Loc.T($"Falta la página de memoria {page} en el .szx.", $"Memory page {page} is missing from the .szx."));
    }

    private static byte[] Inflate(ReadOnlySpan<byte> compressed)
    {
        try
        {
            using var zlib = new ZLibStream(new MemoryStream(compressed.ToArray()), CompressionMode.Decompress);
            using var result = new MemoryStream(PageSize);
            zlib.CopyTo(result);
            return result.ToArray();
        }
        catch (InvalidDataException)
        {
            throw new InvalidDataException(Loc.T("Una página de memoria del .szx está dañada.", "A memory page of the .szx is damaged."));
        }
    }

    private static void WriteBlock(Stream output, string id, byte[] data)
    {
        output.Write(Encoding.ASCII.GetBytes(id));
        output.Write(BitConverter.GetBytes((uint)data.Length));
        output.Write(data);
    }

    private static ushort Word(byte[] data, int offset) => (ushort)(data[offset] | data[offset + 1] << 8);

    private static void SetWord(byte[] data, int offset, ushort value)
    {
        data[offset] = (byte)value;
        data[offset + 1] = (byte)(value >> 8);
    }
}

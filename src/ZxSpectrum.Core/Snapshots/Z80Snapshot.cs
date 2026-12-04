using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Snapshots;

/// <summary>
/// .z80 snapshots (versions 1, 2 and 3), as documented at worldofspectrum.org/faq/reference/z80format.htm.
/// </summary>
public static class Z80Snapshot
{
    private const int RamSize = 0xC000;

    public static SnapshotFile Read(byte[] data)
    {
        if (data.Length < 30) throw new InvalidDataException(Loc.T("El archivo .z80 es demasiado corto.", "The .z80 file is too short."));

        byte flags = data[12] == 0xFF ? (byte)1 : data[12];
        ushort pc = Word(data, 6);
        int version = 1;
        int hardwareMode = 0;
        byte port7ffd = 0;
        int offset = 30;

        if (pc == 0)
        {
            int extraLength = Word(data, 30);
            version = extraLength == 23 ? 2 : 3;
            pc = Word(data, 32);
            hardwareMode = data[34];
            port7ffd = data[35];
            offset = 32 + extraLength;
        }

        bool is128K = version == 2 ? hardwareMode is 3 or 4 : hardwareMode >= 4;
        string hardware = DescribeHardware(version, hardwareMode);

        var memory = SnapshotFile.NewImage();
        if (version == 1)
        {
            byte[] ram = (flags & 0x20) != 0
                ? Decompress(data, offset, data.Length - offset, RamSize)
                : data.AsSpan(offset, Math.Min(RamSize, data.Length - offset)).ToArray();
            if (ram.Length < RamSize) throw new InvalidDataException(Loc.T("El archivo .z80 está incompleto.", "The .z80 file is incomplete."));
            Array.Copy(ram, 0, memory, 0x4000, RamSize);
        }
        else
        {
            var pages = ReadPages(data, offset);
            if (is128K)
            {
                // What the CPU sees: bank 5 at 0x4000, bank 2 at 0x8000, paged bank at 0xC000 (page = bank + 3).
                CopyPage(pages, 5 + 3, memory, 0x4000);
                CopyPage(pages, 2 + 3, memory, 0x8000);
                CopyPage(pages, (port7ffd & 7) + 3, memory, 0xC000);
            }
            else
            {
                CopyPage(pages, 8, memory, 0x4000);
                CopyPage(pages, 4, memory, 0x8000);
                CopyPage(pages, 5, memory, 0xC000);
            }
        }

        var state = new MachineSnapshot(
            memory,
            AF: (ushort)(data[0] << 8 | data[1]),
            BC: Word(data, 2),
            DE: Word(data, 13),
            HL: Word(data, 4),
            AFAlt: (ushort)(data[21] << 8 | data[22]),
            BCAlt: Word(data, 15),
            DEAlt: Word(data, 17),
            HLAlt: Word(data, 19),
            IX: Word(data, 25),
            IY: Word(data, 23),
            SP: Word(data, 8),
            PC: pc,
            I: data[10],
            R: (byte)((data[11] & 0x7F) | ((flags & 1) << 7)),
            IFF1: data[27] != 0,
            IFF2: data[28] != 0,
            InterruptMode: data[29] & 3,
            Halted: false,
            BorderColor: (flags >> 1) & 7);

        return new SnapshotFile
        {
            Memory = memory,
            State = state,
            Format = $".z80 v{version}",
            Hardware = hardware,
            Is128K = is128K,
        };
    }

    /// <summary>Writes a 48K snapshot in version 3 format with compressed pages.</summary>
    public static byte[] Write(MachineSnapshot s)
    {
        var output = new List<byte>();
        byte[] header = new byte[30];
        header[0] = (byte)(s.AF >> 8);
        header[1] = (byte)s.AF;
        SetWord(header, 2, s.BC);
        SetWord(header, 4, s.HL);
        SetWord(header, 6, 0); // version 2+ marker
        SetWord(header, 8, s.SP);
        header[10] = s.I;
        header[11] = (byte)(s.R & 0x7F);
        header[12] = (byte)((s.R >> 7) | ((s.BorderColor & 7) << 1));
        SetWord(header, 13, s.DE);
        SetWord(header, 15, s.BCAlt);
        SetWord(header, 17, s.DEAlt);
        SetWord(header, 19, s.HLAlt);
        header[21] = (byte)(s.AFAlt >> 8);
        header[22] = (byte)s.AFAlt;
        SetWord(header, 23, s.IY);
        SetWord(header, 25, s.IX);
        header[27] = (byte)(s.IFF1 ? 1 : 0);
        header[28] = (byte)(s.IFF2 ? 1 : 0);
        header[29] = (byte)(s.InterruptMode & 3);
        output.AddRange(header);

        byte[] extra = new byte[2 + 54];
        SetWord(extra, 0, 54);
        SetWord(extra, 2, s.PC);
        extra[4] = 0; // 48K
        output.AddRange(extra);

        foreach (var (page, address) in new[] { (8, 0x4000), (4, 0x8000), (5, 0xC000) })
        {
            byte[] compressed = Compress(s.Memory.AsSpan(address, 0x4000));
            output.Add((byte)compressed.Length);
            output.Add((byte)(compressed.Length >> 8));
            output.Add((byte)page);
            output.AddRange(compressed);
        }
        return [.. output];
    }

    /// <summary>ED ED n b = n copies of b. Runs of 5+ bytes, or 2+ of ED, are encoded; the byte after a lone ED is literal.</summary>
    public static byte[] Compress(ReadOnlySpan<byte> data)
    {
        var output = new List<byte>(data.Length);
        int i = 0;
        while (i < data.Length)
        {
            byte b = data[i];
            int run = 1;
            while (i + run < data.Length && data[i + run] == b && run < 255) run++;

            if (run >= 5 || (b == 0xED && run >= 2))
            {
                output.AddRange([0xED, 0xED, (byte)run, b]);
                i += run;
            }
            else if (b == 0xED)
            {
                output.Add(0xED);
                i++;
                if (i < data.Length) output.Add(data[i++]); // never start a block right after a lone ED
            }
            else
            {
                output.Add(b);
                i++;
            }
        }
        return [.. output];
    }

    public static byte[] Decompress(byte[] data, int offset, int length, int maxOutput)
    {
        var output = new List<byte>(maxOutput);
        int end = offset + length;
        int i = offset;
        while (i < end && output.Count < maxOutput)
        {
            if (data[i] == 0xED && i + 3 < end && data[i + 1] == 0xED)
            {
                int count = data[i + 2];
                byte value = data[i + 3];
                for (int n = 0; n < count; n++) output.Add(value);
                i += 4;
            }
            else
            {
                output.Add(data[i++]);
            }
        }
        if (output.Count > maxOutput) output.RemoveRange(maxOutput, output.Count - maxOutput);
        return [.. output];
    }

    private static Dictionary<int, byte[]> ReadPages(byte[] data, int offset)
    {
        var pages = new Dictionary<int, byte[]>();
        int i = offset;
        while (i + 3 <= data.Length)
        {
            int length = Word(data, i);
            int page = data[i + 2];
            i += 3;
            byte[] content;
            if (length == 0xFFFF)
            {
                if (i + 0x4000 > data.Length) throw new InvalidDataException(Loc.T("Página de memoria incompleta en el .z80.", "Incomplete memory page in the .z80."));
                content = data.AsSpan(i, 0x4000).ToArray();
                i += 0x4000;
            }
            else
            {
                if (i + length > data.Length) throw new InvalidDataException(Loc.T("Página de memoria incompleta en el .z80.", "Incomplete memory page in the .z80."));
                content = Decompress(data, i, length, 0x4000);
                i += length;
            }
            pages[page] = content;
        }
        return pages;
    }

    private static void CopyPage(Dictionary<int, byte[]> pages, int page, byte[] memory, int address)
    {
        if (!pages.TryGetValue(page, out var content))
            throw new InvalidDataException(Loc.T($"Falta la página de memoria {page} en el .z80.", $"Memory page {page} is missing from the .z80."));
        Array.Copy(content, 0, memory, address, Math.Min(content.Length, 0x4000));
    }

    private static string DescribeHardware(int version, int mode)
    {
        if (version == 1) return "48K";
        if (version == 2)
            return mode switch { 0 => "48K", 1 => "48K + Interface 1", 2 => "SamRam", 3 => "128K", 4 => "128K + Interface 1", _ => Loc.T($"modo {mode}", $"mode {mode}") };
        return mode switch
        {
            0 => "48K", 1 => "48K + Interface 1", 2 => "SamRam", 3 => "48K + MGT",
            4 => "128K", 5 => "128K + Interface 1", 6 => "128K + MGT", 7 => "+3", 9 => "Pentagon",
            12 => "+2", 13 => "+2A", _ => Loc.T($"modo {mode}", $"mode {mode}"),
        };
    }

    private static ushort Word(byte[] data, int offset) => (ushort)(data[offset] | data[offset + 1] << 8);

    private static void SetWord(byte[] data, int offset, ushort value)
    {
        data[offset] = (byte)value;
        data[offset + 1] = (byte)(value >> 8);
    }
}

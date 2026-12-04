using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Snapshots;

/// <summary>.sna snapshots: 27-byte header + 48 KB of RAM (128K files add more banks after it).</summary>
public static class SnaSnapshot
{
    private const int HeaderSize = 27;
    private const int Size48K = HeaderSize + 0xC000;

    public static SnapshotFile Read(byte[] data)
    {
        if (data.Length < Size48K) throw new InvalidDataException(Loc.T("El archivo .sna es demasiado corto.", "The .sna file is too short."));
        bool is128K = data.Length > Size48K;

        var memory = SnapshotFile.NewImage();
        // For 128K files the first 48 KB are banks 5, 2 and the paged bank: exactly what the CPU sees.
        Array.Copy(data, HeaderSize, memory, 0x4000, 0xC000);

        ushort sp = Word(data, 23);
        ushort pc;
        if (is128K)
        {
            pc = Word(data, Size48K);
        }
        else
        {
            // 48K .sna keeps PC on the stack (it is resumed with RETN).
            pc = (ushort)(memory[sp] | memory[(ushort)(sp + 1)] << 8);
            sp += 2;
        }

        var state = new MachineSnapshot(
            memory,
            AF: Word(data, 21), BC: Word(data, 13), DE: Word(data, 11), HL: Word(data, 9),
            AFAlt: Word(data, 7), BCAlt: Word(data, 5), DEAlt: Word(data, 3), HLAlt: Word(data, 1),
            IX: Word(data, 17), IY: Word(data, 15), SP: sp, PC: pc,
            I: data[0], R: data[20],
            IFF1: (data[19] & 0x04) != 0, IFF2: (data[19] & 0x04) != 0,
            InterruptMode: data[25] & 3, Halted: false, BorderColor: data[26] & 7);

        return new SnapshotFile
        {
            Memory = memory,
            State = state,
            Format = ".sna",
            Hardware = is128K ? "128K" : "48K",
            Is128K = is128K,
        };
    }

    public static byte[] Write(MachineSnapshot s)
    {
        var memory = (byte[])s.Memory.Clone();
        ushort sp = (ushort)(s.SP - 2);
        memory[sp] = (byte)s.PC;
        memory[(ushort)(sp + 1)] = (byte)(s.PC >> 8);

        var data = new byte[Size48K];
        data[0] = s.I;
        SetWord(data, 1, s.HLAlt); SetWord(data, 3, s.DEAlt); SetWord(data, 5, s.BCAlt); SetWord(data, 7, s.AFAlt);
        SetWord(data, 9, s.HL); SetWord(data, 11, s.DE); SetWord(data, 13, s.BC);
        SetWord(data, 15, s.IY); SetWord(data, 17, s.IX);
        data[19] = (byte)(s.IFF2 ? 0x04 : 0);
        data[20] = s.R;
        SetWord(data, 21, s.AF);
        SetWord(data, 23, sp);
        data[25] = (byte)s.InterruptMode;
        data[26] = (byte)s.BorderColor;
        Array.Copy(memory, 0x4000, data, HeaderSize, 0xC000);
        return data;
    }

    private static ushort Word(byte[] data, int offset) => (ushort)(data[offset] | data[offset + 1] << 8);

    private static void SetWord(byte[] data, int offset, ushort value)
    {
        data[offset] = (byte)value;
        data[offset + 1] = (byte)(value >> 8);
    }
}

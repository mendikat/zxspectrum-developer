using System.Numerics;

namespace ZxSpectrum.Core.Cpu;

/// <summary>
/// Zilog Z80 CPU. Instruction-level emulation with documented and the most
/// common undocumented behaviour (IXH/IXL, SLL, DDCB register copies, X/Y flags).
/// Timing is per instruction (no memory contention).
/// </summary>
public sealed partial class Z80
{
    public const byte FlagC = 0x01, FlagN = 0x02, FlagPV = 0x04, Flag3 = 0x08,
                      FlagH = 0x10, Flag5 = 0x20, FlagZ = 0x40, FlagS = 0x80;

    private const byte FlagsXY = Flag3 | Flag5;

    private static readonly byte[] Sz53 = new byte[256];
    private static readonly byte[] Sz53p = new byte[256];

    static Z80()
    {
        for (int i = 0; i < 256; i++)
        {
            byte sz53 = (byte)(i & (FlagS | Flag5 | Flag3));
            if (i == 0) sz53 |= FlagZ;
            byte parity = (BitOperations.PopCount((uint)i) & 1) == 0 ? FlagPV : (byte)0;
            Sz53[i] = sz53;
            Sz53p[i] = (byte)(sz53 | parity);
        }
    }

    private readonly IZ80Bus _bus;

    public byte A, F, B, C, D, E, H, L;
    public ushort AFAlt, BCAlt, DEAlt, HLAlt;
    public ushort IX, IY, SP, PC;
    public byte I, R;
    public bool IFF1, IFF2;
    public int InterruptMode;
    public bool Halted;
    public long TStates;

    private bool _eiJustExecuted;
    private int _index; // 0 = HL, 1 = IX, 2 = IY (active DD/FD prefix)

    public Z80(IZ80Bus bus) => _bus = bus;

    public ushort AF { get => (ushort)(A << 8 | F); set { A = (byte)(value >> 8); F = (byte)value; } }
    public ushort BC { get => (ushort)(B << 8 | C); set { B = (byte)(value >> 8); C = (byte)value; } }
    public ushort DE { get => (ushort)(D << 8 | E); set { D = (byte)(value >> 8); E = (byte)value; } }
    public ushort HL { get => (ushort)(H << 8 | L); set { H = (byte)(value >> 8); L = (byte)value; } }

    public void Reset()
    {
        PC = 0;
        SP = 0xFFFF;
        AF = 0xFFFF;
        BC = DE = HL = 0;
        AFAlt = BCAlt = DEAlt = HLAlt = 0;
        IX = IY = 0;
        I = R = 0;
        IFF1 = IFF2 = false;
        InterruptMode = 0;
        Halted = false;
        _eiJustExecuted = false;
        TStates = 0;
    }

    /// <summary>Requests a maskable interrupt. Returns true if the CPU accepted it.</summary>
    public bool Interrupt(byte dataBus = 0xFF)
    {
        if (!IFF1 || _eiJustExecuted) return false;
        Halted = false;
        IFF1 = IFF2 = false;
        IncrementR();
        Push(PC);
        if (InterruptMode == 2)
        {
            PC = ReadWord((ushort)(I << 8 | dataBus));
            TStates += 19;
        }
        else
        {
            PC = 0x0038;
            TStates += 13;
        }
        return true;
    }

    public void NonMaskableInterrupt()
    {
        Halted = false;
        IFF1 = false;
        IncrementR();
        Push(PC);
        PC = 0x0066;
        TStates += 11;
    }

    /// <summary>Executes one instruction and returns the T-states it took.</summary>
    public int Step()
    {
        long start = TStates;
        _eiJustExecuted = false;

        if (Halted)
        {
            IncrementR();
            TStates += 4;
            return 4;
        }

        _index = 0;
        byte op = FetchOpcode();
        while (op is 0xDD or 0xFD)
        {
            _index = op == 0xDD ? 1 : 2;
            TStates += 4;
            op = FetchOpcode();
        }

        switch (op)
        {
            case 0xCB:
                if (_index == 0) ExecuteCB(FetchOpcode());
                else ExecuteIndexCB();
                break;
            case 0xED:
                _index = 0;
                ExecuteED(FetchOpcode());
                break;
            default:
                ExecuteMain(op);
                break;
        }

        return (int)(TStates - start);
    }

    /// <summary>Executes a RET without fetching an opcode (used by ROM traps).</summary>
    public void ForceReturn()
    {
        PC = Pop();
        TStates += 10;
    }

    // ----- Bus helpers -------------------------------------------------------

    private void IncrementR() => R = (byte)((R & 0x80) | ((R + 1) & 0x7F));

    private byte FetchOpcode()
    {
        byte b = _bus.ReadMemory(PC++);
        IncrementR();
        return b;
    }

    private byte Fetch() => _bus.ReadMemory(PC++);

    private ushort FetchWord()
    {
        byte lo = Fetch();
        byte hi = Fetch();
        return (ushort)(hi << 8 | lo);
    }

    private byte Read(ushort address) => _bus.ReadMemory(address);
    private void Write(ushort address, byte value) => _bus.WriteMemory(address, value);

    private ushort ReadWord(ushort address) =>
        (ushort)(Read(address) | Read((ushort)(address + 1)) << 8);

    private void WriteWord(ushort address, ushort value)
    {
        Write(address, (byte)value);
        Write((ushort)(address + 1), (byte)(value >> 8));
    }

    private void Push(ushort value)
    {
        SP -= 2;
        WriteWord(SP, value);
    }

    private ushort Pop()
    {
        ushort v = ReadWord(SP);
        SP += 2;
        return v;
    }

    // ----- Register helpers (with DD/FD substitution) -------------------------

    private ushort IndexRegister
    {
        get => _index switch { 1 => IX, 2 => IY, _ => HL };
        set
        {
            switch (_index)
            {
                case 1: IX = value; break;
                case 2: IY = value; break;
                default: HL = value; break;
            }
        }
    }

    /// <summary>Address for an (HL) operand; (IX+d)/(IY+d) when prefixed.</summary>
    private ushort OperandAddress()
    {
        if (_index == 0) return HL;
        sbyte d = (sbyte)Fetch();
        TStates += 8;
        return (ushort)(IndexRegister + d);
    }

    private byte GetReg8(int r) => r switch
    {
        0 => B, 1 => C, 2 => D, 3 => E,
        4 => _index == 0 ? H : (byte)(IndexRegister >> 8),
        5 => _index == 0 ? L : (byte)IndexRegister,
        7 => A,
        _ => throw new InvalidOperationException()
    };

    private void SetReg8(int r, byte v)
    {
        switch (r)
        {
            case 0: B = v; break;
            case 1: C = v; break;
            case 2: D = v; break;
            case 3: E = v; break;
            case 4:
                if (_index == 0) H = v; else IndexRegister = (ushort)(v << 8 | (IndexRegister & 0xFF));
                break;
            case 5:
                if (_index == 0) L = v; else IndexRegister = (ushort)((IndexRegister & 0xFF00) | v);
                break;
            case 7: A = v; break;
            default: throw new InvalidOperationException();
        }
    }

    private byte GetReg8Plain(int r) => r switch
    {
        0 => B, 1 => C, 2 => D, 3 => E, 4 => H, 5 => L, 7 => A,
        _ => throw new InvalidOperationException()
    };

    private void SetReg8Plain(int r, byte v)
    {
        switch (r)
        {
            case 0: B = v; break;
            case 1: C = v; break;
            case 2: D = v; break;
            case 3: E = v; break;
            case 4: H = v; break;
            case 5: L = v; break;
            case 7: A = v; break;
            default: throw new InvalidOperationException();
        }
    }

    private ushort GetRP(int p) => p switch { 0 => BC, 1 => DE, 2 => IndexRegister, _ => SP };

    private void SetRP(int p, ushort v)
    {
        switch (p)
        {
            case 0: BC = v; break;
            case 1: DE = v; break;
            case 2: IndexRegister = v; break;
            default: SP = v; break;
        }
    }

    private ushort GetRP2(int p) => p == 3 ? AF : GetRP(p);

    private void SetRP2(int p, ushort v)
    {
        if (p == 3) AF = v; else SetRP(p, v);
    }

    private bool Condition(int cc) => cc switch
    {
        0 => (F & FlagZ) == 0,
        1 => (F & FlagZ) != 0,
        2 => (F & FlagC) == 0,
        3 => (F & FlagC) != 0,
        4 => (F & FlagPV) == 0,
        5 => (F & FlagPV) != 0,
        6 => (F & FlagS) == 0,
        _ => (F & FlagS) != 0,
    };

    // ----- ALU ----------------------------------------------------------------

    private void Alu(int op, byte v)
    {
        switch (op)
        {
            case 0: A = Add8(A, v, 0); break;
            case 1: A = Add8(A, v, F & FlagC); break;
            case 2: A = Sub8(A, v, 0); break;
            case 3: A = Sub8(A, v, F & FlagC); break;
            case 4: A &= v; F = (byte)(Sz53p[A] | FlagH); break;
            case 5: A ^= v; F = Sz53p[A]; break;
            case 6: A |= v; F = Sz53p[A]; break;
            default:
                Sub8(A, v, 0);
                F = (byte)((F & ~FlagsXY) | (v & FlagsXY));
                break;
        }
    }

    private byte Add8(byte a, byte v, int carry)
    {
        int r = a + v + carry;
        F = (byte)(Sz53[r & 0xFF] | ((r >> 8) & FlagC) | ((a ^ v ^ r) & FlagH) |
                   (((a ^ ~v) & (a ^ r) & 0x80) != 0 ? FlagPV : 0));
        return (byte)r;
    }

    private byte Sub8(byte a, byte v, int carry)
    {
        int r = a - v - carry;
        F = (byte)(Sz53[r & 0xFF] | FlagN | ((r >> 8) & FlagC) | ((a ^ v ^ r) & FlagH) |
                   (((a ^ v) & (a ^ r) & 0x80) != 0 ? FlagPV : 0));
        return (byte)r;
    }

    private byte Inc8(byte v)
    {
        byte r = (byte)(v + 1);
        F = (byte)((F & FlagC) | Sz53[r] | (v == 0x7F ? FlagPV : 0) | ((r & 0x0F) == 0 ? FlagH : 0));
        return r;
    }

    private byte Dec8(byte v)
    {
        byte r = (byte)(v - 1);
        F = (byte)((F & FlagC) | FlagN | Sz53[r] | (v == 0x80 ? FlagPV : 0) | ((v & 0x0F) == 0 ? FlagH : 0));
        return r;
    }

    private ushort Add16(ushort a, ushort b)
    {
        int r = a + b;
        F = (byte)((F & (FlagS | FlagZ | FlagPV)) | ((r >> 16) & FlagC) |
                   ((r >> 8) & FlagsXY) | (((a ^ b ^ r) >> 8) & FlagH));
        return (ushort)r;
    }

    private ushort Adc16(ushort a, ushort b)
    {
        int r = a + b + (F & FlagC);
        F = (byte)(((r >> 16) & FlagC) | (((a ^ b ^ r) >> 8) & FlagH) |
                   (((a ^ ~b) & (a ^ r) & 0x8000) != 0 ? FlagPV : 0) |
                   ((r >> 8) & (FlagS | FlagsXY)) | ((r & 0xFFFF) == 0 ? FlagZ : 0));
        return (ushort)r;
    }

    private ushort Sbc16(ushort a, ushort b)
    {
        int r = a - b - (F & FlagC);
        F = (byte)(FlagN | ((r >> 16) & FlagC) | (((a ^ b ^ r) >> 8) & FlagH) |
                   (((a ^ b) & (a ^ r) & 0x8000) != 0 ? FlagPV : 0) |
                   ((r >> 8) & (FlagS | FlagsXY)) | ((r & 0xFFFF) == 0 ? FlagZ : 0));
        return (ushort)r;
    }

    private byte Rotate(int op, byte v)
    {
        int carry;
        int r;
        switch (op)
        {
            case 0: carry = v >> 7; r = (v << 1) | carry; break;              // RLC
            case 1: carry = v & 1; r = (v >> 1) | (carry << 7); break;        // RRC
            case 2: carry = v >> 7; r = (v << 1) | (F & FlagC); break;        // RL
            case 3: carry = v & 1; r = (v >> 1) | ((F & FlagC) << 7); break;  // RR
            case 4: carry = v >> 7; r = v << 1; break;                        // SLA
            case 5: carry = v & 1; r = (v >> 1) | (v & 0x80); break;          // SRA
            case 6: carry = v >> 7; r = (v << 1) | 1; break;                  // SLL (undocumented)
            default: carry = v & 1; r = v >> 1; break;                        // SRL
        }
        byte result = (byte)r;
        F = (byte)(Sz53p[result] | carry);
        return result;
    }

    private void Bit(int bit, byte v)
    {
        bool zero = (v & (1 << bit)) == 0;
        F = (byte)((F & FlagC) | FlagH | (v & FlagsXY) |
                   (zero ? FlagZ | FlagPV : 0) |
                   (bit == 7 && !zero ? FlagS : 0));
    }

    private void Daa()
    {
        int a = A;
        int correction = 0;
        bool carry = (F & FlagC) != 0;
        bool halfCarry;
        if ((F & FlagH) != 0 || (a & 0x0F) > 9) correction |= 0x06;
        if (carry || a > 0x99) { correction |= 0x60; carry = true; }
        if ((F & FlagN) != 0)
        {
            halfCarry = (F & FlagH) != 0 && (a & 0x0F) < 6;
            a -= correction;
        }
        else
        {
            halfCarry = (a & 0x0F) > 9;
            a += correction;
        }
        A = (byte)a;
        F = (byte)(Sz53p[A] | (F & FlagN) | (carry ? FlagC : 0) | (halfCarry ? FlagH : 0));
    }
}

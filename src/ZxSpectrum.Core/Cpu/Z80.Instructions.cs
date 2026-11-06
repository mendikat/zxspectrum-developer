namespace ZxSpectrum.Core.Cpu;

// Opcode decoding follows the x/y/z/p/q scheme described in
// "Decoding Z80 Opcodes" (z80.info): x = op[7:6], y = op[5:3], z = op[2:0], p = y >> 1, q = y & 1.
public sealed partial class Z80
{
    private void ExecuteMain(byte op)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7, p = y >> 1, q = y & 1;
        switch (x)
        {
            case 0:
                ExecuteBlock0(y, z, p, q);
                break;

            case 1:
                if (op == 0x76)
                {
                    Halted = true;
                    TStates += 4;
                }
                else if (z == 6)
                {
                    ushort address = OperandAddress();
                    SetReg8Plain(y, Read(address));
                    TStates += 7;
                }
                else if (y == 6)
                {
                    ushort address = OperandAddress();
                    Write(address, GetReg8Plain(z));
                    TStates += 7;
                }
                else
                {
                    SetReg8(y, GetReg8(z));
                    TStates += 4;
                }
                break;

            case 2:
                if (z == 6)
                {
                    Alu(y, Read(OperandAddress()));
                    TStates += 7;
                }
                else
                {
                    Alu(y, GetReg8(z));
                    TStates += 4;
                }
                break;

            default:
                ExecuteBlock3(y, z, p, q);
                break;
        }
    }

    private void ExecuteBlock0(int y, int z, int p, int q)
    {
        switch (z)
        {
            case 0:
                switch (y)
                {
                    case 0: // NOP
                        TStates += 4;
                        break;
                    case 1: // EX AF,AF'
                        (AFAlt, AF) = (AF, AFAlt);
                        TStates += 4;
                        break;
                    case 2: // DJNZ d
                    {
                        sbyte d = (sbyte)Fetch();
                        B--;
                        if (B != 0) { PC = (ushort)(PC + d); TStates += 13; }
                        else TStates += 8;
                        break;
                    }
                    case 3: // JR d
                    {
                        sbyte d = (sbyte)Fetch();
                        PC = (ushort)(PC + d);
                        TStates += 12;
                        break;
                    }
                    default: // JR cc,d
                    {
                        sbyte d = (sbyte)Fetch();
                        if (Condition(y - 4)) { PC = (ushort)(PC + d); TStates += 12; }
                        else TStates += 7;
                        break;
                    }
                }
                break;

            case 1:
                if (q == 0) { SetRP(p, FetchWord()); TStates += 10; }
                else { IndexRegister = Add16(IndexRegister, GetRP(p)); TStates += 11; }
                break;

            case 2:
                switch (y)
                {
                    case 0: Write(BC, A); TStates += 7; break;
                    case 1: A = Read(BC); TStates += 7; break;
                    case 2: Write(DE, A); TStates += 7; break;
                    case 3: A = Read(DE); TStates += 7; break;
                    case 4: WriteWord(FetchWord(), IndexRegister); TStates += 16; break;
                    case 5: IndexRegister = ReadWord(FetchWord()); TStates += 16; break;
                    case 6: Write(FetchWord(), A); TStates += 13; break;
                    default: A = Read(FetchWord()); TStates += 13; break;
                }
                break;

            case 3:
                SetRP(p, (ushort)(GetRP(p) + (q == 0 ? 1 : -1)));
                TStates += 6;
                break;

            case 4:
                if (y == 6)
                {
                    ushort address = OperandAddress();
                    Write(address, Inc8(Read(address)));
                    TStates += 11;
                }
                else
                {
                    SetReg8(y, Inc8(GetReg8(y)));
                    TStates += 4;
                }
                break;

            case 5:
                if (y == 6)
                {
                    ushort address = OperandAddress();
                    Write(address, Dec8(Read(address)));
                    TStates += 11;
                }
                else
                {
                    SetReg8(y, Dec8(GetReg8(y)));
                    TStates += 4;
                }
                break;

            case 6:
                if (y == 6)
                {
                    ushort address = OperandAddress();
                    Write(address, Fetch());
                    TStates += _index == 0 ? 10 : 7;
                }
                else
                {
                    SetReg8(y, Fetch());
                    TStates += 7;
                }
                break;

            default:
                ExecuteAccumulatorOp(y);
                TStates += 4;
                break;
        }
    }

    private void ExecuteAccumulatorOp(int y)
    {
        const byte keep = FlagS | FlagZ | FlagPV;
        switch (y)
        {
            case 0: // RLCA
                A = (byte)((A << 1) | (A >> 7));
                F = (byte)((F & keep) | (A & FlagsXY) | (A & FlagC));
                break;
            case 1: // RRCA
            {
                int carry = A & 1;
                A = (byte)((A >> 1) | (carry << 7));
                F = (byte)((F & keep) | (A & FlagsXY) | carry);
                break;
            }
            case 2: // RLA
            {
                int carry = A >> 7;
                A = (byte)((A << 1) | (F & FlagC));
                F = (byte)((F & keep) | (A & FlagsXY) | carry);
                break;
            }
            case 3: // RRA
            {
                int carry = A & 1;
                A = (byte)((A >> 1) | ((F & FlagC) << 7));
                F = (byte)((F & keep) | (A & FlagsXY) | carry);
                break;
            }
            case 4: // DAA
                Daa();
                break;
            case 5: // CPL
                A ^= 0xFF;
                F = (byte)((F & (keep | FlagC)) | FlagH | FlagN | (A & FlagsXY));
                break;
            case 6: // SCF
                F = (byte)((F & keep) | FlagC | (A & FlagsXY));
                break;
            default: // CCF
                F = (byte)((F & keep) | ((F & FlagC) != 0 ? FlagH : FlagC) | (A & FlagsXY));
                break;
        }
    }

    private void ExecuteBlock3(int y, int z, int p, int q)
    {
        switch (z)
        {
            case 0: // RET cc
                if (Condition(y)) { PC = Pop(); TStates += 11; }
                else TStates += 5;
                break;

            case 1:
                if (q == 0)
                {
                    SetRP2(p, Pop());
                    TStates += 10;
                }
                else
                {
                    switch (p)
                    {
                        case 0: PC = Pop(); TStates += 10; break; // RET
                        case 1: // EXX
                            (BC, BCAlt) = (BCAlt, BC);
                            (DE, DEAlt) = (DEAlt, DE);
                            (HL, HLAlt) = (HLAlt, HL);
                            TStates += 4;
                            break;
                        case 2: PC = IndexRegister; TStates += 4; break; // JP (HL)
                        default: SP = IndexRegister; TStates += 6; break; // LD SP,HL
                    }
                }
                break;

            case 2: // JP cc,nn
            {
                ushort nn = FetchWord();
                if (Condition(y)) PC = nn;
                TStates += 10;
                break;
            }

            case 3:
                switch (y)
                {
                    case 0: PC = FetchWord(); TStates += 10; break; // JP nn
                    case 2: // OUT (n),A
                    {
                        byte n = Fetch();
                        _bus.WritePort((ushort)(A << 8 | n), A);
                        TStates += 11;
                        break;
                    }
                    case 3: // IN A,(n)
                    {
                        byte n = Fetch();
                        A = _bus.ReadPort((ushort)(A << 8 | n));
                        TStates += 11;
                        break;
                    }
                    case 4: // EX (SP),HL
                    {
                        ushort t = ReadWord(SP);
                        WriteWord(SP, IndexRegister);
                        IndexRegister = t;
                        TStates += 19;
                        break;
                    }
                    case 5: // EX DE,HL (never affected by DD/FD)
                        (DE, HL) = (HL, DE);
                        TStates += 4;
                        break;
                    case 6: // DI
                        IFF1 = IFF2 = false;
                        TStates += 4;
                        break;
                    case 7: // EI
                        IFF1 = IFF2 = true;
                        _eiJustExecuted = true;
                        TStates += 4;
                        break;
                }
                break;

            case 4: // CALL cc,nn
            {
                ushort nn = FetchWord();
                if (Condition(y)) { Push(PC); PC = nn; TStates += 17; }
                else TStates += 10;
                break;
            }

            case 5:
                if (q == 0)
                {
                    Push(GetRP2(p));
                    TStates += 11;
                }
                else // CALL nn (p == 0; prefixes are handled before decoding)
                {
                    ushort nn = FetchWord();
                    Push(PC);
                    PC = nn;
                    TStates += 17;
                }
                break;

            case 6: // ALU n
                Alu(y, Fetch());
                TStates += 7;
                break;

            default: // RST
                Push(PC);
                PC = (ushort)(y * 8);
                TStates += 11;
                break;
        }
    }

    private void ExecuteCB(byte op)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7;
        if (z == 6)
        {
            ushort address = HL;
            byte v = Read(address);
            switch (x)
            {
                case 0: Write(address, Rotate(y, v)); TStates += 15; break;
                case 1: Bit(y, v); TStates += 12; break;
                case 2: Write(address, (byte)(v & ~(1 << y))); TStates += 15; break;
                default: Write(address, (byte)(v | (1 << y))); TStates += 15; break;
            }
        }
        else
        {
            byte v = GetReg8Plain(z);
            switch (x)
            {
                case 0: SetReg8Plain(z, Rotate(y, v)); break;
                case 1: Bit(y, v); break;
                case 2: SetReg8Plain(z, (byte)(v & ~(1 << y))); break;
                default: SetReg8Plain(z, (byte)(v | (1 << y))); break;
            }
            TStates += 8;
        }
    }

    /// <summary>DD CB d op / FD CB d op.</summary>
    private void ExecuteIndexCB()
    {
        sbyte d = (sbyte)Fetch();
        byte op = Fetch();
        ushort address = (ushort)(IndexRegister + d);
        byte v = Read(address);
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7;

        if (x == 1)
        {
            Bit(y, v);
            F = (byte)((F & ~FlagsXY) | ((address >> 8) & FlagsXY));
            TStates += 16;
            return;
        }

        byte r = x switch
        {
            0 => Rotate(y, v),
            2 => (byte)(v & ~(1 << y)),
            _ => (byte)(v | (1 << y)),
        };
        Write(address, r);
        if (z != 6) SetReg8Plain(z, r); // undocumented copy to register
        TStates += 19;
    }

    private static readonly int[] InterruptModes = [0, 0, 1, 2, 0, 0, 1, 2];

    private void ExecuteED(byte op)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7, p = y >> 1, q = y & 1;

        if (x == 1)
        {
            switch (z)
            {
                case 0: // IN r,(C)
                {
                    byte v = _bus.ReadPort(BC);
                    if (y != 6) SetReg8Plain(y, v);
                    F = (byte)((F & FlagC) | Sz53p[v]);
                    TStates += 12;
                    break;
                }
                case 1: // OUT (C),r
                    _bus.WritePort(BC, y == 6 ? (byte)0 : GetReg8Plain(y));
                    TStates += 12;
                    break;
                case 2:
                    HL = q == 0 ? Sbc16(HL, GetRP(p)) : Adc16(HL, GetRP(p));
                    TStates += 15;
                    break;
                case 3:
                {
                    ushort nn = FetchWord();
                    if (q == 0) WriteWord(nn, GetRP(p));
                    else SetRP(p, ReadWord(nn));
                    TStates += 20;
                    break;
                }
                case 4: // NEG
                    A = Sub8(0, A, 0);
                    TStates += 8;
                    break;
                case 5: // RETN / RETI
                    PC = Pop();
                    IFF1 = IFF2;
                    TStates += 14;
                    break;
                case 6: // IM n
                    InterruptMode = InterruptModes[y];
                    TStates += 8;
                    break;
                default:
                    ExecuteEDMisc(y);
                    break;
            }
            return;
        }

        if (x == 2 && z <= 3 && y >= 4)
        {
            ExecuteBlockInstruction(y, z);
            return;
        }

        TStates += 8; // invalid ED opcode behaves as NOP
    }

    private void ExecuteEDMisc(int y)
    {
        switch (y)
        {
            case 0: I = A; TStates += 9; break;
            case 1: R = A; TStates += 9; break;
            case 2:
                A = I;
                F = (byte)((F & FlagC) | Sz53[A] | (IFF2 ? FlagPV : 0));
                TStates += 9;
                break;
            case 3:
                A = R;
                F = (byte)((F & FlagC) | Sz53[A] | (IFF2 ? FlagPV : 0));
                TStates += 9;
                break;
            case 4: // RRD
            {
                byte v = Read(HL);
                Write(HL, (byte)((v >> 4) | (A << 4)));
                A = (byte)((A & 0xF0) | (v & 0x0F));
                F = (byte)((F & FlagC) | Sz53p[A]);
                TStates += 18;
                break;
            }
            case 5: // RLD
            {
                byte v = Read(HL);
                Write(HL, (byte)((v << 4) | (A & 0x0F)));
                A = (byte)((A & 0xF0) | (v >> 4));
                F = (byte)((F & FlagC) | Sz53p[A]);
                TStates += 18;
                break;
            }
            default:
                TStates += 8;
                break;
        }
    }

    private void ExecuteBlockInstruction(int y, int z)
    {
        int step = (y & 1) == 0 ? 1 : -1;
        bool repeat = y >= 6;
        TStates += 16;

        switch (z)
        {
            case 0: // LDI / LDD / LDIR / LDDR
            {
                byte v = Read(HL);
                Write(DE, v);
                HL = (ushort)(HL + step);
                DE = (ushort)(DE + step);
                BC--;
                int n = (v + A) & 0xFF;
                F = (byte)((F & (FlagS | FlagZ | FlagC)) | (BC != 0 ? FlagPV : 0) |
                           (n & Flag3) | ((n << 4) & Flag5));
                if (repeat && BC != 0) { PC -= 2; TStates += 5; }
                break;
            }
            case 1: // CPI / CPD / CPIR / CPDR
            {
                byte v = Read(HL);
                int r = (A - v) & 0xFF;
                int half = (A ^ v ^ r) & FlagH;
                HL = (ushort)(HL + step);
                BC--;
                int n = r - (half != 0 ? 1 : 0);
                F = (byte)((F & FlagC) | FlagN | (Sz53[r] & (FlagS | FlagZ)) | half |
                           (BC != 0 ? FlagPV : 0) | (n & Flag3) | ((n << 4) & Flag5));
                if (repeat && BC != 0 && r != 0) { PC -= 2; TStates += 5; }
                break;
            }
            case 2: // INI / IND / INIR / INDR
            {
                byte v = _bus.ReadPort(BC);
                Write(HL, v);
                B--;
                HL = (ushort)(HL + step);
                F = (byte)(Sz53[B] | ((v & 0x80) != 0 ? FlagN : 0));
                if (repeat && B != 0) { PC -= 2; TStates += 5; }
                break;
            }
            default: // OUTI / OUTD / OTIR / OTDR
            {
                byte v = Read(HL);
                B--;
                _bus.WritePort(BC, v);
                HL = (ushort)(HL + step);
                F = (byte)(Sz53[B] | ((v & 0x80) != 0 ? FlagN : 0));
                if (repeat && B != 0) { PC -= 2; TStates += 5; }
                break;
            }
        }
    }
}

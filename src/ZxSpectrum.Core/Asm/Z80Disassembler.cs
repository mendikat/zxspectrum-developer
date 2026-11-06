using System.Globalization;
using System.Text;

namespace ZxSpectrum.Core.Asm;

/// <summary>One part of an instruction's encoding: a fixed byte or an operand.</summary>
public enum EncodingKind { Fixed, N, NN, D, E }

public readonly record struct EncodingItem(EncodingKind Kind, byte Value = 0)
{
    public int Size => Kind == EncodingKind.NN ? 2 : 1;
}

/// <summary>
/// An instruction shape: a template such as "LD (IX{d}),{n}" and how it is encoded.
/// Placeholders: {n} byte, {nn} word, {d} signed index offset, {e} relative jump target.
/// </summary>
public sealed record InstructionForm(string Template, IReadOnlyList<EncodingItem> Encoding, bool Undocumented = false)
{
    public int Length => Encoding.Sum(e => e.Size);
}

public sealed record Z80Instruction(ushort Address, byte[] Bytes, string Text)
{
    public int Length => Bytes.Length;
}

/// <summary>Zilog Z80 disassembler (documented set plus IXH/IXL/IYH/IYL, SLL, IN F,(C) and OUT (C),0).</summary>
public static class Z80Disassembler
{
    private static readonly string[] R = ["B", "C", "D", "E", "H", "L", "(HL)", "A"];
    private static readonly string[] RP = ["BC", "DE", "HL", "SP"];
    private static readonly string[] RP2 = ["BC", "DE", "HL", "AF"];
    private static readonly string[] CC = ["NZ", "Z", "NC", "C", "PO", "PE", "P", "M"];
    private static readonly string[] Alu = ["ADD A,", "ADC A,", "SUB ", "SBC A,", "AND ", "XOR ", "OR ", "CP "];
    private static readonly string[] Rot = ["RLC", "RRC", "RL", "RR", "SLA", "SRA", "SLL", "SRL"];
    private static readonly string[] Im = ["0", "0", "1", "2", "0", "0", "1", "2"];
    private static readonly string[] Accumulator = ["RLCA", "RRCA", "RLA", "RRA", "DAA", "CPL", "SCF", "CCF"];
    private static readonly string[,] Block =
    {
        { "LDI", "CPI", "INI", "OUTI" }, { "LDD", "CPD", "IND", "OUTD" },
        { "LDIR", "CPIR", "INIR", "OTIR" }, { "LDDR", "CPDR", "INDR", "OTDR" },
    };

    /// <summary>Decodes the instruction at <paramref name="address"/>.</summary>
    public static Z80Instruction Disassemble(Func<ushort, byte> read, ushort address)
    {
        var form = Decode(offset => read((ushort)(address + offset)));
        var bytes = new byte[form.Length];
        for (int i = 0; i < bytes.Length; i++) bytes[i] = read((ushort)(address + i));
        return new Z80Instruction(address, bytes, Format(form, bytes, address));
    }

    public static List<Z80Instruction> Disassemble(Func<ushort, byte> read, ushort address, int count)
    {
        var result = new List<Z80Instruction>(count);
        for (int i = 0; i < count; i++)
        {
            var instruction = Disassemble(read, address);
            result.Add(instruction);
            address = (ushort)(address + instruction.Length);
        }
        return result;
    }

    public static string Hex(int value, int digits) => "$" + value.ToString("X" + digits, CultureInfo.InvariantCulture);

    /// <summary>Fills the placeholders of a form with the operand bytes.</summary>
    public static string Format(InstructionForm form, byte[] bytes, ushort address)
    {
        int pos = 0;
        var text = new StringBuilder(form.Template);
        foreach (var item in form.Encoding)
        {
            switch (item.Kind)
            {
                case EncodingKind.N:
                    text.Replace("{n}", Hex(bytes[pos], 2));
                    break;
                case EncodingKind.NN:
                    text.Replace("{nn}", Hex(bytes[pos] | bytes[pos + 1] << 8, 4));
                    break;
                case EncodingKind.D:
                    sbyte d = (sbyte)bytes[pos];
                    text.Replace("{d}", d < 0 ? "-" + (-d) : "+" + d);
                    break;
                case EncodingKind.E:
                    int target = (address + form.Length + (sbyte)bytes[pos]) & 0xFFFF;
                    text.Replace("{e}", Hex(target, 4));
                    break;
            }
            pos += item.Size;
        }
        return text.ToString();
    }

    // ----- Decoding ------------------------------------------------------------

    /// <summary>Instruction form of the code starting at peek(0).</summary>
    public static InstructionForm Decode(Func<int, byte> peek)
    {
        byte op = peek(0);
        switch (op)
        {
            case 0xCB:
                return DecodeCB(peek(1));
            case 0xED:
                return DecodeED(peek(1));
            case 0xDD:
            case 0xFD:
            {
                string ix = op == 0xDD ? "IX" : "IY";
                byte next = peek(1);
                if (next == 0xCB) return DecodeIndexCB(op, ix, peek(3));
                if (next is 0xDD or 0xFD or 0xED) return DefineByte(op);
                var inner = DecodeMain(next, ix, out bool usesIndex);
                if (!usesIndex) return DefineByte(op); // the prefix does nothing here
                return inner with { Encoding = [new(EncodingKind.Fixed, op), .. inner.Encoding] };
            }
            default:
                return DecodeMain(op, null, out _);
        }
    }

    private static InstructionForm DefineByte(byte value) =>
        new($"DB {Hex(value, 2)}", [new(EncodingKind.Fixed, value)], Undocumented: true);

    private static InstructionForm DecodeMain(byte op, string? ix, out bool usesIndex)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7, p = y >> 1, q = y & 1;
        bool index = false;
        bool displacement = false;

        // Register names, with H, L, HL and (HL) replaced when a DD/FD prefix is active.
        string Reg(int r)
        {
            if (ix == null || r is not (4 or 5 or 6)) return R[r];
            index = true;
            if (r == 6) { displacement = true; return $"({ix}{{d}})"; }
            return ix + (r == 4 ? "H" : "L");
        }
        string Pair(int r)
        {
            if (r != 2 || ix == null) return RP[r];
            index = true;
            return ix;
        }
        string Pair2(int r) => r == 2 ? Pair(2) : RP2[r];

        string template;
        var operands = new List<EncodingItem>();

        switch (x)
        {
            case 0:
                switch (z)
                {
                    case 0:
                        template = y switch
                        {
                            0 => "NOP",
                            1 => "EX AF,AF'",
                            2 => "DJNZ {e}",
                            3 => "JR {e}",
                            _ => $"JR {CC[y - 4]},{{e}}",
                        };
                        if (y >= 2) operands.Add(new(EncodingKind.E));
                        break;
                    case 1:
                        if (q == 0) { template = $"LD {Pair(p)},{{nn}}"; operands.Add(new(EncodingKind.NN)); }
                        else template = $"ADD {Pair(2)},{Pair(p)}";
                        break;
                    case 2:
                        template = y switch
                        {
                            0 => "LD (BC),A", 1 => "LD A,(BC)", 2 => "LD (DE),A", 3 => "LD A,(DE)",
                            4 => $"LD ({{nn}}),{Pair(2)}", 5 => $"LD {Pair(2)},({{nn}})",
                            6 => "LD ({nn}),A", _ => "LD A,({nn})",
                        };
                        if (y >= 4) operands.Add(new(EncodingKind.NN));
                        break;
                    case 3:
                        template = (q == 0 ? "INC " : "DEC ") + Pair(p);
                        break;
                    case 4:
                        template = "INC " + Reg(y);
                        break;
                    case 5:
                        template = "DEC " + Reg(y);
                        break;
                    case 6:
                        template = $"LD {Reg(y)},{{n}}";
                        operands.Add(new(EncodingKind.N));
                        break;
                    default:
                        template = Accumulator[y];
                        break;
                }
                break;

            case 1:
                if (y == 6 && z == 6) template = "HALT";
                else if (y == 6) template = $"LD {Reg(6)},{R[z]}";       // LD (IX+d),r keeps H and L
                else if (z == 6) template = $"LD {R[y]},{Reg(6)}";
                else template = $"LD {Reg(y)},{Reg(z)}";
                break;

            case 2:
                template = Alu[y] + Reg(z);
                break;

            default:
                switch (z)
                {
                    case 0:
                        template = "RET " + CC[y];
                        break;
                    case 1:
                        if (q == 0) template = "POP " + Pair2(p);
                        else template = p switch
                        {
                            0 => "RET",
                            1 => "EXX",
                            2 => $"JP ({Pair(2)})",
                            _ => $"LD SP,{Pair(2)}",
                        };
                        break;
                    case 2:
                        template = $"JP {CC[y]},{{nn}}";
                        operands.Add(new(EncodingKind.NN));
                        break;
                    case 3:
                        template = y switch
                        {
                            0 => "JP {nn}",
                            2 => "OUT ({n}),A",
                            3 => "IN A,({n})",
                            4 => $"EX (SP),{Pair(2)}",
                            5 => "EX DE,HL",
                            6 => "DI",
                            7 => "EI",
                            _ => "DB $CB",
                        };
                        if (y == 0) operands.Add(new(EncodingKind.NN));
                        if (y is 2 or 3) operands.Add(new(EncodingKind.N));
                        break;
                    case 4:
                        template = $"CALL {CC[y]},{{nn}}";
                        operands.Add(new(EncodingKind.NN));
                        break;
                    case 5:
                        if (q == 0) template = "PUSH " + Pair2(p);
                        else { template = "CALL {nn}"; operands.Add(new(EncodingKind.NN)); }
                        break;
                    case 6:
                        template = Alu[y] + "{n}";
                        operands.Add(new(EncodingKind.N));
                        break;
                    default:
                        template = "RST " + Hex(y * 8, 2);
                        break;
                }
                break;
        }

        usesIndex = index;
        var encoding = new List<EncodingItem> { new(EncodingKind.Fixed, op) };
        if (displacement) encoding.Add(new(EncodingKind.D));
        encoding.AddRange(operands);
        bool undocumented = ix != null && (template.Contains(ix + "H") || template.Contains(ix + "L"));
        return new InstructionForm(template, encoding, undocumented);
    }

    private static InstructionForm DecodeCB(byte op)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7;
        string template = x switch
        {
            0 => $"{Rot[y]} {R[z]}",
            1 => $"BIT {y},{R[z]}",
            2 => $"RES {y},{R[z]}",
            _ => $"SET {y},{R[z]}",
        };
        return new InstructionForm(template, [new(EncodingKind.Fixed, 0xCB), new(EncodingKind.Fixed, op)], x == 0 && y == 6);
    }

    private static InstructionForm DecodeIndexCB(byte prefix, string ix, byte op)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7;
        string target = $"({ix}{{d}})";
        string template = x switch
        {
            0 => $"{Rot[y]} {target}",
            1 => $"BIT {y},{target}",
            2 => $"RES {y},{target}",
            _ => $"SET {y},{target}",
        };
        bool undocumented = (x != 1 && z != 6) || (x == 1 && z != 6) || (x == 0 && y == 6);
        if (x != 1 && z != 6) template += "," + R[z]; // undocumented copy to a register
        return new InstructionForm(template,
            [new(EncodingKind.Fixed, prefix), new(EncodingKind.Fixed, 0xCB), new(EncodingKind.D), new(EncodingKind.Fixed, op)],
            undocumented);
    }

    private static InstructionForm DecodeED(byte op)
    {
        int x = op >> 6, y = (op >> 3) & 7, z = op & 7, p = y >> 1, q = y & 1;
        string? template = null;
        bool undocumented = false;
        var operands = new List<EncodingItem>();

        if (x == 1)
        {
            switch (z)
            {
                case 0: template = y == 6 ? "IN F,(C)" : $"IN {R[y]},(C)"; undocumented = y == 6; break;
                case 1: template = y == 6 ? "OUT (C),0" : $"OUT (C),{R[y]}"; undocumented = y == 6; break;
                case 2: template = (q == 0 ? "SBC HL," : "ADC HL,") + RP[p]; break;
                case 3:
                    template = q == 0 ? $"LD ({{nn}}),{RP[p]}" : $"LD {RP[p]},({{nn}})";
                    operands.Add(new(EncodingKind.NN));
                    break;
                case 4: template = "NEG"; undocumented = y != 0; break;
                case 5: template = y == 1 ? "RETI" : "RETN"; undocumented = y > 1; break;
                case 6: template = "IM " + Im[y]; undocumented = y is 1 or 4 or 5 or 6 or 7; break;
                default:
                    template = y switch { 0 => "LD I,A", 1 => "LD R,A", 2 => "LD A,I", 3 => "LD A,R", 4 => "RRD", 5 => "RLD", _ => null };
                    break;
            }
        }
        else if (x == 2 && z <= 3 && y >= 4)
        {
            template = Block[y - 4, z];
        }

        if (template == null)
            return new InstructionForm($"DB $ED,{Hex(op, 2)}", [new(EncodingKind.Fixed, 0xED), new(EncodingKind.Fixed, op)], true);

        return new InstructionForm(template,
            [new(EncodingKind.Fixed, 0xED), new(EncodingKind.Fixed, op), .. operands], undocumented);
    }

    // ----- Table of all forms (used by the assembler) ---------------------------

    private static readonly Lazy<IReadOnlyList<InstructionForm>> AllFormsLazy = new(BuildAllForms);

    /// <summary>Every instruction form, enumerating all opcodes. Duplicates keep the shortest encoding.</summary>
    public static IReadOnlyList<InstructionForm> AllForms => AllFormsLazy.Value;

    private static IReadOnlyList<InstructionForm> BuildAllForms()
    {
        var forms = new Dictionary<string, InstructionForm>(StringComparer.Ordinal);

        void Add(InstructionForm form)
        {
            if (form.Template.StartsWith("DB ", StringComparison.Ordinal)) return;
            if (!forms.TryGetValue(form.Template, out var existing) || form.Length < existing.Length ||
                (form.Length == existing.Length && existing.Undocumented && !form.Undocumented))
                forms[form.Template] = form;
        }

        for (int op = 0; op < 256; op++)
        {
            if (op is 0xCB or 0xED or 0xDD or 0xFD) continue;
            Add(DecodeMain((byte)op, null, out _));
            Add(DecodeCB((byte)op));
            Add(DecodeED((byte)op));
            foreach (byte prefix in new byte[] { 0xDD, 0xFD })
            {
                string ix = prefix == 0xDD ? "IX" : "IY";
                var inner = DecodeMain((byte)op, ix, out bool usesIndex);
                if (usesIndex) Add(inner with { Encoding = [new(EncodingKind.Fixed, prefix), .. inner.Encoding] });
                var indexCb = DecodeIndexCB(prefix, ix, (byte)op);
                if ((op & 7) == 6 || (op >> 6) == 1) Add(indexCb);
            }
        }
        // CB, ED, DD and FD as second bytes of CB / ED were skipped by the loop above.
        foreach (int op in new[] { 0xCB, 0xED, 0xDD, 0xFD })
        {
            Add(DecodeCB((byte)op));
            Add(DecodeED((byte)op));
        }
        return [.. forms.Values];
    }
}

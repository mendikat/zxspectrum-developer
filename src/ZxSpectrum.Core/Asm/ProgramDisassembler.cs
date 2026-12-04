using System.Text;
using System.Text.RegularExpressions;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Snapshots;

namespace ZxSpectrum.Core.Asm;

/// <summary>An address where the program's code starts running. Name null = automatic label.</summary>
public sealed record EntryPoint(ushort Address, string? Name, string Description);

public sealed record ProgramDisassembly(
    string Source, int Start, int End, int Instructions, int CodeBytes, int DataBytes,
    IReadOnlyList<EntryPoint> Entries)
{
    public bool IsEmpty => Instructions == 0;
}

/// <summary>
/// Disassembles a whole program by following its flow from the entry points (jumps, calls, RST),
/// so code and data are told apart: code becomes instructions with labels (S = subroutine,
/// L = jump target, D = data), the rest DEFB/DEFM/DEFS. The output assembles back to the same bytes.
/// </summary>
public static partial class ProgramDisassembler
{
    /// <summary>Only RAM is traced: the ROM is known code and is referenced by address.</summary>
    public const int RamStart = 0x4000;

    private const int MaxCalculatorBytes = 256;

    /// <summary>Addresses below this (screen, printer buffer, system variables) are not program data.</summary>
    private const int DataFloor = 0x5CB6;

    private const int MaxTrailingData = 4096;

    /// <summary>Data further than this from the rest of the program is not included.</summary>
    private const int MaxDataGap = 4096;

    private static bool IsFlow(string template) =>
        template.StartsWith("JP ") || template.StartsWith("CALL ") || template.StartsWith("JR ") || template.StartsWith("DJNZ ");

    public static ProgramDisassembly Disassemble(byte[] memory, IReadOnlyList<EntryPoint> entries, string? title = null)
    {
        if (memory.Length != 0x10000) throw new ArgumentException(Loc.T("Hace falta una imagen de 64 KB.", "A 64 KB image is required."), nameof(memory));
        var tracer = new Tracer(memory);
        foreach (var entry in entries) tracer.Trace(entry.Address);
        return new Writer(memory, tracer, entries).Write(title);
    }

    /// <summary>Entry points of a snapshot: PC, IM 2 handler, CALLs pending on the stack and USR in its BASIC.</summary>
    public static IReadOnlyList<EntryPoint> FindEntryPoints(SnapshotFile snapshot)
    {
        var memory = snapshot.Memory;
        var state = snapshot.State;
        var entries = new List<EntryPoint>();
        void Add(int address, string? name, string description)
        {
            if (address is >= RamStart and <= 0xFFFF && entries.All(e => e.Address != address))
                entries.Add(new EntryPoint((ushort)address, name, description));
        }
        int Word(int a) => memory[a & 0xFFFF] | memory[(a + 1) & 0xFFFF] << 8;

        Add(state.PC, "inicio", Loc.T("PC del snapshot (donde se guardó)", "snapshot PC (where it was saved)"));

        if (state.InterruptMode == 2)
            Add(Word(state.I << 8 | 0xFF), "interrupcion", Loc.T($"rutina de interrupción IM 2 (tabla en {Hex(state.I << 8)})", $"IM 2 interrupt routine (table at {Hex(state.I << 8)})"));

        // Return addresses on the stack right after a CALL: the routines that were running.
        for (int i = 0; i < 16; i++)
        {
            int ret = Word(state.SP + 2 * i);
            if (ret < RamStart + 3) continue;
            byte op = memory[ret - 3];
            if (op == 0xCD || (op & 0xC7) == 0xC4) Add(ret - 3, null, Loc.T("CALL pendiente en la pila", "pending CALL on the stack"));
        }

        AddUsrCalls(BasicDetokenizer.Detokenize(memory).Source, Add);
        return entries;
    }

    /// <summary>
    /// Entry points of the program in memory when there is no CPU state to go by (a tape loaded in the emulator):
    /// the USR calls of the BASIC in memory and of <paramref name="extraBasic"/> (the program in the editor).
    /// </summary>
    public static IReadOnlyList<EntryPoint> FindUsrEntryPoints(byte[] memory, string? extraBasic = null)
    {
        var entries = new List<EntryPoint>();
        void Add(int address, string? name, string description)
        {
            if (address is >= RamStart and <= 0xFFFF && entries.All(e => e.Address != address))
                entries.Add(new EntryPoint((ushort)address, name, description));
        }
        AddUsrCalls(BasicDetokenizer.Detokenize(memory).Source, Add);
        if (extraBasic != null) AddUsrCalls(extraBasic, Add);
        return entries;
    }

    /// <summary>USR calls of a BASIC program (RANDOMIZE USR 32768, USR VAL "32768"...).</summary>
    private static void AddUsrCalls(string basic, Action<int, string?, string> add)
    {
        foreach (Match m in UsrCall().Matches(basic))
            if (int.TryParse(m.Groups[1].Value, out int usr))
                add(usr, $"usr_{usr}", Loc.T($"USR {usr} del BASIC", $"USR {usr} from BASIC"));
    }

    [GeneratedRegex(@"USR\s*(?:VAL\s*""\s*)?(\d{4,5})")]
    private static partial Regex UsrCall();

    private static string Hex(int value) => Z80Disassembler.Hex(value & 0xFFFF, 4);

    /// <summary>The encoding the assembler produces for each instruction text.</summary>
    private static readonly Lazy<Dictionary<string, InstructionForm>> CanonicalForms = new(() =>
    {
        var forms = new Dictionary<string, InstructionForm>();
        foreach (var form in Z80Disassembler.AllForms) forms.TryAdd(form.Template, form);
        return forms;
    });

    private static bool IsCanonical(InstructionForm form) =>
        CanonicalForms.Value.TryGetValue(form.Template, out var canonical) && canonical.Encoding.SequenceEqual(form.Encoding);

    // ----- Tracing ---------------------------------------------------------------------

    private enum Flow { Next, Jump, Call, End }

    private sealed class Tracer(byte[] memory)
    {
        /// <summary>For each byte of code, the address where its instruction starts (-1 = not code).</summary>
        public readonly int[] Owner = Enumerable.Repeat(-1, 0x10000).ToArray();
        public readonly SortedDictionary<int, InstructionForm> Code = [];
        public readonly HashSet<int> Calls = [];
        public readonly HashSet<int> Jumps = [];
        /// <summary>End of the code, plus the data bytes that RST 8 and RST 28h read after themselves.</summary>
        public int End;

        public void Trace(int entry)
        {
            var pending = new Stack<int>();
            pending.Push(entry);
            while (pending.Count > 0)
            {
                int address = pending.Pop();
                while (address is >= RamStart and <= 0xFFFF && Owner[address] < 0)
                {
                    int at = address;
                    var form = Z80Disassembler.Decode(o => memory[(at + o) & 0xFFFF]);
                    if (form.Template.StartsWith("DB ")) break;                 // not a real instruction: data
                    int length = form.Length;
                    if (at + length > 0x10000) break;
                    if (Enumerable.Range(at + 1, length - 1).Any(a => Owner[a] >= 0)) break; // overlaps other code

                    for (int i = 0; i < length; i++) Owner[at + i] = at;
                    Code[at] = form;
                    End = Math.Max(End, at + length);
                    address = at + length;

                    var (flow, target) = Analyze(form, at);
                    if (target is { } t)
                    {
                        (flow == Flow.Call ? Calls : Jumps).Add(t);
                        pending.Push(t);
                    }
                    if (flow == Flow.End) break;

                    if (form.Template.StartsWith("RST "))
                    {
                        int rst = memory[at] & 0x38;
                        if (rst == 0x08) { End = Math.Max(End, address + 1); break; } // error report + its code: never returns
                        if (rst == 0x28 && SkipCalculator(address) is { } after) End = Math.Max(End, address = after);
                        else if (rst == 0x28) break;
                    }
                }
            }
        }

        /// <summary>RST 28h runs the ROM calculator on the bytes that follow, up to end-calc ($38).</summary>
        private int? SkipCalculator(int address)
        {
            int limit = Math.Min(0x10000, address + MaxCalculatorBytes);
            int a = address;
            while (a < limit)
            {
                byte op = memory[a++];
                if (op == 0x38) return a;
                if (op is 0x00 or 0x33) a++;                                        // jump-true / jump + offset
                else if (op == 0x34 && a < limit)                                   // stk-data + compressed number
                {
                    byte first = memory[a];
                    a += 1 + ((first & 0x3F) == 0 ? 1 : 0) + (first >> 6) + 1;
                }
            }
            return null;
        }

        private (Flow Flow, int? Target) Analyze(InstructionForm form, int address)
        {
            string t = form.Template;
            if (t is "RET" or "RETI" or "RETN" || t.StartsWith("JP (")) return (Flow.End, null);
            bool call = t.StartsWith("CALL ");
            bool jump = t.StartsWith("JP ") || t.StartsWith("JR ") || t.StartsWith("DJNZ ");
            if (!call && !jump) return (Flow.Next, null);

            int target = Operand(form, memory, address, EncodingKind.NN) ?? Operand(form, memory, address, EncodingKind.E)!.Value;
            int? traced = target >= RamStart ? target : null;
            if (t is "JP {nn}" or "JR {e}") return (Flow.End, traced);
            return (call ? Flow.Call : Flow.Jump, traced);
        }
    }

    /// <summary>Value of an operand: NN as a word, E as the absolute jump target.</summary>
    private static int? Operand(InstructionForm form, byte[] memory, int address, EncodingKind kind)
    {
        int pos = 0;
        foreach (var item in form.Encoding)
        {
            if (item.Kind == kind)
            {
                int a = address + pos;
                return kind switch
                {
                    EncodingKind.NN => memory[a] | memory[(a + 1) & 0xFFFF] << 8,
                    EncodingKind.E => (address + form.Length + (sbyte)memory[a]) & 0xFFFF,
                    _ => memory[a],
                };
            }
            pos += item.Size;
        }
        return null;
    }

    // ----- Source -----------------------------------------------------------------------

    private sealed class Writer(byte[] memory, Tracer tracer, IReadOnlyList<EntryPoint> entries)
    {
        private const int CommentColumn = 40;
        private readonly Dictionary<int, string> _labels = [];
        private int _start, _end;

        public ProgramDisassembly Write(string? title)
        {
            var code = tracer.Code;
            if (code.Count == 0)
                return new ProgramDisassembly("", 0, 0, 0, 0, 0, entries);

            // The program: its code plus the data the code points to (LD HL,message...).
            _start = code.Keys.First();
            _end = tracer.End;
            var references = new SortedSet<int>();
            foreach (var (address, form) in code)
                if (form.Template.Contains("{nn}") && !IsFlow(form.Template) &&
                    Operand(form, memory, address, EncodingKind.NN) is >= DataFloor and var value)
                    references.Add(value);
            // Only addresses close to the program grow it: far ones are buffers, constants...
            int lastData = -1;
            for (bool grown = true; grown;)
            {
                grown = false;
                foreach (int value in references)
                {
                    if (value >= _start && value < Math.Max(_end, lastData + 1)) continue;
                    if (value < _start - MaxDataGap || value >= Math.Max(_end, lastData + 1) + MaxDataGap) continue;
                    _start = Math.Min(_start, value);
                    lastData = Math.Max(lastData, value);
                    grown = true;
                }
            }
            if (lastData >= _end)
            {
                // The last data block has no known length: take it up to a gap of empty memory.
                _end = lastData + 1;
                int limit = Math.Min(0x10000, _end + MaxTrailingData), zeros = 0;
                while (_end < limit && zeros < 8) zeros = memory[_end++] == 0 ? zeros + 1 : 0;
                _end -= zeros;
            }

            foreach (var e in entries)
                if (code.ContainsKey(e.Address)) { if (e.Name != null) _labels[e.Address] = e.Name; else Label(e.Address, 'L'); }
            foreach (int a in tracer.Calls) Label(a, 'S');
            foreach (int a in tracer.Jumps) Label(a, 'L');
            foreach (var (address, form) in code) Text(address, form);   // creates the data labels

            var sb = new StringBuilder();
            Header(sb, title);
            sb.Append("        ORG ").AppendLine(Hex(_start)).AppendLine();

            int codeBytes = 0;
            int addr = _start;
            while (addr < _end)
            {
                if (_labels.TryGetValue(addr, out var label))
                {
                    if (tracer.Calls.Contains(addr) || entries.Any(e => e.Address == addr)) BlankLine(sb);
                    sb.Append(label).AppendLine(":");
                }
                if (code.TryGetValue(addr, out var form))
                {
                    var bytes = memory.AsSpan(addr, form.Length);
                    if (IsCanonical(form))
                        Line(sb, Text(addr, form), $"{Hex(addr)}  {string.Join(" ", bytes.ToArray().Select(b => b.ToString("X2")))}");
                    else // the assembler would choose another encoding: keep the original bytes
                        Line(sb, "DEFB " + string.Join(",", bytes.ToArray().Select(b => Z80Disassembler.Hex(b, 2))),
                            Loc.T($"{Hex(addr)}  {Text(addr, form)} (codificación alternativa)", $"{Hex(addr)}  {Text(addr, form)} (alternative encoding)"));
                    codeBytes += form.Length;
                    string t = form.Template;
                    addr += form.Length;
                    if (t is "RET" or "RETI" or "RETN" or "JP {nn}" or "JR {e}" || t.StartsWith("JP (")) BlankLine(sb);
                }
                else
                {
                    int next = addr + 1;
                    while (next < _end && !code.ContainsKey(next) && !_labels.ContainsKey(next)) next++;
                    Data(sb, addr, next);
                    addr = next;
                }
            }

            return new ProgramDisassembly(sb.ToString(), _start, _end, code.Count, codeBytes,
                _end - _start - codeBytes, entries);
        }

        private void Header(StringBuilder sb, string? title)
        {
            if (title != null) sb.AppendLine($"; {title}");
            sb.AppendLine(Loc.T($"; Desensamblado de {Hex(_start)} a {Hex(_end - 1)} siguiendo el flujo del programa desde:", $"; Disassembly from {Hex(_start)} to {Hex(_end - 1)} following the program flow from:"));
            foreach (var e in entries)
            {
                string traced = tracer.Code.ContainsKey(e.Address) ? "" : Loc.T(" (no se pudo seguir)", " (could not be traced)");
                sb.AppendLine($";   {Hex(e.Address)}  {e.Name ?? Name(e.Address)}: {e.Description}{traced}");
            }
            sb.AppendLine(Loc.T("; Etiquetas: S = subrutina (CALL), L = salto, D = datos. Lo que no se alcanza", "; Labels: S = subroutine (CALL), L = jump, D = data. Whatever is not reached"));
            sb.AppendLine(Loc.T("; siguiendo el código queda como DEFB/DEFM/DEFS: puede ser gráficos, textos, tablas...", "; by following the code is left as DEFB/DEFM/DEFS: it may be graphics, texts, tables..."));
            sb.AppendLine(Loc.T("; o código al que solo se llega por saltos calculados (JP (HL), tablas de direcciones).", "; or code only reached through computed jumps (JP (HL), address tables)."));
            sb.AppendLine();
        }

        private string Name(int address) => _labels.TryGetValue(address, out var n) ? n : "L" + address.ToString("X4");

        private void Label(int address, char prefix)
        {
            if (address < _start || address >= _end || _labels.ContainsKey(address)) return;
            int owner = tracer.Owner[address];
            if (owner >= 0 && owner != address) { Label(owner, 'L'); return; }
            if (prefix == 'D' && tracer.Code.ContainsKey(address)) prefix = 'L';
            _labels[address] = prefix + address.ToString("X4");
        }

        /// <summary>A reference to an address of the program: its label, label+offset, or null if outside.</summary>
        private string? Reference(int address, char prefix)
        {
            if (address < _start || address >= _end) return null;
            int owner = tracer.Owner[address];
            if (owner >= 0 && owner != address)
            {
                Label(owner, 'L');
                return $"{_labels[owner]}+{address - owner}";
            }
            Label(address, prefix);
            return _labels[address];
        }

        private string Text(int address, InstructionForm form)
        {
            string template = form.Template;
            bool flow = IsFlow(template);
            if (template.Contains("{nn}") &&
                Reference(Operand(form, memory, address, EncodingKind.NN)!.Value, flow ? (template.StartsWith("CALL ") ? 'S' : 'L') : 'D') is { } nn)
                template = template.Replace("{nn}", nn);
            if (template.Contains("{e}") && Reference(Operand(form, memory, address, EncodingKind.E)!.Value, 'L') is { } e)
                template = template.Replace("{e}", e);
            var bytes = memory.AsSpan(address, form.Length).ToArray();
            return Z80Disassembler.Format(form with { Template = template }, bytes, (ushort)address);
        }

        private static void BlankLine(StringBuilder sb)
        {
            if (!sb.ToString(Math.Max(0, sb.Length - 4), Math.Min(4, sb.Length)).EndsWith(Environment.NewLine + Environment.NewLine)) sb.AppendLine();
        }

        private static void Line(StringBuilder sb, string text, string comment)
        {
            string line = "        " + text;
            sb.Append(line.Length < CommentColumn ? line.PadRight(CommentColumn) : line + " ").Append("; ").AppendLine(comment);
        }

        private static bool IsText(byte b) =>
            b is >= 0x20 and <= 0x7E && b is not ((byte)'"' or (byte)'\'' or (byte)';' or (byte)',' or (byte)'\\' or 0x60);

        /// <summary>Bytes no code reaches: repeated runs as DEFS, text as DEFM, the rest DEFB.</summary>
        private void Data(StringBuilder sb, int from, int to)
        {
            var pending = new List<byte>();
            int pendingAt = from;
            void Flush()
            {
                for (int i = 0; i < pending.Count; i += 8)
                {
                    var chunk = pending.Skip(i).Take(8).Select(b => Z80Disassembler.Hex(b, 2));
                    Line(sb, "DEFB " + string.Join(",", chunk), Hex(pendingAt + i));
                }
                pending.Clear();
            }

            int a = from;
            while (a < to)
            {
                int run = 1;
                while (a + run < to && memory[a + run] == memory[a]) run++;
                if (run >= 8)
                {
                    Flush();
                    Line(sb, $"DEFS {run},{Z80Disassembler.Hex(memory[a], 2)}", Hex(a));
                    a += run;
                    pendingAt = a;
                    continue;
                }

                int text = 0;
                while (a + text < to && IsText(memory[a + text]) && text < 32) text++;
                if (text >= 5)
                {
                    Flush();
                    string s = Encoding.ASCII.GetString(memory, a, text);
                    string line = $"DEFM \"{s}\"";
                    int length = text;
                    // Spectrum habit: the last character of a message has bit 7 set.
                    if (a + text < to && memory[a + text] >= 0x80 && char.IsAsciiLetterOrDigit((char)(memory[a + text] & 0x7F)))
                    {
                        line += $",'{(char)(memory[a + text] & 0x7F)}'+$80";
                        length++;
                    }
                    Line(sb, line, Hex(a));
                    a += length;
                    pendingAt = a;
                    continue;
                }

                if (pending.Count == 0) pendingAt = a;
                pending.Add(memory[a++]);
            }
            Flush();
        }
    }
}

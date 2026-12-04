using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Core.Asm;

public sealed record AsmListingLine(int Line, int Address, byte[] Bytes, string Source);

public sealed record AsmSegment(int Address, byte[] Bytes)
{
    public int End => Address + Bytes.Length;
}

/// <summary>Output of the assembler: code, listing, symbols and problems.</summary>
public sealed class AsmResult
{
    public required IReadOnlyList<Diagnostic> Diagnostics { get; init; }
    public required IReadOnlyList<AsmListingLine> Listing { get; init; }
    public required IReadOnlyList<AsmSegment> Segments { get; init; }
    public required IReadOnlyDictionary<string, int> Symbols { get; init; }
    public required int EntryPoint { get; init; }

    public bool HasErrors => Diagnostics.Any(d => d.IsError);
    public int ByteCount => Segments.Sum(s => s.Bytes.Length);
    public int Start => Segments.Count == 0 ? EntryPoint : Segments.Min(s => s.Address);
    public int End => Segments.Count == 0 ? EntryPoint : Segments.Max(s => s.End);

    /// <summary>All the code as one block from <see cref="Start"/> to <see cref="End"/> (gaps filled with 0).</summary>
    public byte[] Flatten()
    {
        var image = new byte[End - Start];
        foreach (var s in Segments) s.Bytes.CopyTo(image, s.Address - Start);
        return image;
    }

    public string ListingText()
    {
        var sb = new StringBuilder();
        foreach (var line in Listing)
        {
            string bytes = string.Join(" ", line.Bytes.Take(4).Select(b => b.ToString("X2")));
            if (line.Bytes.Length > 4) bytes += "…";
            string address = line.Bytes.Length > 0 || line.Source.TrimStart().Length > 0 ? line.Address.ToString("X4") : "    ";
            sb.Append(address).Append("  ").Append(bytes.PadRight(13)).Append(' ').AppendLine(line.Source);
        }
        return sb.ToString();
    }
}

/// <summary>
/// Two-pass Z80 assembler. Instructions are matched against the forms produced by
/// <see cref="Z80Disassembler"/>, so assembler and disassembler always agree.
/// </summary>
/// <remarks>
/// Syntax: <c>label: MNEMONIC operands ; comment</c> (a label in column 0 may omit the colon).
/// Numbers: 123, $FF, #FF, 0xFF, 0FFh, %1010, 1010b, 'A'. <c>$</c> alone is the current address.
/// Directives: ORG, EQU, DEFB/DB/DEFM/DM, DEFW/DW, DEFS/DS, ENT, END.
/// </remarks>
public static partial class Z80Assembler
{
    public const int DefaultOrigin = 32768;

    private static readonly Dictionary<string, InstructionForm> Forms =
        Z80Disassembler.AllForms.ToDictionary(f => f.Template, StringComparer.Ordinal);

    private static readonly HashSet<string> Mnemonics =
        Forms.Keys.Select(t => t.Split(' ')[0]).ToHashSet(StringComparer.OrdinalIgnoreCase);

    private static readonly HashSet<string> Directives = new(StringComparer.OrdinalIgnoreCase)
    {
        "ORG", "EQU", "DEFB", "DB", "BYTE", "DEFM", "DM", "DEFW", "DW", "WORD", "DEFS", "DS", "BLOCK", "END", "ENT",
    };

    private static readonly HashSet<string> Registers = new(StringComparer.OrdinalIgnoreCase)
    {
        "A", "B", "C", "D", "E", "H", "L", "I", "R", "F", "IXH", "IXL", "IYH", "IYL",
        "HL", "DE", "BC", "SP", "AF", "IX", "IY", "NZ", "Z", "NC", "PO", "PE", "P", "M",
    };

    [GeneratedRegex(@"\bAF'", RegexOptions.IgnoreCase)]
    private static partial Regex AlternateAf();

    [GeneratedRegex(@"^\(\s*(IX|IY)\s*([+-].*)\)$", RegexOptions.IgnoreCase)]
    private static partial Regex IndexedOperand();

    /// <summary>Evaluates an expression such as "$4000", "start+5" or "23606" with the given symbols.</summary>
    public static int? TryEvaluate(string expression, IReadOnlyDictionary<string, int>? symbols = null)
    {
        var state = new AssemblyState(new Dictionary<string, int>(symbols ?? new Dictionary<string, int>(), StringComparer.OrdinalIgnoreCase))
        {
            Pass = 2,
        };
        try
        {
            return Evaluate(expression, state, mustResolve: true, out _);
        }
        catch (AsmException)
        {
            return null;
        }
    }

    public static bool IsMnemonic(string word) => Mnemonics.Contains(word);
    public static bool IsDirective(string word) => Directives.Contains(word);
    public static bool IsRegister(string word) => Registers.Contains(word) || word.Equals("AF'", StringComparison.OrdinalIgnoreCase);

    private sealed class AsmException(string message) : Exception(message);

    private sealed record ParsedLine(int Index, string Source, string? Label, string? Mnemonic, List<string> Operands);

    private enum CandidateKind { Literal, Value, Index }

    private readonly record struct Candidate(string Form, CandidateKind Kind, string? Expression = null);

    // ----- Entry point -----------------------------------------------------------

    public static AsmResult Assemble(string source)
    {
        var diagnostics = new List<Diagnostic>();
        var lines = new List<ParsedLine>();
        string[] text = source.Replace("\r\n", "\n").Split('\n');
        for (int i = 0; i < text.Length; i++)
        {
            try { lines.Add(Parse(i, text[i])); }
            catch (AsmException ex) { diagnostics.Add(Error(i, text[i], ex.Message)); }
        }

        var symbols = new Dictionary<string, int>(StringComparer.OrdinalIgnoreCase);
        var state = new AssemblyState(symbols);

        // Pass 1: addresses of every label. Pass 2: code.
        RunPass(lines, state, pass: 1, diagnostics, null, null);
        if (diagnostics.Any(d => d.IsError))
            return new AsmResult { Diagnostics = diagnostics, Listing = [], Segments = [], Symbols = symbols, EntryPoint = DefaultOrigin };

        var listing = new List<AsmListingLine>();
        var output = new SortedDictionary<int, byte>();
        RunPass(lines, state, pass: 2, diagnostics, listing, output);

        return new AsmResult
        {
            Diagnostics = diagnostics,
            Listing = listing,
            Segments = BuildSegments(output),
            Symbols = symbols,
            EntryPoint = state.Entry ?? state.FirstCode ?? DefaultOrigin,
        };
    }

    private sealed class AssemblyState(Dictionary<string, int> symbols)
    {
        public Dictionary<string, int> Symbols { get; } = symbols;
        public int Address;
        public int? Entry;
        public int? FirstCode;
        public int Pass;
    }

    private static void RunPass(List<ParsedLine> lines, AssemblyState state, int pass, List<Diagnostic> diagnostics,
        List<AsmListingLine>? listing, SortedDictionary<int, byte>? output)
    {
        state.Pass = pass;
        state.Address = DefaultOrigin;
        state.Entry = null;
        state.FirstCode = null;

        foreach (var line in lines)
        {
            int lineAddress = state.Address;
            byte[] bytes = [];
            try
            {
                bool end = AssembleLine(line, state, out bytes);
                if (listing != null) listing.Add(new AsmListingLine(line.Index, lineAddress, bytes, line.Source));
                if (output != null)
                    for (int i = 0; i < bytes.Length; i++) output[(lineAddress + i) & 0xFFFF] = bytes[i];
                if (end) break;
            }
            catch (AsmException ex)
            {
                if (pass == 2 || !ex.Message.StartsWith(Loc.T("Símbolo no definido", "Undefined symbol"), StringComparison.Ordinal))
                    diagnostics.Add(Error(line.Index, line.Source, ex.Message));
                listing?.Add(new AsmListingLine(line.Index, lineAddress, [], line.Source));
            }
        }
    }

    /// <summary>Assembles one line; returns true at END.</summary>
    private static bool AssembleLine(ParsedLine line, AssemblyState state, out byte[] bytes)
    {
        bytes = [];
        string? mnemonic = line.Mnemonic?.ToUpperInvariant();

        if (line.Label != null)
        {
            if (mnemonic == "EQU")
            {
                if (line.Operands.Count != 1) throw new AsmException(Loc.T("EQU necesita un valor: etiqueta EQU valor.", "EQU needs a value: label EQU value."));
                int value = Evaluate(line.Operands[0], state, mustResolve: false, out _);
                Define(line.Label, value, state, isEqu: true);
                return false;
            }
            Define(line.Label, state.Address, state, isEqu: false);
        }
        if (mnemonic == null) return false;

        switch (mnemonic)
        {
            case "EQU":
                throw new AsmException(Loc.T("EQU necesita una etiqueta delante: nombre EQU valor.", "EQU needs a label before it: name EQU value."));

            case "ORG":
                RequireOperands(line, 1);
                state.Address = Evaluate(line.Operands[0], state, mustResolve: true, out _) & 0xFFFF;
                return false;

            case "ENT":
                RequireOperands(line, 1);
                state.Entry = Evaluate(line.Operands[0], state, mustResolve: state.Pass == 2, out _);
                return false;

            case "END":
                if (line.Operands.Count == 1) state.Entry = Evaluate(line.Operands[0], state, mustResolve: state.Pass == 2, out _);
                return true;

            case "DEFB" or "DB" or "BYTE" or "DEFM" or "DM":
            {
                var data = new List<byte>();
                foreach (string operand in line.Operands)
                {
                    string o = operand.Trim();
                    if (o.Length >= 2 && (o[0] == '"' || (o[0] == '\'' && o.Length != 3)) && o[^1] == o[0])
                    {
                        foreach (char c in o[1..^1]) data.Add(SpectrumChar(c));
                        continue;
                    }
                    int value = Evaluate(o, state, mustResolve: state.Pass == 2, out _);
                    CheckRange(value, -128, 255, Loc.T("Byte fuera de rango (-128 a 255)", "Byte out of range (-128 to 255)"));
                    data.Add((byte)value);
                }
                bytes = [.. data];
                break;
            }

            case "DEFW" or "DW" or "WORD":
            {
                var data = new List<byte>();
                foreach (string operand in line.Operands)
                {
                    int value = Evaluate(operand, state, mustResolve: state.Pass == 2, out _);
                    CheckRange(value, -32768, 65535, Loc.T("Palabra fuera de rango (-32768 a 65535)", "Word out of range (-32768 to 65535)"));
                    data.Add((byte)value);
                    data.Add((byte)(value >> 8));
                }
                bytes = [.. data];
                break;
            }

            case "DEFS" or "DS" or "BLOCK":
            {
                if (line.Operands.Count is < 1 or > 2) throw new AsmException(Loc.T("DEFS necesita un tamaño y, opcionalmente, un valor de relleno.", "DEFS needs a size and, optionally, a fill value."));
                int count = Evaluate(line.Operands[0], state, mustResolve: true, out _);
                CheckRange(count, 0, 65535, Loc.T("Tamaño de DEFS no válido", "Invalid DEFS size"));
                int fill = line.Operands.Count == 2 ? Evaluate(line.Operands[1], state, mustResolve: state.Pass == 2, out _) : 0;
                bytes = Enumerable.Repeat((byte)fill, count).ToArray();
                break;
            }

            default:
                bytes = AssembleInstruction(mnemonic, line.Operands, state);
                break;
        }

        if (bytes.Length > 0)
        {
            if (state.Address + bytes.Length > 0x10000) throw new AsmException(Loc.T("El código pasa de la dirección 65535.", "The code goes past address 65535."));
            state.FirstCode ??= state.Address;
            state.Address += bytes.Length;
        }
        return false;
    }

    private static void Define(string label, int value, AssemblyState state, bool isEqu)
    {
        if (IsRegister(label) || IsMnemonic(label))
            throw new AsmException(Loc.T($"«{label}» es un registro o una instrucción: no puede usarse como etiqueta.", $"«{label}» is a register or an instruction: it cannot be used as a label."));
        if (state.Pass == 1 && state.Symbols.ContainsKey(label))
            throw new AsmException(Loc.T($"La etiqueta «{label}» está repetida.", $"The label «{label}» is duplicated."));
        if (state.Pass == 1 || isEqu) state.Symbols[label] = value;
    }

    private static void RequireOperands(ParsedLine line, int count)
    {
        if (line.Operands.Count != count)
            throw new AsmException(Loc.T($"{line.Mnemonic!.ToUpperInvariant()} necesita {count} {(count == 1 ? "valor" : "valores")}.", $"{line.Mnemonic!.ToUpperInvariant()} needs {count} {(count == 1 ? "value" : "values")}."));
    }

    private static byte SpectrumChar(char c) => c switch { '£' => 0x60, '©' => 0x7F, _ => (byte)c };

    // ----- Instructions --------------------------------------------------------------

    private static byte[] AssembleInstruction(string mnemonic, List<string> operands, AssemblyState state)
    {
        if (!Mnemonics.Contains(mnemonic) && !Directives.Contains(mnemonic))
            throw new AsmException(Loc.T($"Instrucción desconocida: «{mnemonic}».", $"Unknown instruction: «{mnemonic}»."));

        var attempts = new List<List<string>> { operands };
        // Accepted short and long forms: ADD B = ADD A,B; SUB A,B = SUB B; EX AF,AF = EX AF,AF'; JP HL = JP (HL).
        if (mnemonic is "ADD" or "ADC" or "SBC" && operands.Count == 1) attempts.Add(["A", operands[0]]);
        if (mnemonic is "SUB" or "AND" or "OR" or "XOR" or "CP" && operands.Count == 2 &&
            operands[0].Trim().Equals("A", StringComparison.OrdinalIgnoreCase)) attempts.Add([operands[1]]);
        if (mnemonic == "EX" && operands.Count == 2 && operands.All(o => o.Trim().Equals("AF", StringComparison.OrdinalIgnoreCase)))
            attempts.Add(["AF", "AF_ALT"]);
        if (mnemonic == "JP" && operands.Count == 1 && operands[0].Trim().ToUpperInvariant() is "HL" or "IX" or "IY")
            attempts.Add([$"({operands[0].Trim()})"]);

        foreach (var attempt in attempts)
        {
            if (TryMatch(mnemonic, attempt, state, out var form, out var expressions))
                return Encode(form!, expressions, state);
        }

        string written = operands.Count == 0 ? mnemonic : $"{mnemonic} {string.Join(",", operands.Select(o => o.Trim()))}";
        throw new AsmException(Loc.T($"La instrucción «{written.Replace("AF_ALT", "AF'")}» no existe en el Z80 (revisa los registros y operandos).", $"The instruction «{written.Replace("AF_ALT", "AF'")}» does not exist on the Z80 (check the registers and operands)."));
    }

    private static bool TryMatch(string mnemonic, List<string> operands, AssemblyState state,
        out InstructionForm? form, out List<string> expressions)
    {
        var options = operands.Select((o, i) => Candidates(mnemonic, o.Trim(), i, state)).ToList();
        foreach (var combination in Combine(options, 0))
        {
            string key = combination.Count == 0 ? mnemonic : mnemonic + " " + string.Join(",", combination.Select(c => c.Form));
            if (Forms.TryGetValue(key, out form))
            {
                expressions = [.. combination.Where(c => c.Kind != CandidateKind.Literal).Select(c => c.Expression!)];
                return true;
            }
        }
        form = null;
        expressions = [];
        return false;
    }

    private static IEnumerable<List<Candidate>> Combine(List<List<Candidate>> options, int index)
    {
        if (index == options.Count)
        {
            yield return [];
            yield break;
        }
        foreach (var candidate in options[index])
            foreach (var rest in Combine(options, index + 1))
                yield return [candidate, .. rest];
    }

    /// <summary>The shapes an operand may take, most specific first.</summary>
    private static List<Candidate> Candidates(string mnemonic, string operand, int position, AssemblyState state)
    {
        string compact = operand.Replace(" ", "").ToUpperInvariant();
        if (compact.Length == 0) throw new AsmException(Loc.T("Falta un operando.", "An operand is missing."));
        if (compact == "AF_ALT") return [new("AF'", CandidateKind.Literal)];
        if (Registers.Contains(compact)) return [new(compact, CandidateKind.Literal)];
        if (compact is "(HL)" or "(BC)" or "(DE)" or "(SP)" or "(C)") return [new(compact, CandidateKind.Literal)];
        if (compact is "(IX)" or "(IY)")
            return [new(compact, CandidateKind.Literal), new($"({compact[1..3]}{{d}})", CandidateKind.Index, "0")];

        var indexed = IndexedOperand().Match(operand);
        if (indexed.Success)
            return [new($"({indexed.Groups[1].Value.ToUpperInvariant()}{{d}})", CandidateKind.Index, indexed.Groups[2].Value)];

        // Numbers that are part of the instruction itself: BIT 3,A / IM 1 / RST 16.
        if ((mnemonic is "BIT" or "SET" or "RES" && position == 0) || mnemonic is "IM" or "RST")
        {
            int value = Evaluate(operand, state, mustResolve: true, out _);
            string literal = mnemonic == "RST" ? Z80Disassembler.Hex(value, 2) : value.ToString(CultureInfo.InvariantCulture);
            return [new(literal, CandidateKind.Literal)];
        }

        if (IsWrapped(operand))
        {
            string inner = operand.Trim()[1..^1];
            return [new("({nn})", CandidateKind.Value, inner), new("({n})", CandidateKind.Value, inner)];
        }
        var candidates = new List<Candidate>
        {
            new("{n}", CandidateKind.Value, operand), new("{nn}", CandidateKind.Value, operand), new("{e}", CandidateKind.Value, operand),
        };
        // A fixed number in the instruction itself (OUT (C),0).
        try
        {
            int fixedValue = Evaluate(operand, state, mustResolve: false, out bool resolved);
            if (resolved) candidates.Add(new(fixedValue.ToString(CultureInfo.InvariantCulture), CandidateKind.Literal));
        }
        catch (AsmException)
        {
            // Not a valid expression: the error is reported when it is encoded.
        }
        return candidates;
    }

    /// <summary>True for "(expr)" where the parentheses enclose the whole operand.</summary>
    private static bool IsWrapped(string operand)
    {
        string o = operand.Trim();
        if (o.Length < 2 || o[0] != '(' || o[^1] != ')') return false;
        int depth = 0;
        for (int i = 0; i < o.Length; i++)
        {
            if (o[i] == '(') depth++;
            else if (o[i] == ')' && --depth == 0 && i < o.Length - 1) return false;
        }
        return true;
    }

    private static byte[] Encode(InstructionForm form, List<string> expressions, AssemblyState state)
    {
        var bytes = new List<byte>(form.Length);
        int next = 0;
        foreach (var item in form.Encoding)
        {
            if (item.Kind == EncodingKind.Fixed)
            {
                bytes.Add(item.Value);
                continue;
            }
            int value = Evaluate(expressions[next++], state, mustResolve: state.Pass == 2, out bool resolved);
            switch (item.Kind)
            {
                case EncodingKind.N:
                    if (resolved) CheckRange(value, -128, 255, Loc.T("Valor fuera de rango para un byte (-128 a 255)", "Value out of range for a byte (-128 to 255)"));
                    bytes.Add((byte)value);
                    break;
                case EncodingKind.NN:
                    if (resolved) CheckRange(value, -32768, 65535, Loc.T("Valor fuera de rango para una palabra (-32768 a 65535)", "Value out of range for a word (-32768 to 65535)"));
                    bytes.Add((byte)value);
                    bytes.Add((byte)(value >> 8));
                    break;
                case EncodingKind.D:
                    if (resolved) CheckRange(value, -128, 127, Loc.T("Desplazamiento de índice fuera de rango (-128 a 127)", "Index offset out of range (-128 to 127)"));
                    bytes.Add((byte)value);
                    break;
                case EncodingKind.E:
                    int offset = value - (state.Address + form.Length);
                    if (resolved && state.Pass == 2)
                        CheckRange(offset, -128, 127, Loc.T($"Salto relativo demasiado lejos ({offset} bytes; máximo -128 a +127): usa JP", $"Relative jump too far ({offset} bytes; maximum -128 to +127): use JP"));
                    bytes.Add((byte)offset);
                    break;
            }
        }
        return [.. bytes];
    }

    private static void CheckRange(int value, int min, int max, string message)
    {
        if (value < min || value > max) throw new AsmException($"{message}: {value}.");
    }

    // ----- Parsing ---------------------------------------------------------------------

    private static ParsedLine Parse(int index, string source)
    {
        string code = StripComment(AlternateAf().Replace(source, "AF_ALT"));
        int i = 0;
        string? label = null;

        if (code.Length > 0 && !char.IsWhiteSpace(code[0]))
        {
            int start = i;
            while (i < code.Length && IsIdentifierChar(code[i], i == start)) i++;
            string word = code[start..i];
            if (word.Length == 0) throw new AsmException(Loc.T($"Carácter inesperado «{code[0]}».", $"Unexpected character «{code[0]}»."));
            if (i < code.Length && code[i] == ':') { label = word; i++; }
            else if (IsMnemonic(word) || IsDirective(word)) i = start;
            else label = word;
        }
        else
        {
            // "  label: instruction" (indented label with a colon).
            int j = i;
            while (j < code.Length && char.IsWhiteSpace(code[j])) j++;
            int start = j;
            while (j < code.Length && IsIdentifierChar(code[j], j == start)) j++;
            if (j > start && j < code.Length && code[j] == ':') { label = code[start..j]; i = j + 1; }
        }

        while (i < code.Length && char.IsWhiteSpace(code[i])) i++;
        if (i >= code.Length) return new ParsedLine(index, source, label, null, []);

        int m = i;
        while (i < code.Length && char.IsAsciiLetterOrDigit(code[i])) i++;
        string mnemonic = code[m..i];
        if (mnemonic.Length == 0) throw new AsmException(Loc.T($"Se esperaba una instrucción y se encontró «{code[m]}».", $"An instruction was expected and «{code[m]}» was found."));
        if (label != null && IsRegister(label)) throw new AsmException(Loc.T($"«{label}» es un registro: no puede usarse como etiqueta.", $"«{label}» is a register: it cannot be used as a label."));

        return new ParsedLine(index, source, label, mnemonic, SplitOperands(code[i..]));
    }

    private static bool IsIdentifierChar(char c, bool first) =>
        char.IsAsciiLetter(c) || c is '_' or '.' or '@' || (!first && char.IsAsciiDigit(c));

    private static string StripComment(string line)
    {
        char quote = '\0';
        for (int i = 0; i < line.Length; i++)
        {
            char c = line[i];
            if (quote != '\0') { if (c == quote) quote = '\0'; }
            else if (c is '"' or '\'') quote = c;
            else if (c == ';') return line[..i].TrimEnd();
        }
        return line.TrimEnd();
    }

    private static List<string> SplitOperands(string text)
    {
        var result = new List<string>();
        if (string.IsNullOrWhiteSpace(text)) return result;
        int depth = 0, start = 0;
        char quote = '\0';
        for (int i = 0; i < text.Length; i++)
        {
            char c = text[i];
            if (quote != '\0') { if (c == quote) quote = '\0'; continue; }
            if (c is '"' or '\'') quote = c;
            else if (c == '(') depth++;
            else if (c == ')') depth--;
            else if (c == ',' && depth == 0) { result.Add(text[start..i].Trim()); start = i + 1; }
        }
        result.Add(text[start..].Trim());
        return result;
    }

    private static Diagnostic Error(int line, string source, string message) =>
        new(line, 0, Math.Max(1, source.TrimEnd().Length), message, DiagnosticSeverity.Error);

    private static List<AsmSegment> BuildSegments(SortedDictionary<int, byte> output)
    {
        var segments = new List<AsmSegment>();
        var current = new List<byte>();
        int start = -1, previous = -2;
        foreach (var (address, value) in output)
        {
            if (address != previous + 1 && current.Count > 0)
            {
                segments.Add(new AsmSegment(start, [.. current]));
                current.Clear();
            }
            if (current.Count == 0) start = address;
            current.Add(value);
            previous = address;
        }
        if (current.Count > 0) segments.Add(new AsmSegment(start, [.. current]));
        return segments;
    }

    // ----- Expressions -------------------------------------------------------------------

    private static int Evaluate(string expression, AssemblyState state, bool mustResolve, out bool resolved)
    {
        var parser = new ExpressionParser(expression, state);
        int value = parser.Parse();
        resolved = !parser.Unresolved;
        if (parser.Unresolved && mustResolve)
            throw new AsmException(Loc.T($"Símbolo no definido: «{parser.UnresolvedName}».", $"Undefined symbol: «{parser.UnresolvedName}»."));
        return value;
    }

    /// <summary>Precedence: | ^ & (shifts) + - * / % and unary - + ~.</summary>
    private sealed class ExpressionParser(string text, AssemblyState state)
    {
        private int _pos;

        public bool Unresolved { get; private set; }
        public string? UnresolvedName { get; private set; }

        public int Parse()
        {
            if (string.IsNullOrWhiteSpace(text)) throw new AsmException(Loc.T("Falta un valor.", "A value is missing."));
            int value = Binary(0);
            SkipSpaces();
            if (_pos < text.Length) throw new AsmException(Loc.T($"No se entiende «{text[_pos..].Trim()}» en «{text.Trim()}».", $"Cannot understand «{text[_pos..].Trim()}» in «{text.Trim()}»."));
            return value;
        }

        private static readonly string[][] Levels = [["|"], ["^"], ["&"], ["<<", ">>"], ["+", "-"], ["*", "/", "%"]];

        private int Binary(int level)
        {
            if (level == Levels.Length) return Unary();
            int left = Binary(level + 1);
            while (true)
            {
                SkipSpaces();
                string? op = Levels[level].FirstOrDefault(o => string.CompareOrdinal(text, _pos, o, 0, o.Length) == 0);
                if (op == null) return left;
                _pos += op.Length;
                int right = Binary(level + 1);
                left = op switch
                {
                    "|" => left | right,
                    "^" => left ^ right,
                    "&" => left & right,
                    "<<" => left << right,
                    ">>" => left >> right,
                    "+" => left + right,
                    "-" => left - right,
                    "*" => left * right,
                    "/" => right == 0 ? throw new AsmException(Loc.T("División entre cero.", "Division by zero.")) : left / right,
                    _ => right == 0 ? throw new AsmException(Loc.T("División entre cero.", "Division by zero.")) : left % right,
                };
            }
        }

        private int Unary()
        {
            SkipSpaces();
            if (_pos < text.Length)
            {
                switch (text[_pos])
                {
                    case '-': _pos++; return -Unary();
                    case '+': _pos++; return Unary();
                    case '~': _pos++; return ~Unary();
                }
            }
            return Primary();
        }

        private int Primary()
        {
            SkipSpaces();
            if (_pos >= text.Length) throw new AsmException(Loc.T($"Falta un valor en «{text.Trim()}».", $"A value is missing in «{text.Trim()}»."));
            char c = text[_pos];

            if (c == '(')
            {
                _pos++;
                int value = Binary(0);
                SkipSpaces();
                if (_pos >= text.Length || text[_pos] != ')') throw new AsmException(Loc.T($"Falta «)» en «{text.Trim()}».", $"Missing «)» in «{text.Trim()}»."));
                _pos++;
                return value;
            }
            if (c is '\'' or '"')
            {
                if (_pos + 2 < text.Length && text[_pos + 2] == c)
                {
                    int ch = SpectrumChar(text[_pos + 1]);
                    _pos += 3;
                    return ch;
                }
                throw new AsmException(Loc.T($"Carácter mal escrito en «{text.Trim()}» (usa 'A').", $"Badly written character in «{text.Trim()}» (use 'A')."));
            }
            if (c == '$' || c == '#')
            {
                _pos++;
                if (c == '$' && (_pos >= text.Length || !Uri.IsHexDigit(text[_pos]))) return state.Address; // $ = here
                return ReadDigits(16);
            }
            if (c == '%')
            {
                _pos++;
                return ReadDigits(2);
            }
            if (char.IsAsciiDigit(c)) return ReadNumber();
            if (char.IsAsciiLetter(c) || c is '_' or '.' or '@')
            {
                int start = _pos;
                while (_pos < text.Length && (char.IsAsciiLetterOrDigit(text[_pos]) || text[_pos] is '_' or '.' or '@')) _pos++;
                string name = text[start.._pos];
                if (state.Symbols.TryGetValue(name, out int value)) return value;
                if (IsRegister(name)) throw new AsmException(Loc.T($"«{name}» es un registro y aquí se esperaba un valor.", $"«{name}» is a register and a value was expected here."));
                Unresolved = true;
                UnresolvedName ??= name;
                return 0;
            }
            throw new AsmException(Loc.T($"Carácter inesperado «{c}» en «{text.Trim()}».", $"Unexpected character «{c}» in «{text.Trim()}»."));
        }

        private int ReadDigits(int radix)
        {
            int start = _pos;
            while (_pos < text.Length && Uri.IsHexDigit(text[_pos]) && DigitValue(text[_pos]) < radix) _pos++;
            if (_pos == start) throw new AsmException(Loc.T($"Número mal escrito en «{text.Trim()}».", $"Badly written number in «{text.Trim()}»."));
            return Convert.ToInt32(text[start.._pos], radix);
        }

        /// <summary>123, 0x1F, 0FFh, 1010b.</summary>
        private int ReadNumber()
        {
            if (text[_pos] == '0' && _pos + 1 < text.Length && text[_pos + 1] is 'x' or 'X')
            {
                _pos += 2;
                return ReadDigits(16);
            }
            int start = _pos;
            while (_pos < text.Length && char.IsAsciiLetterOrDigit(text[_pos])) _pos++;
            string token = text[start.._pos];
            try
            {
                if (token.EndsWith('h') || token.EndsWith('H')) return Convert.ToInt32(token[..^1], 16);
                if ((token.EndsWith('b') || token.EndsWith('B')) && token[..^1].All(ch => ch is '0' or '1'))
                    return Convert.ToInt32(token[..^1], 2);
                return int.Parse(token, NumberStyles.None, CultureInfo.InvariantCulture);
            }
            catch (Exception ex) when (ex is FormatException or OverflowException or ArgumentException)
            {
                throw new AsmException(Loc.T($"Número mal escrito: «{token}».", $"Badly written number: «{token}»."));
            }
        }

        private static int DigitValue(char c) => char.IsAsciiDigit(c) ? c - '0' : char.ToUpperInvariant(c) - 'A' + 10;

        private void SkipSpaces()
        {
            while (_pos < text.Length && char.IsWhiteSpace(text[_pos])) _pos++;
        }
    }
}

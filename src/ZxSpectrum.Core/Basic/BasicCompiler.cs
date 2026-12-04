namespace ZxSpectrum.Core.Basic;

/// <summary>One numbered line of the source.</summary>
public sealed class SourceLine
{
    public required int SourceIndex { get; init; }   // 0-based line in the text
    public required int Number { get; init; }        // BASIC line number
    public required int NumberColumn { get; init; }
    public required int NumberLength { get; init; }
    public required List<BasicToken> Tokens { get; init; }

    /// <summary>Line numbers this line jumps to or uses (GO TO, GO SUB, RUN, RESTORE...).</summary>
    public List<LineReference> References { get; } = [];
}

/// <summary>Result of analysing a .BAS text: lines, diagnostics and the tokenized program.</summary>
public sealed class BasicCompilation
{
    public required IReadOnlyList<SourceLine> Lines { get; init; }
    public required IReadOnlyList<Diagnostic> Diagnostics { get; init; }

    /// <summary>Settings written in a <c>REM @zxdev ...</c> line (see <see cref="RunDirectives"/>).</summary>
    public RunDirectives Directives { get; init; } = RunDirectives.None;

    public bool HasErrors => Diagnostics.Any(d => d.IsError);

    /// <summary>BASIC line number → 0-based line in the source text.</summary>
    public int? SourceIndexOf(int lineNumber) =>
        Lines.LastOrDefault(l => l.Number == lineNumber)?.SourceIndex;

    /// <summary>The program in the Spectrum's memory format, lines sorted by number.</summary>
    public byte[] ToProgramBytes()
    {
        if (HasErrors) throw new InvalidOperationException(Loc.T("El programa tiene errores de sintaxis.", "The program has syntax errors."));

        // A repeated line number replaces the earlier one, as when typing it on a Spectrum.
        var lines = Lines.GroupBy(l => l.Number).Select(g => g.Last()).OrderBy(l => l.Number);
        var program = new List<byte>();
        foreach (var line in lines)
        {
            var body = BasicTokenizer.TokenizeLine(line.Tokens);
            program.Add((byte)(line.Number >> 8));
            program.Add((byte)line.Number);
            program.Add((byte)body.Length);
            program.Add((byte)(body.Length >> 8));
            program.AddRange(body);
        }
        return [.. program];
    }
}

public static class BasicCompiler
{
    public const int MaxLineNumber = 9999;

    public static BasicCompilation Analyze(string source)
    {
        var diagnostics = new List<Diagnostic>();
        var lines = new List<SourceLine>();
        var references = new List<(int SourceIndex, LineReference Reference)>();
        var rems = new List<(string Text, int Line, int Column)>();

        string[] textLines = source.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
        for (int index = 0; index < textLines.Length; index++)
        {
            string text = textLines[index];
            int i = 0;
            while (i < text.Length && text[i] is ' ' or '\t') i++;
            if (i == text.Length) continue; // blank line

            int numberStart = i;
            while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
            if (i == numberStart)
            {
                diagnostics.Add(new Diagnostic(index, numberStart, text.Length - numberStart,
                    Loc.T("Falta el número de línea: cada línea debe empezar por un número (1-9999).", "Missing line number: every line must start with a number (1-9999)."), DiagnosticSeverity.Error));
                continue;
            }

            int numberLength = i - numberStart;
            int number = numberLength > 5 ? int.MaxValue : int.Parse(text.AsSpan(numberStart, numberLength));
            if (number > MaxLineNumber)
                diagnostics.Add(new Diagnostic(index, numberStart, numberLength,
                    Loc.T($"Número de línea fuera de rango: debe estar entre 1 y {MaxLineNumber}.", $"Line number out of range: it must be between 1 and {MaxLineNumber}."), DiagnosticSeverity.Error));
            else if (number == 0)
                diagnostics.Add(new Diagnostic(index, numberStart, numberLength,
                    Loc.T("La línea 0 funciona, pero en un Spectrum real no se puede escribir ni editar.", "Line 0 works, but on a real Spectrum it cannot be typed or edited."), DiagnosticSeverity.Warning));

            var tokens = BasicLexer.Lex(text, i, index, diagnostics);
            for (int t = 1; t < tokens.Count; t++)
                if (tokens[t].Kind == BasicTokenKind.RemText && tokens[t - 1].IsKeyword(BasicKeywords.Rem))
                    rems.Add((text.Substring(tokens[t].Start, tokens[t].Length), index, tokens[t].Start));
            var line = new SourceLine
            {
                SourceIndex = index,
                Number = Math.Clamp(number, 0, MaxLineNumber),
                NumberColumn = numberStart,
                NumberLength = numberLength,
                Tokens = tokens,
            };
            lines.Add(line);

            if (tokens.Count == 0)
            {
                diagnostics.Add(new Diagnostic(index, numberStart, numberLength,
                    Loc.T("Línea vacía: en el Spectrum, un número de línea solo no hace nada (borra esa línea).", "Empty line: on the Spectrum, a line number on its own does nothing (it deletes that line)."), DiagnosticSeverity.Warning));
                continue;
            }

            // Only check syntax if the line could be lexed cleanly; lexer errors are already reported.
            int errorsBefore = diagnostics.Count(d => d.Line == index && d.IsError);
            var checker = new SyntaxChecker(tokens, index, text.Length, diagnostics);
            if (errorsBefore == 0) checker.CheckLine();
            line.References.AddRange(checker.References);
            references.AddRange(checker.References.Where(r => !r.IsComputed).Select(r => (index, r)));
        }

        CheckLineNumbers(lines, diagnostics);
        CheckReferences(lines, references, diagnostics);
        var directives = RunDirectives.Read(rems, diagnostics);

        diagnostics.Sort((a, b) => a.Line != b.Line ? a.Line.CompareTo(b.Line) : a.Column.CompareTo(b.Column));
        return new BasicCompilation { Lines = lines, Diagnostics = diagnostics, Directives = directives };
    }

    private static void CheckLineNumbers(List<SourceLine> lines, List<Diagnostic> diagnostics)
    {
        var seen = new Dictionary<int, SourceLine>();
        int previous = 0;
        foreach (var line in lines)
        {
            if (seen.TryGetValue(line.Number, out var earlier))
            {
                diagnostics.Add(new Diagnostic(line.SourceIndex, line.NumberColumn, line.NumberLength,
                    Loc.T($"La línea {line.Number} está repetida (también en la fila {earlier.SourceIndex + 1}); se usará la última.", $"Line {line.Number} is duplicated (also on row {earlier.SourceIndex + 1}); the last one will be used."),
                    DiagnosticSeverity.Warning));
            }
            else if (line.Number < previous)
            {
                diagnostics.Add(new Diagnostic(line.SourceIndex, line.NumberColumn, line.NumberLength,
                    Loc.T($"La línea {line.Number} está después de la {previous}: el Spectrum la ordenará por número.", $"Line {line.Number} comes after line {previous}: the Spectrum will sort it by number."),
                    DiagnosticSeverity.Warning));
            }
            seen[line.Number] = line;
            previous = Math.Max(previous, line.Number);
        }
    }

    private static void CheckReferences(List<SourceLine> lines, List<(int SourceIndex, LineReference Reference)> references,
        List<Diagnostic> diagnostics)
    {
        var numbers = lines.Select(l => l.Number).ToHashSet();
        foreach (var (sourceIndex, reference) in references)
        {
            if (numbers.Contains(reference.TargetLine)) continue;
            if (reference.Command is "LIST" or "LLIST" or "RESTORE" or "RUN" && reference.TargetLine == 0) continue;

            string message = reference.TargetLine > MaxLineNumber
                ? Loc.T($"{reference.Command} {reference.TargetLine}: el número de línea máximo es {MaxLineNumber}.", $"{reference.Command} {reference.TargetLine}: the highest line number is {MaxLineNumber}.")
                : Loc.T($"{reference.Command} {reference.TargetLine}: esa línea no existe (el Spectrum seguirá en la siguiente que exista).", $"{reference.Command} {reference.TargetLine}: that line does not exist (the Spectrum will go on at the next one that exists).");
            diagnostics.Add(new Diagnostic(sourceIndex, reference.Token.Start, reference.Token.Length, message,
                reference.TargetLine > MaxLineNumber ? DiagnosticSeverity.Error : DiagnosticSeverity.Warning));
        }
    }
}

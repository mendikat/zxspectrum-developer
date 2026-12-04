namespace ZxSpectrum.Core.Basic;

public sealed record RenumberResult(string Source, int LineCount, IReadOnlyList<string> Notes);

/// <summary>
/// RENUM: gives the lines new numbers (start, start + step, ...) in program order and updates
/// every literal line number used by GO TO, GO SUB, RUN, RESTORE, LIST, LLIST and SAVE ... LINE.
/// </summary>
public static class BasicRenumberer
{
    public static RenumberResult Renumber(string source, int start = 10, int step = 10)
    {
        if (start is < 1 or > BasicCompiler.MaxLineNumber)
            throw new ArgumentOutOfRangeException(nameof(start), Loc.T($"La primera línea debe estar entre 1 y {BasicCompiler.MaxLineNumber}.", $"The first line must be between 1 and {BasicCompiler.MaxLineNumber}."));
        if (step is < 1 or > 1000)
            throw new ArgumentOutOfRangeException(nameof(step), Loc.T("El incremento debe estar entre 1 y 1000.", "The step must be between 1 and 1000."));

        var compilation = BasicCompiler.Analyze(source);
        if (compilation.HasErrors)
            throw new InvalidOperationException(Loc.T("Corrige primero los errores de sintaxis: sin ellos no se pueden localizar todos los saltos.", "Fix the syntax errors first: until then not every jump can be found."));

        var lines = compilation.Lines;
        var duplicate = lines.GroupBy(l => l.Number).FirstOrDefault(g => g.Count() > 1);
        if (duplicate != null)
            throw new InvalidOperationException(Loc.T($"La línea {duplicate.Key} está repetida: deja solo una antes de renumerar.", $"Line {duplicate.Key} is duplicated: keep only one before renumbering."));

        var ordered = lines.OrderBy(l => l.Number).ToList();
        if (ordered.Count == 0) return new RenumberResult(source, 0, []);
        int lastNew = start + (ordered.Count - 1) * step;
        if (lastNew > BasicCompiler.MaxLineNumber)
            throw new InvalidOperationException(
                Loc.T($"Con {ordered.Count} líneas, empezando en {start} y de {step} en {step}, la última sería la {lastNew} (máximo {BasicCompiler.MaxLineNumber}).", $"With {ordered.Count} lines, starting at {start} in steps of {step}, the last one would be {lastNew} (maximum {BasicCompiler.MaxLineNumber})."));

        var newNumber = new Dictionary<int, int>();
        for (int i = 0; i < ordered.Count; i++) newNumber[ordered[i].Number] = start + i * step;

        var notes = new List<string>();

        // Like the Spectrum, a jump to a missing line continues at the next line that exists.
        int MapTarget(int oldTarget, LineReference reference, int oldLine)
        {
            if (newNumber.TryGetValue(oldTarget, out int exact)) return exact;
            if (oldTarget == 0 && reference.Command is "RUN" or "RESTORE" or "LIST" or "LLIST") return 0;
            var next = ordered.FirstOrDefault(l => l.Number > oldTarget);
            int mapped = next != null ? newNumber[next.Number] : Math.Min(BasicCompiler.MaxLineNumber, lastNew + 1);
            notes.Add(Loc.T($"Línea {oldLine} → {newNumber[oldLine]}: {reference.Command} {oldTarget} no existía; ahora apunta a la {mapped}", $"Line {oldLine} → {newNumber[oldLine]}: {reference.Command} {oldTarget} did not exist; it now points to {mapped}") +
                      (next != null ? Loc.T($" (la antigua {next.Number}).", $" (formerly {next.Number}).") : Loc.T(" (después del final del programa).", " (after the end of the program).")));
            return mapped;
        }

        string newline = source.Contains("\r\n") ? "\r\n" : "\n";
        var textLines = source.Replace("\r\n", "\n").Split('\n');

        foreach (var line in lines)
        {
            var edits = new List<(int Column, int Length, string Text)>
            {
                (line.NumberColumn, line.NumberLength, newNumber[line.Number].ToString()),
            };
            foreach (var reference in line.References)
            {
                if (reference.IsComputed)
                {
                    notes.Add(Loc.T($"Línea {line.Number} → {newNumber[line.Number]}: {reference.Command} usa una expresión ", $"Line {line.Number} → {newNumber[line.Number]}: {reference.Command} uses an expression ") +
                              Loc.T($"(«{textLines[line.SourceIndex][reference.Token.Start..].Trim()}»); revísala a mano.", $"(«{textLines[line.SourceIndex][reference.Token.Start..].Trim()}»); check it by hand."));
                    continue;
                }
                int target = MapTarget(reference.TargetLine, reference, line.Number);
                edits.Add((reference.Token.Start, reference.Token.Length, target.ToString()));
            }

            string text = textLines[line.SourceIndex];
            foreach (var (column, length, replacement) in edits.OrderByDescending(e => e.Column))
                text = text[..column] + replacement + text[(column + length)..];
            textLines[line.SourceIndex] = text;
        }

        string result;
        bool inOrder = lines.Select(l => l.Number).SequenceEqual(ordered.Select(l => l.Number));
        if (inOrder)
        {
            result = string.Join(newline, textLines); // keeps blank lines and layout
        }
        else
        {
            result = string.Join(newline, ordered.Select(l => textLines[l.SourceIndex])) + newline;
            notes.Insert(0, Loc.T("Las líneas no estaban en orden: se han ordenado por número.", "The lines were not in order: they have been sorted by number."));
        }

        return new RenumberResult(result, ordered.Count, notes);
    }
}

using System.Text;

namespace ZxSpectrum.Core.Basic;

public enum UdgCodeStyle
{
    /// <summary>REM + RESTORE/READ/POKE loop ending in RETURN, followed by the DATA lines.</summary>
    Subroutine,

    /// <summary>Only the DATA lines.</summary>
    DataOnly,
}

public sealed record GeneratedLine(int Number, string Text)
{
    public override string ToString() => $"{Number} {Text}";
}

/// <summary>Generates Sinclair BASIC that defines user-defined graphics.</summary>
public static class UdgCode
{
    public static IReadOnlyList<GeneratedLine> Generate(ReadOnlySpan<byte> udgs, int first, int last,
        int startLine, int step, UdgCodeStyle style, bool binary)
    {
        if (first < 0 || last > 20 || first > last) throw new ArgumentOutOfRangeException(nameof(first), Loc.T("Rango de UDG no válido (A-U).", "Invalid UDG range (A-U)."));
        if (step < 1) throw new ArgumentOutOfRangeException(nameof(step));

        var lines = new List<GeneratedLine>();
        int number = startLine;
        char firstLetter = (char)('a' + first);
        char lastLetter = (char)('a' + last);
        int count = last - first + 1;

        if (style == UdgCodeStyle.Subroutine)
        {
            string range = count == 1 ? $"{char.ToUpperInvariant(firstLetter)}" : $"{char.ToUpperInvariant(firstLetter)}-{char.ToUpperInvariant(lastLetter)}";
            int dataStart = startLine + 2 * step;
            lines.Add(new GeneratedLine(number, $"REM Graficos UDG {range}"));
            number += step;
            lines.Add(new GeneratedLine(number,
                $"RESTORE {dataStart}: FOR q=0 TO {count * 8 - 1}: READ w: POKE USR \"{firstLetter}\"+q,w: NEXT q: RETURN"));
            number += step;
        }

        for (int u = first; u <= last; u++)
        {
            var text = new StringBuilder("DATA ");
            for (int row = 0; row < 8; row++)
            {
                if (row > 0) text.Append(',');
                byte b = udgs[u * 8 + row];
                text.Append(binary ? "BIN " + Convert.ToString(b, 2).PadLeft(8, '0') : b.ToString());
            }
            lines.Add(new GeneratedLine(number, text.ToString()));
            number += step;
        }

        if (lines[^1].Number > BasicCompiler.MaxLineNumber)
            throw new ArgumentOutOfRangeException(nameof(startLine), Loc.T($"Las líneas generadas pasarían de {BasicCompiler.MaxLineNumber}.", $"The generated lines would go past {BasicCompiler.MaxLineNumber}."));
        return lines;
    }

    public static string ToText(IEnumerable<GeneratedLine> lines) => string.Join("\n", lines) + "\n";
}

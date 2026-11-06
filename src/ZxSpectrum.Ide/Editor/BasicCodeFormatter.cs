using System.Windows;
using System.Windows.Documents;
using System.Windows.Media;
using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Ide.Editor;

/// <summary>Turns BASIC source into coloured WPF text runs (same colours as the editor).</summary>
public static class BasicCodeFormatter
{
    private static readonly Brush Plain = Frozen(0xD4, 0xD4, 0xD4);

    /// <summary>Coloured runs for a program (with line numbers) or a syntax line (without them).</summary>
    public static IEnumerable<Inline> Format(string code, bool hasLineNumbers)
    {
        string[] lines = code.Replace("\r\n", "\n").Split('\n');
        for (int index = 0; index < lines.Length; index++)
        {
            if (index > 0) yield return new LineBreak();
            foreach (var run in FormatLine(lines[index], hasLineNumbers)) yield return run;
        }
    }

    private static IEnumerable<Inline> FormatLine(string text, bool hasLineNumber)
    {
        int i = 0;
        if (hasLineNumber)
        {
            while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
            if (i > 0) yield return new Run(text[..i]) { Foreground = BasicColorizer.LineNumberBrush, FontWeight = FontWeights.Bold };
        }

        var tokens = BasicLexer.Lex(text, i, 0, []);
        int position = i;
        foreach (var token in tokens)
        {
            if (token.Start > position) yield return new Run(text[position..token.Start]) { Foreground = Plain };
            var (brush, bold, italic) = BasicColorizer.StyleFor(token);

            if (token.Kind == BasicTokenKind.String)
            {
                // Strings with their escape sequences highlighted.
                int p = token.Start;
                foreach (var (start, length) in BasicColorizer.EscapesIn(text, token))
                {
                    if (start > p) yield return new Run(text[p..start]) { Foreground = brush };
                    yield return new Run(text.Substring(start, length)) { Foreground = BasicColorizer.EscapeBrush, FontWeight = FontWeights.Bold };
                    p = start + length;
                }
                if (token.End > p) yield return new Run(text[p..token.End]) { Foreground = brush };
            }
            else
            {
                yield return new Run(text.Substring(token.Start, token.Length))
                {
                    Foreground = brush,
                    FontWeight = bold ? FontWeights.Bold : FontWeights.Normal,
                    FontStyle = italic ? FontStyles.Italic : FontStyles.Normal,
                };
            }
            position = token.End;
        }
        if (position < text.Length) yield return new Run(text[position..]) { Foreground = Plain };
    }

    private static Brush Frozen(byte r, byte g, byte b)
    {
        var brush = new SolidColorBrush(Color.FromRgb(r, g, b));
        brush.Freeze();
        return brush;
    }
}

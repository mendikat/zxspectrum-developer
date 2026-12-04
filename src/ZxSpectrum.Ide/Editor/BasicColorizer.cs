using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Media;
using ICSharpCode.AvalonEdit.Document;
using ICSharpCode.AvalonEdit.Rendering;
using ZxSpectrum.Core.Basic;
using static ZxSpectrum.Core.Basic.BasicKeywords;

namespace ZxSpectrum.Ide.Editor;

/// <summary>
/// Syntax colouring done with the same lexer that tokenizes the program, so every word is
/// coloured exactly as the Spectrum will understand it (keyword, variable, number...).
/// </summary>
public sealed partial class BasicColorizer : DocumentColorizingTransformer
{
    public static readonly (string Name, Brush Brush)[] Legend =
    [
        (Loc.T("Número de línea", "Line number"), LineNumber = Frozen(0x85, 0x85, 0x85)),
        (Loc.T("Orden (PRINT, GO TO...)", "Command (PRINT, GO TO...)"), Command = Frozen(0x56, 0x9C, 0xD6)),
        (Loc.T("Función (SIN, LEN, AND...)", "Function (SIN, LEN, AND...)"), Function = Frozen(0xC5, 0x86, 0xC0)),
        (Loc.T("Variable numérica", "Numeric variable"), NumericVariable = Frozen(0x9C, 0xDC, 0xFE)),
        (Loc.T("Variable de cadena (a$)", "String variable (a$)"), StringVariable = Frozen(0x4E, 0xC9, 0xB0)),
        (Loc.T("Número", "Number"), Number = Frozen(0xB5, 0xCE, 0xA8)),
        (Loc.T("Cadena", "String"), StringBrush = Frozen(0xCE, 0x91, 0x78)),
        (Loc.T("Escape (\\a, \\::...)", "Escape (\\a, \\::...)"), Escape = Frozen(0xD7, 0xBA, 0x7D)),
        (Loc.T("Operador", "Operator"), Operator = Frozen(0xE8, 0xE8, 0xE8)),
        (Loc.T("Comentario REM", "REM comment"), Comment = Frozen(0x6A, 0x99, 0x55)),
    ];

    private static readonly Brush LineNumber, Command, Function, NumericVariable, StringVariable,
        Number, StringBrush, Escape, Operator, Comment;
    private static readonly Brush Punctuation = Frozen(0x8C, 0x8C, 0x96);

    private readonly List<Diagnostic> _ignored = [];

    [GeneratedRegex(@"\\(\{\d+\}|[a-uA-U\\*]|[ '.:]{2})")]
    private static partial Regex EscapePattern();

    protected override void ColorizeLine(DocumentLine line)
    {
        string text = CurrentContext.Document.GetText(line);
        int i = 0;
        while (i < text.Length && text[i] is ' ' or '\t') i++;
        int numberStart = i;
        while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
        if (i == numberStart) return; // no line number: the checker reports it
        Paint(line, numberStart, i - numberStart, LineNumber, bold: true);

        _ignored.Clear();
        foreach (var token in BasicLexer.Lex(text, i, 0, _ignored))
        {
            switch (token.Kind)
            {
                case BasicTokenKind.Keyword:
                    if (token.Code is LessEqual or GreaterEqual or NotEqual)
                        Paint(line, token.Start, token.Length, Operator);
                    else if (IsCommandLike(token.Code))
                        Paint(line, token.Start, token.Length, Command, bold: true);
                    else
                        Paint(line, token.Start, token.Length, Function);
                    break;

                case BasicTokenKind.Number:
                    Paint(line, token.Start, token.Length, Number);
                    break;

                case BasicTokenKind.String:
                    Paint(line, token.Start, token.Length, StringBrush);
                    foreach (Match m in EscapePattern().Matches(text, token.Start))
                    {
                        if (m.Index >= token.End) break;
                        Paint(line, m.Index, Math.Min(m.Length, token.End - m.Index), Escape, bold: true);
                    }
                    break;

                case BasicTokenKind.Identifier:
                    Paint(line, token.Start, token.Length, token.IsStringIdentifier ? StringVariable : NumericVariable);
                    break;

                case BasicTokenKind.Symbol:
                    Paint(line, token.Start, token.Length, "=+-*/^<>".Contains(token.Text[0]) ? Operator : Punctuation);
                    break;

                case BasicTokenKind.RemText:
                    Paint(line, token.Start, token.Length, Comment, italic: true);
                    break;
            }
        }
    }

    /// <summary>Statements plus the words that read like them (THEN, TO, STEP, LINE, AT, TAB).</summary>
    private static bool IsCommandLike(byte code) => code >= Line || code is At or Tab;

    public static Brush LineNumberBrush => LineNumber;
    public static Brush EscapeBrush => Escape;

    /// <summary>Colour and style of a token, shared by the editor and the help pages.</summary>
    public static (Brush Brush, bool Bold, bool Italic) StyleFor(BasicToken token) => token.Kind switch
    {
        BasicTokenKind.Keyword when token.Code is LessEqual or GreaterEqual or NotEqual => (Operator, false, false),
        BasicTokenKind.Keyword when IsCommandLike(token.Code) => (Command, true, false),
        BasicTokenKind.Keyword => (Function, false, false),
        BasicTokenKind.Number => (Number, false, false),
        BasicTokenKind.String => (StringBrush, false, false),
        BasicTokenKind.Identifier => (token.IsStringIdentifier ? StringVariable : NumericVariable, false, false),
        BasicTokenKind.Symbol => ("=+-*/^<>".Contains(token.Text[0]) ? Operator : Punctuation, false, false),
        _ => (Comment, false, true),
    };

    /// <summary>Escape sequences (\a, \::, \{65}...) inside a string, as (start, length) within the text.</summary>
    public static IEnumerable<(int Start, int Length)> EscapesIn(string text, BasicToken stringToken)
    {
        foreach (Match m in EscapePattern().Matches(text, stringToken.Start))
        {
            if (m.Index >= stringToken.End) yield break;
            yield return (m.Index, Math.Min(m.Length, stringToken.End - m.Index));
        }
    }

    private void Paint(DocumentLine line, int column, int length, Brush brush, bool bold = false, bool italic = false)
    {
        int start = line.Offset + column;
        int end = Math.Min(line.EndOffset, start + length);
        if (end <= start) return;
        ChangeLinePart(start, end, element =>
        {
            element.TextRunProperties.SetForegroundBrush(brush);
            if (!bold && !italic) return;
            var face = element.TextRunProperties.Typeface;
            element.TextRunProperties.SetTypeface(new Typeface(face.FontFamily,
                italic ? FontStyles.Italic : face.Style, bold ? FontWeights.Bold : face.Weight, face.Stretch));
        });
    }

    private static Brush Frozen(byte r, byte g, byte b)
    {
        var brush = new SolidColorBrush(Color.FromRgb(r, g, b));
        brush.Freeze();
        return brush;
    }
}

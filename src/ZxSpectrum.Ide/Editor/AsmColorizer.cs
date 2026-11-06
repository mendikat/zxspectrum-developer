using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Media;
using ICSharpCode.AvalonEdit.Document;
using ICSharpCode.AvalonEdit.Rendering;
using ZxSpectrum.Core.Asm;

namespace ZxSpectrum.Ide.Editor;

/// <summary>Syntax colouring for Z80 assembly: labels, mnemonics, directives, registers, numbers, strings, comments.</summary>
public sealed partial class AsmColorizer : DocumentColorizingTransformer
{
    private static readonly Brush Label = Frozen(0xDC, 0xDC, 0xAA);
    private static readonly Brush Mnemonic = Frozen(0x56, 0x9C, 0xD6);
    private static readonly Brush Directive = Frozen(0xC5, 0x86, 0xC0);
    private static readonly Brush Register = Frozen(0x4E, 0xC9, 0xB0);
    private static readonly Brush Number = Frozen(0xB5, 0xCE, 0xA8);
    private static readonly Brush Text = Frozen(0xCE, 0x91, 0x78);
    private static readonly Brush Comment = Frozen(0x6A, 0x99, 0x55);
    private static readonly Brush Symbol = Frozen(0x9C, 0xDC, 0xFE);

    [GeneratedRegex(@"""[^""]*""?|'[^']*'?|;.*$|\$[0-9A-Fa-f]+|#[0-9A-Fa-f]+|%[01]+|0x[0-9A-Fa-f]+|\b[0-9][0-9A-Fa-f]*[hHbB]?\b|\$|[A-Za-z_.@][\w.@]*'?:?")]
    private static partial Regex Tokens();

    protected override void ColorizeLine(DocumentLine line)
    {
        string text = CurrentContext.Document.GetText(line);
        bool seenWord = false;
        foreach (Match m in Tokens().Matches(text))
        {
            string t = m.Value;
            Brush brush;
            bool bold = false, italic = false;
            if (t[0] == ';') { brush = Comment; italic = true; }
            else if (t[0] is '"' or '\'' && !t.Equals("AF'", StringComparison.OrdinalIgnoreCase)) brush = Text;
            else if (t[0] is '$' or '#' or '%' || char.IsAsciiDigit(t[0])) brush = Number;
            else if (t.EndsWith(':') || (m.Index == 0 && !Z80Assembler.IsMnemonic(t) && !Z80Assembler.IsDirective(t)))
            {
                brush = Label;
                bold = true;
            }
            else if (!seenWord && Z80Assembler.IsMnemonic(t)) { brush = Mnemonic; bold = true; seenWord = true; }
            else if (!seenWord && Z80Assembler.IsDirective(t)) { brush = Directive; bold = true; seenWord = true; }
            else if (Z80Assembler.IsRegister(t)) brush = Register;
            else if (Z80Assembler.IsDirective(t)) { brush = Directive; bold = true; } // label EQU value
            else brush = Symbol;

            Paint(line, m.Index, m.Length, brush, bold, italic);
        }
    }

    private void Paint(DocumentLine line, int column, int length, Brush brush, bool bold, bool italic)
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

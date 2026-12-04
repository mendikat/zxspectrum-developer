using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ICSharpCode.AvalonEdit.Rendering;

namespace ZxSpectrum.Ide.Editor;

/// <summary>
/// Shows the escapes \a..\u (UDG) and \:: style block graphics as the actual 8x8 character.
/// The line with the caret keeps the plain text so the escape can be edited.
/// </summary>
public sealed class GraphicCharGenerator(SpectrumGlyphs glyphs) : VisualLineElementGenerator
{
    private const string BlockChars = " '.:";

    public bool Enabled { get; set; } = true;

    /// <summary>1-based document line shown as plain text (the caret line).</summary>
    public int? PlainLine { get; set; }

    public override int GetFirstInterestedOffset(int startOffset)
    {
        if (!Enabled) return -1;
        var document = CurrentContext.Document;
        var line = document.GetLineByOffset(startOffset);
        if (line.LineNumber == PlainLine) return -1;

        string text = document.GetText(line);
        int from = startOffset - line.Offset;
        int end = CurrentContext.VisualLine.LastDocumentLine.EndOffset - line.Offset;
        for (int i = 0; i < Math.Min(text.Length, end); i++)
        {
            if (text[i] != '\\') continue;
            int length = MatchLength(text, i, out _);
            if (length == 0)
            {
                if (i + 1 < text.Length && text[i + 1] == '\\') i++; // "\\" is a backslash, not an escape
                continue;
            }
            if (i >= from) return line.Offset + i;
            i += length - 1;
        }
        return -1;
    }

    public override VisualLineElement? ConstructElement(int offset)
    {
        var document = CurrentContext.Document;
        var line = document.GetLineByOffset(offset);
        string text = document.GetText(line);
        int i = offset - line.Offset;
        int length = MatchLength(text, i, out int code);
        if (length == 0) return null;

        bool isUdg = code >= 0x90;
        var image = new Image
        {
            Source = isUdg ? glyphs.GetUdg(code - 0x90) : SpectrumGlyphs.GetBlock(code),
            Width = 16,
            Height = 16,
            Stretch = Stretch.Fill,
            SnapsToDevicePixels = true,
            Margin = new Thickness(1, 0, 1, 0),
            ToolTip = isUdg
                ? $"UDG {(char)('A' + code - 0x90)}  —  {text.Substring(i, length)}"
                : Loc.T($"Gráfico de bloque {code}  —  {text.Substring(i, length)}", $"Block graphic {code}  —  {text.Substring(i, length)}"),
            Cursor = System.Windows.Input.Cursors.Arrow,
        };
        RenderOptions.SetBitmapScalingMode(image, BitmapScalingMode.NearestNeighbor);
        return new InlineObjectElement(length, image);
    }

    /// <summary>Length of a graphic escape at <paramref name="i"/> (0 if none) and its character code.</summary>
    private static int MatchLength(string text, int i, out int code)
    {
        code = 0;
        if (i + 1 >= text.Length || text[i] != '\\') return 0;
        char n = text[i + 1];
        if (n is >= 'a' and <= 'u' or >= 'A' and <= 'U')
        {
            code = 0x90 + char.ToLowerInvariant(n) - 'a';
            return 2;
        }
        if (i + 2 < text.Length && BlockChars.Contains(n) && BlockChars.Contains(text[i + 2]))
        {
            int left = BlockChars.IndexOf(n), right = BlockChars.IndexOf(text[i + 2]);
            code = 0x80 | ((right & 1) != 0 ? 1 : 0) | ((left & 1) != 0 ? 2 : 0)
                        | ((right & 2) != 0 ? 4 : 0) | ((left & 2) != 0 ? 8 : 0);
            return 3;
        }
        return 0;
    }
}

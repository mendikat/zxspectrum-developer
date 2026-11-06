using System.Windows;
using System.Windows.Media;
using ICSharpCode.AvalonEdit.Document;
using ICSharpCode.AvalonEdit.Rendering;

namespace ZxSpectrum.Ide.Editor;

public readonly record struct Squiggle(int Offset, int Length, bool IsError, string Message);

/// <summary>Draws wavy underlines under errors (red) and warnings (green-yellow).</summary>
public sealed class SquiggleRenderer : IBackgroundRenderer
{
    private static readonly Pen ErrorPen = CreatePen(Color.FromRgb(0xE5, 0x14, 0x00));
    private static readonly Pen WarningPen = CreatePen(Color.FromRgb(0xC8, 0x9B, 0x00));

    public IReadOnlyList<Squiggle> Squiggles { get; set; } = [];

    public KnownLayer Layer => KnownLayer.Selection;

    private static Pen CreatePen(Color color)
    {
        var pen = new Pen(new SolidColorBrush(color), 1.2);
        pen.Freeze();
        return pen;
    }

    public void Draw(TextView textView, DrawingContext drawingContext)
    {
        if (!textView.VisualLinesValid || Squiggles.Count == 0) return;
        var visible = textView.VisualLines;
        int viewStart = visible[0].FirstDocumentLine.Offset;
        int viewEnd = visible[^1].LastDocumentLine.EndOffset;

        foreach (var s in Squiggles)
        {
            if (s.Offset > viewEnd || s.Offset + s.Length < viewStart) continue;
            var segment = new TextSegment { StartOffset = s.Offset, Length = Math.Max(1, s.Length) };
            foreach (var rect in BackgroundGeometryBuilder.GetRectsForSegment(textView, segment))
                DrawWave(drawingContext, rect, s.IsError ? ErrorPen : WarningPen);
        }
    }

    private static void DrawWave(DrawingContext dc, Rect rect, Pen pen)
    {
        const double step = 2.5;
        double y = rect.Bottom - 1;
        var geometry = new StreamGeometry();
        using (var ctx = geometry.Open())
        {
            ctx.BeginFigure(new Point(rect.Left, y), false, false);
            bool up = true;
            for (double x = rect.Left + step; x <= rect.Right + step; x += step)
            {
                ctx.LineTo(new Point(Math.Min(x, rect.Right), up ? y - 2 : y), true, false);
                up = !up;
            }
        }
        geometry.Freeze();
        dc.DrawGeometry(null, pen, geometry);
    }
}

/// <summary>Paints the background of one whole line (running line or runtime error line).</summary>
public sealed class LineHighlightRenderer : IBackgroundRenderer
{
    public int? Line { get; set; } // 1-based document line
    public Brush Brush { get; set; } = Brushes.Transparent;

    public KnownLayer Layer => KnownLayer.Background;

    public void Draw(TextView textView, DrawingContext drawingContext)
    {
        if (Line is not { } line || line < 1 || line > textView.Document.LineCount) return;
        var docLine = textView.Document.GetLineByNumber(line);
        foreach (var rect in BackgroundGeometryBuilder.GetRectsForSegment(textView, docLine, true))
            drawingContext.DrawRectangle(Brush, null, new Rect(0, rect.Top, textView.ActualWidth, rect.Height));
    }
}

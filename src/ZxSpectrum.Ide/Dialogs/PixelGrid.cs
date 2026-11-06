using System.Windows;
using System.Windows.Input;
using System.Windows.Media;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>
/// Editable 8x8 character. Left button draws (or erases if the first cell was already set),
/// right button erases; dragging keeps painting.
/// </summary>
public sealed class PixelGrid : FrameworkElement
{
    private static readonly Brush InkBrush = Frozen(Color.FromRgb(0x00, 0x00, 0x00));
    private static readonly Brush PaperBrush = Frozen(Color.FromRgb(0xD7, 0xD7, 0xD7));
    private static readonly Pen GridPen = FrozenPen(Color.FromRgb(0xA8, 0xA8, 0xB0), 1);
    private static readonly Pen CenterPen = FrozenPen(Color.FromRgb(0x5B, 0x9B, 0xFF), 1.5);
    private static readonly Brush HoverBrush = Frozen(Color.FromArgb(0x60, 0x5B, 0x9B, 0xFF));

    private readonly byte[] _rows = new byte[8];
    private bool? _paintValue;
    private (int X, int Y)? _hover;

    /// <summary>Raised before a stroke changes the pixels (to save an undo step).</summary>
    public event Action? StrokeStarting;

    /// <summary>Raised whenever pixels change.</summary>
    public event Action? PixelsChanged;

    public PixelGrid()
    {
        Cursor = Cursors.Pen;
        Focusable = false;
    }

    public byte[] Rows
    {
        get => (byte[])_rows.Clone();
        set
        {
            value.AsSpan(0, 8).CopyTo(_rows);
            InvalidateVisual();
        }
    }

    private double CellSize => Math.Floor(Math.Min(ActualWidth, ActualHeight) / 8);

    protected override void OnRender(DrawingContext dc)
    {
        double cell = CellSize;
        if (cell <= 0) return;
        double size = cell * 8;
        dc.DrawRectangle(PaperBrush, null, new Rect(0, 0, size, size));
        for (int y = 0; y < 8; y++)
            for (int x = 0; x < 8; x++)
                if ((_rows[y] & (0x80 >> x)) != 0)
                    dc.DrawRectangle(InkBrush, null, new Rect(x * cell, y * cell, cell, cell));

        if (_hover is { } h)
            dc.DrawRectangle(HoverBrush, null, new Rect(h.X * cell, h.Y * cell, cell, cell));

        for (int i = 0; i <= 8; i++)
        {
            var pen = i == 4 ? CenterPen : GridPen;
            dc.DrawLine(pen, new Point(i * cell, 0), new Point(i * cell, size));
            dc.DrawLine(pen, new Point(0, i * cell), new Point(size, i * cell));
        }
    }

    protected override Size MeasureOverride(Size availableSize)
    {
        double side = Math.Min(availableSize.Width, availableSize.Height);
        if (double.IsInfinity(side)) side = 320;
        return new Size(side, side);
    }

    private (int X, int Y)? CellAt(Point p)
    {
        double cell = CellSize;
        int x = (int)(p.X / cell), y = (int)(p.Y / cell);
        return x is >= 0 and < 8 && y is >= 0 and < 8 ? (x, y) : null;
    }

    protected override void OnMouseDown(MouseButtonEventArgs e)
    {
        if (CellAt(e.GetPosition(this)) is not { } c) return;
        StrokeStarting?.Invoke();
        bool isSet = (_rows[c.Y] & (0x80 >> c.X)) != 0;
        _paintValue = e.ChangedButton == MouseButton.Left && !isSet;
        CaptureMouse();
        Paint(c);
        e.Handled = true;
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        var c = CellAt(e.GetPosition(this));
        if (c != _hover)
        {
            _hover = c;
            InvalidateVisual();
        }
        if (_paintValue != null && c is { } cell) Paint(cell);
    }

    protected override void OnMouseUp(MouseButtonEventArgs e)
    {
        _paintValue = null;
        ReleaseMouseCapture();
    }

    protected override void OnMouseLeave(MouseEventArgs e)
    {
        _hover = null;
        InvalidateVisual();
    }

    private void Paint((int X, int Y) c)
    {
        byte mask = (byte)(0x80 >> c.X);
        byte before = _rows[c.Y];
        _rows[c.Y] = _paintValue == true ? (byte)(before | mask) : (byte)(before & ~mask);
        if (_rows[c.Y] == before) return;
        InvalidateVisual();
        PixelsChanged?.Invoke();
    }

    private static Brush Frozen(Color c)
    {
        var b = new SolidColorBrush(c);
        b.Freeze();
        return b;
    }

    private static Pen FrozenPen(Color c, double thickness)
    {
        var p = new Pen(Frozen(c), thickness);
        p.Freeze();
        return p;
    }
}

using System.Windows.Media;
using System.Windows.Media.Imaging;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Ide.Editor;

/// <summary>8x8 images of the Spectrum's block graphics and of the current user-defined graphics.</summary>
public sealed class SpectrumGlyphs
{
    public static readonly Color Ink = Color.FromRgb(0xF0, 0xF0, 0xF0);
    public static readonly Color Paper = Color.FromRgb(0x34, 0x34, 0x3E);

    private readonly byte[] _udgs = new byte[Spectrum48.UdgBytes];
    private readonly BitmapSource?[] _udgCache = new BitmapSource?[Spectrum48.UdgCount];
    private static readonly BitmapSource?[] BlockCache = new BitmapSource?[16];

    /// <summary>Raised when the UDG shapes change.</summary>
    public event Action? Changed;

    public ReadOnlySpan<byte> Udgs => _udgs;

    /// <summary>Updates the UDG shapes; returns false if nothing changed.</summary>
    public bool SetUdgs(ReadOnlySpan<byte> data)
    {
        if (data.Length != _udgs.Length || data.SequenceEqual(_udgs)) return false;
        data.CopyTo(_udgs);
        Array.Clear(_udgCache);
        Changed?.Invoke();
        return true;
    }

    public BitmapSource GetUdg(int index) =>
        _udgCache[index] ??= Render(_udgs.AsSpan(index * 8, 8), Ink, Paper);

    /// <summary>Block graphic 0x80-0x8F: bit 0 top-right, 1 top-left, 2 bottom-right, 3 bottom-left.</summary>
    public static BitmapSource GetBlock(int code)
    {
        int bits = code & 0x0F;
        if (BlockCache[bits] is { } cached) return cached;
        Span<byte> rows = stackalloc byte[8];
        for (int y = 0; y < 8; y++)
        {
            bool top = y < 4;
            bool left = (bits & (top ? 2 : 8)) != 0;
            bool right = (bits & (top ? 1 : 4)) != 0;
            rows[y] = (byte)((left ? 0xF0 : 0) | (right ? 0x0F : 0));
        }
        return BlockCache[bits] = Render(rows, Ink, Paper);
    }

    public static BitmapSource Render(ReadOnlySpan<byte> rows, Color ink, Color paper)
    {
        var pixels = new int[64];
        int inkArgb = ToArgb(ink), paperArgb = ToArgb(paper);
        for (int y = 0; y < 8; y++)
            for (int x = 0; x < 8; x++)
                pixels[y * 8 + x] = (rows[y] & (0x80 >> x)) != 0 ? inkArgb : paperArgb;
        var bitmap = BitmapSource.Create(8, 8, 96, 96, PixelFormats.Bgra32, null, pixels, 8 * 4);
        bitmap.Freeze();
        return bitmap;
    }

    private static int ToArgb(Color c) => c.A << 24 | c.R << 16 | c.G << 8 | c.B;
}

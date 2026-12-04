namespace ZxSpectrum.Core.Machine;

/// <summary>Converts the Spectrum display file (bitmap + attributes) into 32-bit pixels.</summary>
public static class ScreenRenderer
{
    public const int BorderX = 32;
    public const int BorderY = 24;
    public const int Width = 256 + 2 * BorderX;
    public const int Height = 192 + 2 * BorderY;

    /// <summary>ARGB colours: 0-7 normal, 8-15 bright.</summary>
    public static readonly int[] Palette =
    [
        unchecked((int)0xFF000000), unchecked((int)0xFF0000D7), unchecked((int)0xFFD70000), unchecked((int)0xFFD700D7),
        unchecked((int)0xFF00D700), unchecked((int)0xFF00D7D7), unchecked((int)0xFFD7D700), unchecked((int)0xFFD7D7D7),
        unchecked((int)0xFF000000), unchecked((int)0xFF0000FF), unchecked((int)0xFFFF0000), unchecked((int)0xFFFF00FF),
        unchecked((int)0xFF00FF00), unchecked((int)0xFF00FFFF), unchecked((int)0xFFFFFF00), unchecked((int)0xFFFFFFFF),
    ];

    /// <summary>Address of the bitmap byte for pixel row y (0-191) and character column (0-31).</summary>
    public static int PixelAddress(int y, int column) =>
        0x4000 | ((y & 0xC0) << 5) | ((y & 0x07) << 8) | ((y & 0x38) << 2) | column;

    /// <param name="flashInverted">True during the inverted half of the 32-frame FLASH cycle.</param>
    public static void Render(byte[] memory, int borderColor, bool flashInverted, int[] pixels)
    {
        if (pixels.Length < Width * Height) throw new ArgumentException(Loc.T("Buffer demasiado pequeño.", "Buffer too small."), nameof(pixels));

        int border = Palette[borderColor & 7];
        for (int y = 0; y < Height; y++)
        {
            int row = y * Width;
            if (y < BorderY || y >= BorderY + 192)
            {
                Array.Fill(pixels, border, row, Width);
                continue;
            }
            Array.Fill(pixels, border, row, BorderX);
            Array.Fill(pixels, border, row + BorderX + 256, BorderX);

            int sy = y - BorderY;
            int attrRow = 0x5800 + (sy >> 3) * 32;
            int p = row + BorderX;
            for (int col = 0; col < 32; col++)
            {
                byte bits = memory[PixelAddress(sy, col)];
                byte attr = memory[attrRow + col];
                int bright = (attr & 0x40) >> 3;
                int ink = Palette[(attr & 7) | bright];
                int paper = Palette[((attr >> 3) & 7) | bright];
                if ((attr & 0x80) != 0 && flashInverted) (ink, paper) = (paper, ink);

                for (int bit = 7; bit >= 0; bit--)
                    pixels[p++] = (bits & (1 << bit)) != 0 ? ink : paper;
            }
        }
    }
}

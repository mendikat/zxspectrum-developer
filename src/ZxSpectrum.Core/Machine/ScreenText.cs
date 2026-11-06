using System.Text;

namespace ZxSpectrum.Core.Machine;

/// <summary>Reads the text on screen by matching each 8x8 cell against the ROM font (for tests and tools).</summary>
public static class ScreenText
{
    private const int FontAddress = 0x3D00; // characters 32..127

    public static string[] Read(byte[] memory)
    {
        var lines = new string[24];
        var sb = new StringBuilder(32);
        for (int row = 0; row < 24; row++)
        {
            sb.Clear();
            for (int col = 0; col < 32; col++) sb.Append(ReadCell(memory, row, col));
            lines[row] = sb.ToString().TrimEnd();
        }
        return lines;
    }

    private static char ReadCell(byte[] memory, int row, int col)
    {
        Span<byte> cell = stackalloc byte[8];
        for (int i = 0; i < 8; i++) cell[i] = memory[ScreenRenderer.PixelAddress(row * 8 + i, col)];

        for (int pass = 0; pass < 2; pass++) // second pass: inverse video
        {
            for (int ch = 32; ch < 128; ch++)
            {
                bool match = true;
                for (int i = 0; i < 8 && match; i++)
                {
                    byte glyph = memory[FontAddress + (ch - 32) * 8 + i];
                    if (pass == 1) glyph = (byte)~glyph;
                    match = glyph == cell[i];
                }
                if (match) return ch switch { 0x60 => '£', 0x7F => '©', _ => (char)ch };
            }
        }
        return '?';
    }
}

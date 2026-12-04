namespace ZxSpectrum.Core.Basic;

/// <summary>The Spectrum's 5-byte number format (small integer or floating point).</summary>
public static class SpectrumNumber
{
    public const double MaxValue = 1.7014118346e38;

    public static double Decode(ReadOnlySpan<byte> b)
    {
        if (b[0] == 0 && (b[1] == 0x00 || b[1] == 0xFF) && b[4] == 0)
        {
            int n = b[2] | b[3] << 8;
            return b[1] == 0xFF ? n - 65536 : n;
        }
        if (b[0] == 0) return 0;
        uint mantissa = (uint)((b[1] | 0x80) << 24 | b[2] << 16 | b[3] << 8 | b[4]);
        double value = Math.ScaleB(mantissa / 4294967296.0, b[0] - 128);
        return (b[1] & 0x80) != 0 ? -value : value;
    }

    public static byte[] Encode(double value)
    {
        if (double.IsNaN(value) || double.IsInfinity(value) || Math.Abs(value) > MaxValue)
            throw new OverflowException(Loc.T("Número demasiado grande para el Spectrum.", "Number too big for the Spectrum."));

        if (value == Math.Floor(value) && value is >= -65535 and <= 65535)
        {
            int n = (int)value;
            if (n >= 0) return [0x00, 0x00, (byte)n, (byte)(n >> 8), 0x00];
            int twos = n + 65536;
            return [0x00, 0xFF, (byte)twos, (byte)(twos >> 8), 0x00];
        }

        bool negative = value < 0;
        double a = Math.Abs(value);
        int exponent = Math.ILogB(a) + 1;           // a = m * 2^exponent, 0.5 <= m < 1
        double m = Math.ScaleB(a, -exponent);
        ulong mantissa = (ulong)Math.Round(m * 4294967296.0);
        if (mantissa >= 0x1_0000_0000UL)
        {
            mantissa >>= 1;
            exponent++;
        }

        int biased = exponent + 128;
        if (biased <= 0) return [0, 0, 0, 0, 0]; // underflow: the ROM also gives zero
        if (biased > 255) throw new OverflowException(Loc.T("Número demasiado grande para el Spectrum.", "Number too big for the Spectrum."));

        return
        [
            (byte)biased,
            (byte)(((mantissa >> 24) & 0x7F) | (negative ? 0x80UL : 0)),
            (byte)(mantissa >> 16),
            (byte)(mantissa >> 8),
            (byte)mantissa,
        ];
    }
}

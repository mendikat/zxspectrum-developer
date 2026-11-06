namespace ZxSpectrum.Core.Machine;

/// <summary>
/// Keys of the 40-key matrix. Value = row * 8 + bit, where row is the
/// half-row selected by address lines A8..A15 when reading port 0xFE.
/// </summary>
public enum SpectrumKey
{
    CapsShift = 0 * 8 + 0, Z = 0 * 8 + 1, X = 0 * 8 + 2, C = 0 * 8 + 3, V = 0 * 8 + 4,
    A = 1 * 8 + 0, S = 1 * 8 + 1, D = 1 * 8 + 2, F = 1 * 8 + 3, G = 1 * 8 + 4,
    Q = 2 * 8 + 0, W = 2 * 8 + 1, E = 2 * 8 + 2, R = 2 * 8 + 3, T = 2 * 8 + 4,
    D1 = 3 * 8 + 0, D2 = 3 * 8 + 1, D3 = 3 * 8 + 2, D4 = 3 * 8 + 3, D5 = 3 * 8 + 4,
    D0 = 4 * 8 + 0, D9 = 4 * 8 + 1, D8 = 4 * 8 + 2, D7 = 4 * 8 + 3, D6 = 4 * 8 + 4,
    P = 5 * 8 + 0, O = 5 * 8 + 1, I = 5 * 8 + 2, U = 5 * 8 + 3, Y = 5 * 8 + 4,
    Enter = 6 * 8 + 0, L = 6 * 8 + 1, K = 6 * 8 + 2, J = 6 * 8 + 3, H = 6 * 8 + 4,
    Space = 7 * 8 + 0, SymbolShift = 7 * 8 + 1, M = 7 * 8 + 2, N = 7 * 8 + 3, B = 7 * 8 + 4,
}

public static class SpectrumKeyExtensions
{
    public static int Row(this SpectrumKey key) => (int)key >> 3;
    public static int Mask(this SpectrumKey key) => 1 << ((int)key & 7);
}

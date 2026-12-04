using System.Windows.Input;
using ZxSpectrum.Core.Machine;
using K = ZxSpectrum.Core.Machine.SpectrumKey;

namespace ZxSpectrum.Ide.Emulation;

/// <summary>Maps the PC keyboard to the Spectrum's 40-key matrix.</summary>
public static class KeyboardMapper
{
    private static readonly Dictionary<Key, K[]> Keys = new()
    {
        [Key.Enter] = [K.Enter],
        [Key.Space] = [K.Space],
        [Key.LeftShift] = [K.CapsShift],
        [Key.RightShift] = [K.SymbolShift],
        [Key.LeftCtrl] = [K.SymbolShift],
        [Key.RightCtrl] = [K.SymbolShift],
        [Key.Back] = [K.CapsShift, K.D0],   // DELETE
        [Key.Left] = [K.CapsShift, K.D5],
        [Key.Down] = [K.CapsShift, K.D6],
        [Key.Up] = [K.CapsShift, K.D7],
        [Key.Right] = [K.CapsShift, K.D8],
        [Key.Escape] = [K.CapsShift, K.Space], // BREAK
        [Key.Tab] = [K.CapsShift, K.SymbolShift], // extended mode
    };

    /// <summary>Symbols typed on the PC that need SYMBOL SHIFT + a key on the Spectrum.</summary>
    private static readonly Dictionary<char, K> SymbolShiftChars = new()
    {
        ['!'] = K.D1, ['@'] = K.D2, ['#'] = K.D3, ['$'] = K.D4, ['%'] = K.D5, ['&'] = K.D6,
        ['\''] = K.D7, ['('] = K.D8, [')'] = K.D9, ['_'] = K.D0,
        ['<'] = K.R, ['>'] = K.T, [';'] = K.O, ['"'] = K.P,
        ['^'] = K.H, ['-'] = K.J, ['+'] = K.K, ['='] = K.L,
        [':'] = K.Z, ['£'] = K.X, ['?'] = K.C, ['/'] = K.V, ['*'] = K.B, [','] = K.N, ['.'] = K.M,
    };

    static KeyboardMapper()
    {
        for (var k = Key.A; k <= Key.Z; k++)
            Keys[k] = [Enum.Parse<K>(k.ToString())];
        for (int d = 0; d <= 9; d++)
        {
            var spectrumDigit = Enum.Parse<K>("D" + d);
            Keys[Key.D0 + d] = [spectrumDigit];
            Keys[Key.NumPad0 + d] = [spectrumDigit];
        }
    }

    /// <summary>Keys held down directly (letters, digits, ENTER, shifts...).</summary>
    public static K[]? MapKey(Key key, ModifierKeys modifiers)
    {
        if (!Keys.TryGetValue(key, out var mapped)) return null;
        bool isLetterOrDigit = key is >= Key.A and <= Key.Z or >= Key.D0 and <= Key.D9;
        // AltGr combinations and shifted digits are symbols: they arrive through TextInput.
        if (isLetterOrDigit && modifiers.HasFlag(ModifierKeys.Alt)) return null;
        if (key is >= Key.D0 and <= Key.D9 && modifiers.HasFlag(ModifierKeys.Shift)) return null;
        return mapped;
    }

    /// <summary>With a joystick connected: the cursor keys move it and left Ctrl fires.</summary>
    public static JoystickInput JoystickInputFor(Key key) => key switch
    {
        Key.Left => JoystickInput.Left,
        Key.Right => JoystickInput.Right,
        Key.Up => JoystickInput.Up,
        Key.Down => JoystickInput.Down,
        Key.LeftCtrl => JoystickInput.Fire,
        _ => JoystickInput.None,
    };

    /// <summary>Chord to type for a character produced by the PC keyboard, if it is a symbol.</summary>
    public static K[]? MapSymbol(char c) =>
        SymbolShiftChars.TryGetValue(c, out var key) ? [K.SymbolShift, key] : null;

    /// <summary>Names of the PC keys that are not letters or digits, for the keyboard help.</summary>
    private static readonly Dictionary<Key, string> PcKeyNames = new()
    {
        [Key.Enter] = Loc.T("Intro", "Enter"), [Key.Space] = Loc.T("Espacio", "Space"),
        [Key.LeftShift] = Loc.T("Mayús izq.", "Left Shift"), [Key.RightShift] = Loc.T("Mayús dcha.", "Right Shift"),
        [Key.LeftCtrl] = "Ctrl", [Key.RightCtrl] = "Ctrl",
        [Key.Back] = Loc.T("Retroceso", "Backspace"), [Key.Escape] = "Esc",
        [Key.Left] = "←", [Key.Down] = "↓", [Key.Up] = "↑", [Key.Right] = "→",
    };

    /// <summary>
    /// For the keyboard help: the special PC keys (not letters or digits) that press this
    /// Spectrum key, alone or with CAPS SHIFT, like Retroceso = DELETE on the 0 key.
    /// Tab (CAPS SHIFT + SYMBOL SHIFT) is left out: it presses two keys.
    /// </summary>
    public static IReadOnlyList<string> SpecialPcKeysFor(K key)
    {
        var names = new List<string>();
        foreach (var (pcKey, chord) in Keys)
        {
            if (chord[^1] != key || !PcKeyNames.TryGetValue(pcKey, out var name)) continue;
            if (chord.Length > 1 && chord[0] != K.CapsShift) continue;
            if (!names.Contains(name)) names.Add(name);
        }
        return names;
    }
}

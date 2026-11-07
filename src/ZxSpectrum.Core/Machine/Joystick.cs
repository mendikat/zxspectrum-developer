namespace ZxSpectrum.Core.Machine;

public enum JoystickType
{
    /// <summary>No joystick connected.</summary>
    None,

    /// <summary>Kempston interface: read with IN 31 (bits 0-4: right, left, down, up, fire; 1 = pressed).</summary>
    Kempston,

    /// <summary>Sinclair Interface 2, port 1: keys 6 (left), 7 (right), 8 (down), 9 (up), 0 (fire).</summary>
    Sinclair1,

    /// <summary>Sinclair Interface 2, port 2: keys 1 (left), 2 (right), 3 (down), 4 (up), 5 (fire).</summary>
    Sinclair2,

    /// <summary>Cursor joystick (Protek, AGF...): the cursor keys 5 (left), 6 (down), 7 (up), 8 (right) and 0 (fire).</summary>
    Cursor,
}

/// <summary>Joystick directions and fire. Values match the Kempston port bits.</summary>
[Flags]
public enum JoystickInput : byte
{
    None = 0,
    Right = 1,
    Left = 2,
    Down = 4,
    Up = 8,
    Fire = 16,
}

public static class Joysticks
{
    /// <summary>True for the joysticks that press keys of the keyboard instead of having their own port.</summary>
    public static bool PressesKeys(JoystickType type) =>
        type is JoystickType.Sinclair1 or JoystickType.Sinclair2 or JoystickType.Cursor;

    /// <summary>Keys pressed by a Sinclair or Cursor joystick for each input, in the order right, left, down, up, fire.</summary>
    public static IReadOnlyList<(JoystickInput Input, SpectrumKey Key)> SinclairKeys(JoystickType type) => type switch
    {
        JoystickType.Sinclair1 =>
        [
            (JoystickInput.Right, SpectrumKey.D7), (JoystickInput.Left, SpectrumKey.D6),
            (JoystickInput.Down, SpectrumKey.D8), (JoystickInput.Up, SpectrumKey.D9),
            (JoystickInput.Fire, SpectrumKey.D0),
        ],
        JoystickType.Sinclair2 =>
        [
            (JoystickInput.Right, SpectrumKey.D2), (JoystickInput.Left, SpectrumKey.D1),
            (JoystickInput.Down, SpectrumKey.D3), (JoystickInput.Up, SpectrumKey.D4),
            (JoystickInput.Fire, SpectrumKey.D5),
        ],
        JoystickType.Cursor =>
        [
            (JoystickInput.Right, SpectrumKey.D8), (JoystickInput.Left, SpectrumKey.D5),
            (JoystickInput.Down, SpectrumKey.D6), (JoystickInput.Up, SpectrumKey.D7),
            (JoystickInput.Fire, SpectrumKey.D0),
        ],
        _ => [],
    };
}

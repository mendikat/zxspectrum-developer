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
    /// <summary>Keys pressed by a Sinclair joystick for each input, in the order right, left, down, up, fire.</summary>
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
        _ => [],
    };
}

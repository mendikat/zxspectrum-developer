using System.IO;
using System.Text.Json;
using System.Text.Json.Serialization;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Ide.Emulation;

/// <summary>Emulator options of the Settings window (Joystick, Sound and Cassette tabs).</summary>
/// <param name="RealTapeLoading">Load tapes like a real Spectrum (speed, sound and border stripes) instead of instantly.</param>
public sealed record EmulatorOptions(JoystickType Joystick = JoystickType.Cursor, bool Sound = true, bool RealTapeLoading = false);

/// <summary>The emulator options, stored in %AppData%\ZxDeveloper\emulator.json.</summary>
public static class EmulatorSettings
{
    private static readonly string StorePath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ZxDeveloper", "emulator.json");

    private static readonly JsonSerializerOptions Json = new()
    {
        WriteIndented = true,
        Converters = { new JsonStringEnumConverter() },
    };

    public static EmulatorOptions Load()
    {
        try
        {
            if (File.Exists(StorePath))
                return JsonSerializer.Deserialize<EmulatorOptions>(File.ReadAllText(StorePath), Json) ?? new();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            // Unreadable: the defaults.
        }
        return new();
    }

    /// <exception cref="IOException">The options could not be written.</exception>
    public static void Save(EmulatorOptions options)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(StorePath)!);
        File.WriteAllText(StorePath, JsonSerializer.Serialize(options, Json));
    }
}

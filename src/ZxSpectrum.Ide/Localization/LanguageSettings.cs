using System.Globalization;
using System.IO;

namespace ZxSpectrum.Ide.Localization;

/// <summary>
/// The interface language, stored in %AppData%\ZxDeveloper\language.txt ("es" or "en"). The first time,
/// Spanish if Windows is in Spanish and English otherwise. It is applied at start-up, before any window opens.
/// </summary>
public static class LanguageSettings
{
    private static readonly string StorePath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ZxDeveloper", "language.txt");

    public static Language Load()
    {
        try
        {
            if (File.Exists(StorePath) && File.ReadAllText(StorePath).Trim() is { Length: > 0 } code)
                return Loc.FromCode(code);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // Unreadable: use the default below.
        }
        return CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "es" ? Language.Spanish : Language.English;
    }

    /// <exception cref="IOException">The setting could not be written.</exception>
    public static void Save(Language language)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(StorePath)!);
        File.WriteAllText(StorePath, Loc.Code(language));
    }
}

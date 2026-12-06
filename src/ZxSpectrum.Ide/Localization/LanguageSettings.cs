using System.Globalization;
using System.IO;
using Microsoft.Win32;

namespace ZxSpectrum.Ide.Localization;

/// <summary>
/// The interface language, stored in %AppData%\ZxDeveloper\language.txt ("es" or "en"). Until the user chooses one in
/// Settings: the language chosen in the installer (HKLM\SOFTWARE\Mendikat\ZX Developer\Language), else Spanish if
/// Windows is in Spanish and English otherwise. It is applied at start-up, before any window opens.
/// </summary>
public static class LanguageSettings
{
    /// <summary>Where the installer writes the language chosen on its language page.</summary>
    public const string InstalledLanguageKey = @"SOFTWARE\Mendikat\ZX Developer";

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
            // Unreadable: use the defaults below.
        }
        if (InstalledLanguage() is { } installed) return Loc.FromCode(installed);
        return CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "es" ? Language.Spanish : Language.English;
    }

    /// <summary>"es" or "en" as chosen in the installer; null when not installed with it.</summary>
    private static string? InstalledLanguage()
    {
        try
        {
            using var key = Registry.LocalMachine.OpenSubKey(InstalledLanguageKey);
            return key?.GetValue("Language") is string code && code.Trim() is "es" or "en" ? code.Trim() : null;
        }
        catch (Exception ex) when (ex is System.Security.SecurityException or UnauthorizedAccessException or IOException)
        {
            return null;
        }
    }

    /// <exception cref="IOException">The setting could not be written.</exception>
    public static void Save(Language language)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(StorePath)!);
        File.WriteAllText(StorePath, Loc.Code(language));
    }
}

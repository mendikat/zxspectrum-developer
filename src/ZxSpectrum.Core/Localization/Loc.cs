namespace ZxSpectrum.Core.Localization;

/// <summary>Languages the program can be shown in.</summary>
public enum Language
{
    Spanish,
    English,
}

/// <summary>
/// The user interface language. Every text is written in place in both languages:
/// <c>Loc.T("Abrir", "Open")</c>. The language is chosen once at start-up (Settings → General).
/// </summary>
public static class Loc
{
    public static Language Current { get; set; } = Language.Spanish;

    public static bool IsEnglish => Current == Language.English;

    /// <summary>The text in the current language.</summary>
    public static string T(string spanish, string english) => IsEnglish ? english : spanish;

    /// <summary>ISO code of a language ("es", "en").</summary>
    public static string Code(Language language) => language == Language.English ? "en" : "es";

    /// <summary>Language from its ISO code; anything other than "en" is Spanish.</summary>
    public static Language FromCode(string? code) =>
        string.Equals(code, "en", StringComparison.OrdinalIgnoreCase) ? Language.English : Language.Spanish;
}

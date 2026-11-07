using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using ZxSpectrum.Core.Assistant;

namespace ZxSpectrum.Ide.Assistant;

/// <summary>
/// LLM settings, stored in %AppData%\ZxDeveloper\llm.json. The API key is encrypted with Windows DPAPI:
/// only the same Windows user on the same computer can read it, and it never goes into the project folder.
/// </summary>
public static class LlmSettings
{
    public const string NvidiaUrl = "https://integrate.api.nvidia.com/v1/chat/completions";
    public const string NvidiaModel = "mistralai/mistral-large-4-1t-a52b";

    /// <summary>Claude Haiku 5.5: the small, fast and cheap Claude model.</summary>
    public const string ClaudeModel = "claude-haiku-5-5";

    public static readonly LlmConfig Defaults = new("", ClaudeModel, "", LlmProvider.Anthropic);

    private static readonly string StorePath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ZxDeveloper", "llm.json");

    private static readonly byte[] Entropy = "ZxDeveloper.LlmApiKey"u8.ToArray();

    private sealed record Stored(string? Url, string? Model, string? ProtectedKey, LlmProvider Provider = LlmProvider.OpenAiCompatible);

    public static LlmConfig Load()
    {
        try
        {
            if (File.Exists(StorePath) && JsonSerializer.Deserialize<Stored>(File.ReadAllText(StorePath)) is { } s)
                return new LlmConfig(s.Url ?? "", s.Model ?? "", Unprotect(s.ProtectedKey), s.Provider);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or JsonException)
        {
            // Unreadable settings: fall back to the defaults.
        }
        return Defaults;
    }

    /// <exception cref="IOException">The settings could not be written.</exception>
    public static void Save(LlmConfig config)
    {
        var stored = new Stored(config.Url.Trim(), config.Model.Trim(), Protect(config.ApiKey.Trim()), config.Provider);
        Directory.CreateDirectory(Path.GetDirectoryName(StorePath)!);
        File.WriteAllText(StorePath, JsonSerializer.Serialize(stored, new JsonSerializerOptions { WriteIndented = true }));
    }

    private static string? Protect(string key) => key.Length == 0
        ? null
        : Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(key), Entropy, DataProtectionScope.CurrentUser));

    private static string Unprotect(string? stored)
    {
        if (string.IsNullOrEmpty(stored)) return "";
        try
        {
            return Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(stored), Entropy, DataProtectionScope.CurrentUser));
        }
        catch (Exception ex) when (ex is CryptographicException or FormatException)
        {
            return ""; // saved by another Windows user or computer: ask for it again
        }
    }
}

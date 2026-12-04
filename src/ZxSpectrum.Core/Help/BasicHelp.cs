using System.Globalization;
using System.Reflection;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace ZxSpectrum.Core.Help;

public sealed record HelpParameter(string Name, string Text);

public sealed record HelpExample(string Title, string Code, string? Explanation = null);

/// <summary>One page of the BASIC reference: a keyword (or a group of related keywords) or a concept.</summary>
public sealed record HelpEntry
{
    public required string Id { get; init; }
    public required string Title { get; init; }
    public required string Category { get; init; }
    public required string Summary { get; init; }

    /// <summary>Keywords this page explains (empty for concept pages).</summary>
    public IReadOnlyList<string> Names { get; init; } = [];
    public IReadOnlyList<string> Syntax { get; init; } = [];
    public IReadOnlyList<string> Description { get; init; } = [];
    public IReadOnlyList<HelpParameter> Parameters { get; init; } = [];
    public IReadOnlyList<HelpExample> Examples { get; init; } = [];
    public IReadOnlyList<string> Notes { get; init; } = [];
    public IReadOnlyList<string> Related { get; init; } = [];

    /// <summary>Report codes ("5", "B"...) this command can produce.</summary>
    public IReadOnlyList<string> Errors { get; init; } = [];
}

/// <summary>Explanation of a ROM report such as "2 Variable not found".</summary>
public sealed record HelpError
{
    public required string Code { get; init; }
    public required string Message { get; init; }
    public required string Title { get; init; }
    public required string Description { get; init; }
    public IReadOnlyList<string> Causes { get; init; } = [];
    public IReadOnlyList<string> Fixes { get; init; } = [];
    public HelpExample? Example { get; init; }
    public IReadOnlyList<string> Related { get; init; } = [];

    /// <summary>Id used for links and navigation: "error:2".</summary>
    public string Id => "error:" + Code;

    /// <summary>Report number as stored in ERR_NR + 1 (0-9, then A=10 ... R=27).</summary>
    public int Number => Code[0] is >= '0' and <= '9' ? Code[0] - '0' : Code[0] - 'A' + 10;
}

/// <summary>The BASIC reference shipped with the program (Help/*.json in Spanish, Help/en/*.json in English).</summary>
public sealed class BasicHelp
{
    private static readonly Lazy<BasicHelp> Spanish = new(() => Load(Language.Spanish));
    private static readonly Lazy<BasicHelp> English = new(() => Load(Language.English));
    private readonly Dictionary<string, HelpEntry> _byId;
    private readonly Dictionary<string, HelpEntry> _byKeyword;
    private readonly Dictionary<string, HelpError> _errors;

    /// <summary>The reference in the current language (<see cref="Loc.Current"/>).</summary>
    public static BasicHelp Instance => Loc.IsEnglish ? English.Value : Spanish.Value;

    public IReadOnlyList<HelpEntry> Entries { get; }
    public IReadOnlyList<HelpError> Errors { get; }

    private BasicHelp(IReadOnlyList<HelpEntry> entries, IReadOnlyList<HelpError> errors)
    {
        Entries = entries;
        Errors = errors;
        _byId = entries.ToDictionary(e => e.Id, StringComparer.OrdinalIgnoreCase);
        _byKeyword = new Dictionary<string, HelpEntry>(StringComparer.OrdinalIgnoreCase);
        foreach (var entry in entries)
            foreach (var name in entry.Names)
                _byKeyword.TryAdd(name, entry);
        _errors = errors.ToDictionary(e => e.Code, StringComparer.OrdinalIgnoreCase);
    }

    private sealed record HelpFile(IReadOnlyList<HelpEntry>? Entries, IReadOnlyList<HelpError>? Errors);

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true,
        ReadCommentHandling = JsonCommentHandling.Skip,
        AllowTrailingCommas = true,
    };

    /// <summary>Loads and merges every help file of a language embedded in the assembly (one per topic).</summary>
    public static BasicHelp Load(Language language)
    {
        string prefix = $"ZxSpectrum.Core.Help.{Loc.Code(language)}.";
        var assembly = Assembly.GetExecutingAssembly();
        var entries = new List<HelpEntry>();
        var errors = new List<HelpError>();
        foreach (string name in assembly.GetManifestResourceNames()
                     .Where(n => n.StartsWith(prefix, StringComparison.Ordinal) && n.EndsWith(".json", StringComparison.Ordinal))
                     .Order(StringComparer.Ordinal))
        {
            using var stream = assembly.GetManifestResourceStream(name)!;
            try
            {
                var file = JsonSerializer.Deserialize<HelpFile>(stream, JsonOptions);
                if (file?.Entries != null) entries.AddRange(file.Entries);
                if (file?.Errors != null) errors.AddRange(file.Errors);
            }
            catch (JsonException ex)
            {
                throw new InvalidOperationException(Loc.T($"La ayuda {name[prefix.Length..]} no es JSON válido: {ex.Message}", $"The help file {name[prefix.Length..]} is not valid JSON: {ex.Message}"), ex);
            }
        }
        if (entries.Count == 0) throw new InvalidOperationException(Loc.T("No se encuentra la referencia de BASIC embebida.", "The embedded BASIC reference cannot be found."));
        return new BasicHelp(entries, errors);
    }

    public HelpEntry? Find(string id) => _byId.GetValueOrDefault(id);

    /// <summary>Page that explains a keyword ("PRINT", "GO TO", "INKEY$"...).</summary>
    public HelpEntry? ForKeyword(string keyword) => _byKeyword.GetValueOrDefault(keyword.Trim());

    public HelpError? FindError(string code) => _errors.GetValueOrDefault(code);

    public HelpError? FindError(int number) => Errors.FirstOrDefault(e => e.Number == number);

    /// <summary>Entries and errors whose text contains every word of the query (accents and case ignored).</summary>
    public IReadOnlyList<object> Search(string query)
    {
        var words = Normalize(query).Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (words.Length == 0) return [.. Entries, .. Errors];

        var results = new List<(object Item, int Score)>();
        foreach (var entry in Entries)
        {
            string title = Normalize(entry.Title + " " + string.Join(" ", entry.Names));
            string all = title + " " + Normalize(string.Join(" ", entry.Summary, string.Join(" ", entry.Description), entry.Category,
                string.Join(" ", entry.Syntax), string.Join(" ", entry.Notes)));
            if (words.All(all.Contains)) results.Add((entry, words.All(title.Contains) ? 0 : 1));
        }
        foreach (var error in Errors)
        {
            string title = Normalize($"{error.Code} {error.Message} {error.Title}");
            string all = title + " " + Normalize(error.Description + " " + string.Join(" ", error.Causes));
            if (words.All(all.Contains)) results.Add((error, words.All(title.Contains) ? 0 : 2));
        }
        return [.. results.OrderBy(r => r.Score).Select(r => r.Item)];
    }

    public static string Normalize(string text)
    {
        var sb = new StringBuilder(text.Length);
        foreach (char c in text.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)
                sb.Append(char.ToLowerInvariant(c));
        return sb.ToString();
    }
}

using System.Text;
using System.Text.RegularExpressions;

namespace ZxSpectrum.Core.Assistant;

public enum PatchChangeKind { Added, Changed, Deleted }

/// <summary>One BASIC line touched by a patch. OldText/NewText are whole lines including the number.</summary>
public sealed record PatchChange(int Number, PatchChangeKind Kind, string? OldText, string? NewText);

/// <summary>
/// A line of a patch: "N text" adds or replaces line N; "N" alone deletes it (as typing it on a Spectrum).
/// With <paramref name="DeleteTo"/> it deletes every line from Number to DeleteTo.
/// </summary>
public sealed record PatchLine(int Number, string? Text, int? DeleteTo = null);

public sealed record PatchResult(string NewSource, IReadOnlyList<PatchChange> Changes);

/// <summary>
/// Changes to a BASIC program proposed by the assistant: only the new, modified and deleted lines,
/// identified by their line numbers, in a ```zxbasic fenced block of its reply.
/// </summary>
public static partial class BasicPatch
{
    [GeneratedRegex(@"```[ \t]*(?<lang>[A-Za-z0-9_+-]*)[^\n]*\n(?<body>.*?)```", RegexOptions.Singleline)]
    private static partial Regex FenceRegex();

    [GeneratedRegex(@"^\s*(?<n>\d{1,5})(?:\s+(?<text>.*?))?\s*$")]
    private static partial Regex LineRegex();

    [GeneratedRegex(@"^\s*(?:DELETE|BORRAR)\s+(?<a>\d{1,4})\s*-\s*(?<b>\d{1,4})\s*$", RegexOptions.IgnoreCase)]
    private static partial Regex RangeDeleteRegex();

    private static readonly string[] BasicLanguages = ["zxbasic", "basic", "sinclair", "zx", "bas", ""];

    /// <summary>The patch lines in the reply's BASIC code blocks (empty if it proposes no change).</summary>
    public static IReadOnlyList<PatchLine> Extract(string reply)
    {
        var result = new List<PatchLine>();
        foreach (Match fence in FenceRegex().Matches(reply.Replace("\r\n", "\n")))
        {
            string lang = fence.Groups["lang"].Value.ToLowerInvariant();
            if (!BasicLanguages.Contains(lang)) continue;
            var lines = Parse(fence.Groups["body"].Value);
            if (lang == "" && lines.Count == 0) continue;
            result.AddRange(lines);
        }
        return result;
    }

    /// <summary>Parses the body of a code block. Lines that don't start with a number are ignored.</summary>
    public static List<PatchLine> Parse(string block)
    {
        var lines = new List<PatchLine>();
        foreach (var raw in block.Replace("\r\n", "\n").Split('\n'))
        {
            if (RangeDeleteRegex().Match(raw) is { Success: true } range)
            {
                int a = int.Parse(range.Groups["a"].Value), b = int.Parse(range.Groups["b"].Value);
                lines.Add(new PatchLine(Math.Min(a, b), null, Math.Max(a, b)));
                continue;
            }
            var m = LineRegex().Match(raw);
            if (!m.Success) continue;
            int number = int.Parse(m.Groups["n"].Value);
            if (number is < 1 or > 9999) continue;
            string text = m.Groups["text"].Value;
            lines.Add(new PatchLine(number, text.Length == 0 ? null : text));
        }
        return lines;
    }

    /// <summary>
    /// Applies the patch to the source. Untouched lines keep their exact text and position;
    /// new lines go before the first existing line with a higher number.
    /// </summary>
    public static PatchResult Apply(string source, IReadOnlyList<PatchLine> patch)
    {
        var text = source.Replace("\r\n", "\n").Replace('\r', '\n');
        var lines = text.Length == 0 ? new List<string>() : text.Split('\n').ToList();
        bool trailingNewline = lines.Count > 0 && lines[^1].Length == 0;
        if (trailingNewline) lines.RemoveAt(lines.Count - 1);

        var existing = new Dictionary<int, string>();
        foreach (var line in lines)
            if (NumberOf(line) is { } n) existing.TryAdd(n, line);

        // Last instruction for each line wins. Ranges delete every existing line inside them.
        var wanted = new Dictionary<int, string?>();
        foreach (var p in patch)
        {
            if (p.DeleteTo is { } to)
            {
                int from = p.Number;
                foreach (int n in existing.Keys.Where(n => n >= from && n <= to)) wanted[n] = null;
                continue;
            }
            wanted[p.Number] = p.Text is null ? null : $"{p.Number} {p.Text}";
        }

        var changes = new List<PatchChange>();
        var output = new List<string>();
        foreach (var line in lines)
        {
            if (NumberOf(line) is not { } n || !wanted.TryGetValue(n, out var replacement))
            {
                output.Add(line);
                continue;
            }
            wanted.Remove(n);
            if (replacement is null)
            {
                changes.Add(new PatchChange(n, PatchChangeKind.Deleted, line, null));
                continue;
            }
            if (Normalize(replacement) != Normalize(line))
                changes.Add(new PatchChange(n, PatchChangeKind.Changed, line, replacement));
            output.Add(Normalize(replacement) == Normalize(line) ? line : replacement);
        }

        foreach (var (n, newText) in wanted.OrderBy(w => w.Key))
        {
            if (newText is null) continue; // deleting a line that doesn't exist
            int index = output.FindIndex(l => NumberOf(l) is { } m && m > n);
            if (index < 0) output.Add(newText);
            else output.Insert(index, newText);
            changes.Add(new PatchChange(n, PatchChangeKind.Added, null, newText));
        }

        var sb = new StringBuilder(string.Join("\n", output));
        if (trailingNewline || (lines.Count == 0 && output.Count > 0)) sb.Append('\n');
        return new PatchResult(sb.ToString(), changes.OrderBy(c => c.Number).ToList());
    }

    private static int? NumberOf(string line)
    {
        int i = 0;
        while (i < line.Length && line[i] is ' ' or '\t') i++;
        int start = i;
        while (i < line.Length && char.IsAsciiDigit(line[i])) i++;
        if (i == start || i - start > 5) return null;
        return int.Parse(line.AsSpan(start, i - start));
    }

    private static string Normalize(string line) => line.Trim();
}

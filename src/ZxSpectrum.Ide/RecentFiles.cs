using System.IO;

namespace ZxSpectrum.Ide;

/// <summary>Most recently opened or saved files, newest first, kept in %AppData%\ZxDeveloper\recent.txt.</summary>
public sealed class RecentFiles
{
    public const int MaxCount = 10;

    private static readonly string StorePath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "ZxDeveloper", "recent.txt");

    private static readonly string SessionPath = Path.Combine(Path.GetDirectoryName(StorePath)!, "session.txt");

    private readonly List<string> _paths = [];

    /// <summary>The file that was open when the IDE was last closed, if it still exists.</summary>
    public static string? LoadSessionFile()
    {
        try
        {
            if (File.Exists(SessionPath) && File.ReadAllText(SessionPath).Trim() is { Length: > 0 } path && File.Exists(path))
                return path;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // Nothing to reopen.
        }
        return null;
    }

    /// <summary>Remembers the file open at exit (null when it was an unsaved program).</summary>
    public static void SaveSessionFile(string? path)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(SessionPath)!);
            File.WriteAllText(SessionPath, path ?? "");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // Not reopening it next time is not worth bothering the user.
        }
    }

    public IReadOnlyList<string> Paths => _paths;

    public static RecentFiles Load()
    {
        var recent = new RecentFiles();
        try
        {
            if (File.Exists(StorePath))
                foreach (var line in File.ReadAllLines(StorePath))
                    if (line.Trim() is { Length: > 0 } path && recent._paths.Count < MaxCount &&
                        !recent._paths.Contains(path, StringComparer.OrdinalIgnoreCase))
                        recent._paths.Add(path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // No list: start empty.
        }
        return recent;
    }

    public void Add(string path)
    {
        _paths.RemoveAll(p => p.Equals(path, StringComparison.OrdinalIgnoreCase));
        _paths.Insert(0, path);
        if (_paths.Count > MaxCount) _paths.RemoveRange(MaxCount, _paths.Count - MaxCount);
        Save();
    }

    public void Remove(string path)
    {
        if (_paths.RemoveAll(p => p.Equals(path, StringComparison.OrdinalIgnoreCase)) > 0) Save();
    }

    public void Clear()
    {
        _paths.Clear();
        Save();
    }

    private void Save()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(StorePath)!);
            File.WriteAllLines(StorePath, _paths);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            // Not being able to remember the list is not worth bothering the user.
        }
    }
}

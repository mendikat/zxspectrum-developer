using System.IO.Compression;
using System.Text;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Tapes;

namespace ZxSpectrum.Core.Archives;

/// <summary>A snapshot or tape found inside a .zip.</summary>
public sealed record ArchiveProgram(string Path, byte[] Data)
{
    public string FileName => System.IO.Path.GetFileName(Path);

    public string Extension => System.IO.Path.GetExtension(Path).ToLowerInvariant();

    public bool IsTape => TapeFile.IsTapeExtension(Extension);
}

/// <summary>
/// A .zip from a game collection: the snapshots and tapes it holds (.z80, .sna, .szx, .tap, .tzx), plus the
/// screenshot (.scr) and the notes (.txt) that collections usually put beside them.
/// </summary>
public sealed class SpectrumArchive
{
    /// <summary>Bytes of a .scr file: the 6144-byte bitmap followed by the 768 attributes.</summary>
    public const int ScreenSize = 6912;

    // Nothing for the Spectrum comes close: anything bigger is not what we are looking for (or a zip bomb).
    private const long MaxEntrySize = 4 * 1024 * 1024;

    private static readonly string[] ProgramExtensions = [".z80", ".sna", ".szx", ".tap", ".tzx"];

    public required IReadOnlyList<ArchiveProgram> Programs { get; init; }

    /// <summary>The first 6912-byte .scr in the archive, if any.</summary>
    public byte[]? Screenshot { get; init; }

    /// <summary>Text of the first .txt in the archive, if any.</summary>
    public string? Info { get; init; }

    public static bool IsArchiveExtension(string extension) => extension.Equals(".zip", StringComparison.OrdinalIgnoreCase);

    public static SpectrumArchive Load(string path)
    {
        using var stream = File.OpenRead(path);
        return Read(stream);
    }

    public static SpectrumArchive Read(Stream stream)
    {
        ZipArchive zip;
        try
        {
            zip = new ZipArchive(stream, ZipArchiveMode.Read, leaveOpen: true);
        }
        catch (InvalidDataException)
        {
            throw new InvalidDataException(Loc.T("El archivo no es un .zip válido.", "The file is not a valid .zip."));
        }

        using (zip)
        {
            var programs = new List<ArchiveProgram>();
            byte[]? screenshot = null;
            string? info = null;
            foreach (var entry in zip.Entries.OrderBy(e => e.FullName, StringComparer.OrdinalIgnoreCase))
            {
                if (entry.FullName.EndsWith('/') || entry.Length > MaxEntrySize) continue;
                string extension = Path.GetExtension(entry.Name).ToLowerInvariant();
                if (ProgramExtensions.Contains(extension))
                    programs.Add(new ArchiveProgram(entry.FullName, ReadEntry(entry)));
                else if (extension == ".scr" && screenshot == null && entry.Length == ScreenSize)
                    screenshot = ReadEntry(entry);
                else if (extension == ".txt" && info == null)
                    info = Encoding.Latin1.GetString(ReadEntry(entry)).Trim();
            }
            return new SpectrumArchive { Programs = programs, Screenshot = screenshot, Info = info };
        }
    }

    private static byte[] ReadEntry(ZipArchiveEntry entry)
    {
        try
        {
            using var input = entry.Open();
            using var buffer = new MemoryStream((int)entry.Length);
            input.CopyTo(buffer);
            return buffer.ToArray();
        }
        catch (InvalidDataException)
        {
            throw new InvalidDataException(Loc.T($"No se pudo descomprimir {entry.FullName} (¿zip dañado o con un método de compresión no soportado?).", $"Could not decompress {entry.FullName} (damaged zip or unsupported compression method?)."));
        }
    }

    /// <summary>Draws a .scr (without FLASH inversion) into a buffer of <see cref="ScreenRenderer.Width"/> × <see cref="ScreenRenderer.Height"/> pixels.</summary>
    public static void RenderScreen(byte[] screen, int borderColor, int[] pixels)
    {
        var memory = new byte[0x10000];
        Array.Copy(screen, 0, memory, 0x4000, Math.Min(screen.Length, ScreenSize));
        ScreenRenderer.Render(memory, borderColor, false, pixels);
    }
}

using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Snapshots;

/// <summary>A snapshot loaded from disk (.z80, .sna or .szx).</summary>
public sealed class SnapshotFile
{
    /// <summary>64 KB image: 48K ROM + the RAM visible at 0x4000-0xFFFF (for 128K: banks 5, 2 and the paged one).</summary>
    public required byte[] Memory { get; init; }

    public required MachineSnapshot State { get; init; }

    public required string Format { get; init; }

    public required string Hardware { get; init; }

    /// <summary>True if it was saved on a 128K model: BASIC can be extracted but it cannot be resumed here.</summary>
    public bool Is128K { get; init; }

    public static SnapshotFile Load(string path) => Load(File.ReadAllBytes(path), Path.GetExtension(path));

    public static SnapshotFile Load(byte[] data, string extension) => extension.ToLowerInvariant() switch
    {
        ".z80" => Z80Snapshot.Read(data),
        ".sna" => SnaSnapshot.Read(data),
        ".szx" => SzxSnapshot.Read(data),
        _ => throw new InvalidDataException(Loc.T($"Formato de snapshot no soportado: {extension}", $"Unsupported snapshot format: {extension}")),
    };

    internal static byte[] NewImage()
    {
        var memory = new byte[0x10000];
        Array.Copy(Spectrum48.LoadEmbeddedRom(), memory, 0x4000);
        return memory;
    }
}

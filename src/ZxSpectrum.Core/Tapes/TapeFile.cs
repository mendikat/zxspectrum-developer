using System.Text;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tapes;

/// <summary>How the signal level changes when a pulse starts.</summary>
public enum TapeEdge : byte { Toggle, Keep, Low, High, Stop }

/// <summary>A stretch of constant signal level, in T-states. <see cref="Block"/> is the block the tape is at.</summary>
public readonly record struct TapePulse(int Length, TapeEdge Edge, int Block);

public enum TapeBlockKind
{
    /// <summary>Block with the ROM's timings (every .tap block, TZX 0x10).</summary>
    Standard,
    /// <summary>Block with the ROM's structure but its own timings (TZX 0x11).</summary>
    Turbo,
    /// <summary>Any other signal: tones, pulse sequences, raw data, recordings, pauses.</summary>
    Signal,
    /// <summary>The tape stops here until the program asks for it again.</summary>
    Stop,
    LoopStart,
    LoopEnd,
    Jump,
    /// <summary>Texts, groups and other blocks without signal.</summary>
    Info,
}

/// <summary>One block of a tape: pilot tone, sync pulses, extra pulses, data bits, samples and pause (all optional).</summary>
public sealed class TapeBlock
{
    public const int TStatesPerMs = 3500;

    public TapeBlockKind Kind { get; init; } = TapeBlockKind.Signal;
    public string Description { get; init; } = "";

    /// <summary>Text written on the tape image by whoever made it (descriptions, group names).</summary>
    public string? Text { get; init; }

    public int PilotPulse { get; init; }
    public int PilotCount { get; init; }
    public int Sync1 { get; init; }
    public int Sync2 { get; init; }

    /// <summary>Explicit pulses (pulse sequences, generalized data).</summary>
    public (int Length, TapeEdge Edge)[]? Pulses { get; init; }

    /// <summary>Bytes sent as two equal pulses per bit. In ROM blocks: flag + contents + checksum.</summary>
    public byte[]? Data { get; init; }
    public int ZeroPulse { get; init; }
    public int OnePulse { get; init; }
    public int UsedBitsInLastByte { get; init; } = 8;

    /// <summary>Direct recording: one bit per sample, each lasting <see cref="SampleLength"/> T-states.</summary>
    public byte[]? Samples { get; init; }
    public int SampleLength { get; init; }

    public int PauseMs { get; init; }

    /// <summary>Loop count or relative jump.</summary>
    public int Count { get; init; }

    /// <summary>True for blocks the ROM loader can read (and so can be loaded instantly).</summary>
    public bool IsRomBlock => Kind is TapeBlockKind.Standard or TapeBlockKind.Turbo;

    /// <summary>True if the block has no signal other than silence.</summary>
    public bool IsSilent => Kind is TapeBlockKind.Info or TapeBlockKind.Stop ||
        Kind == TapeBlockKind.Signal && PilotCount == 0 && Pulses == null && Data == null && Samples == null;

    internal static TapeBlock Standard(byte[] data, int pauseMs = 1000) => new()
    {
        Kind = TapeBlockKind.Standard,
        Description = DescribeRomBlock(data),
        PilotPulse = 2168,
        PilotCount = data.Length > 0 && data[0] >= 0x80 ? 3223 : 8063,
        Sync1 = 667,
        Sync2 = 735,
        ZeroPulse = 855,
        OnePulse = 1710,
        Data = data,
        PauseMs = pauseMs,
    };

    internal static string DescribeRomBlock(byte[] data)
    {
        if (data.Length == 19 && data[0] == 0x00 && data[1] <= 3)
        {
            string name = TapeFile.HeaderName(data);
            int length = data[12] | data[13] << 8, param1 = data[14] | data[15] << 8;
            return data[1] switch
            {
                0 => $"Program: {name}" + (param1 < 0x8000 ? $" LINE {param1}" : ""),
                1 => $"Number array: {name}",
                2 => $"Character array: {name}",
                _ => $"Bytes: {name} CODE {param1},{length}",
            };
        }
        return data.Length < 2 ? Loc.T("Bloque vacío", "Empty block") : Loc.T($"Datos: {data.Length - 2} bytes", $"Data: {data.Length - 2} bytes");
    }

    /// <summary>The signal of the block. The trailing pause already belongs to the next block.</summary>
    internal IEnumerable<TapePulse> Signal(int index)
    {
        for (int i = 0; i < PilotCount; i++) yield return new TapePulse(PilotPulse, TapeEdge.Toggle, index);
        if (Sync1 > 0) yield return new TapePulse(Sync1, TapeEdge.Toggle, index);
        if (Sync2 > 0) yield return new TapePulse(Sync2, TapeEdge.Toggle, index);

        if (Pulses != null)
            foreach (var (length, edge) in Pulses) yield return new TapePulse(length, edge, index);

        if (Data != null)
        {
            for (int i = 0; i < Data.Length; i++)
            {
                int bits = i == Data.Length - 1 ? UsedBitsInLastByte : 8;
                for (int bit = 0; bit < bits; bit++)
                {
                    int length = (Data[i] & (0x80 >> bit)) != 0 ? OnePulse : ZeroPulse;
                    yield return new TapePulse(length, TapeEdge.Toggle, index);
                    yield return new TapePulse(length, TapeEdge.Toggle, index);
                }
            }
        }

        if (Samples != null)
        {
            int total = (Samples.Length - 1) * 8 + UsedBitsInLastByte, run = 0;
            bool level = false;
            for (int i = 0; i < total; i++)
            {
                bool sample = (Samples[i >> 3] & (0x80 >> (i & 7))) != 0;
                if (run > 0 && sample != level)
                {
                    yield return new TapePulse(run * SampleLength, level ? TapeEdge.High : TapeEdge.Low, index);
                    run = 0;
                }
                level = sample;
                run++;
            }
            if (run > 0) yield return new TapePulse(run * SampleLength, level ? TapeEdge.High : TapeEdge.Low, index);
        }

        if (PauseMs > 0)
        {
            // The last edge is finished with 1 ms of the opposite level; then the signal goes low.
            yield return new TapePulse(TStatesPerMs, TapeEdge.Toggle, index + 1);
            if (PauseMs > 1) yield return new TapePulse((PauseMs - 1) * TStatesPerMs, TapeEdge.Low, index + 1);
        }
    }
}

/// <summary>The first BASIC program of a tape.</summary>
public sealed record TapeProgram(string Name, byte[] Program, int? AutoStartLine, int NextBlock);

public enum TapeEntryType { Program, NumberArray, CharacterArray, Code, Screen, Headerless, Custom }

/// <summary>A line of the tape's catalog. <see cref="Block"/> is where the tape head goes to load it.</summary>
public sealed record TapeEntry(int Block, string Name, int Size, TapeEntryType Type, int? Baud, string Info);

/// <summary>A tape image loaded from disk (.tap or .tzx).</summary>
public sealed class TapeFile
{
    public required IReadOnlyList<TapeBlock> Blocks { get; init; }

    public required string Format { get; init; }

    public static bool IsTapeExtension(string extension) =>
        extension.ToLowerInvariant() is ".tap" or ".tzx";

    public static TapeFile Load(string path) => Load(File.ReadAllBytes(path), Path.GetExtension(path));

    public static TapeFile Load(byte[] data, string extension)
    {
        // Some files have the wrong extension: the TZX signature decides.
        if (TzxReader.HasSignature(data)) return TzxReader.Read(data);
        return extension.ToLowerInvariant() switch
        {
            ".tap" => ReadTap(data),
            ".tzx" => throw new InvalidDataException(Loc.T("El archivo no tiene la firma de un .tzx.", "The file does not have a .tzx signature.")),
            _ => throw new InvalidDataException(Loc.T($"Formato de cinta no soportado: {extension}", $"Unsupported tape format: {extension}")),
        };
    }

    private static TapeFile ReadTap(byte[] data)
    {
        var blocks = new List<TapeBlock>();
        int pos = 0;
        while (pos + 2 <= data.Length)
        {
            int length = data[pos] | data[pos + 1] << 8;
            pos += 2;
            if (pos + length > data.Length) throw new InvalidDataException(Loc.T("El archivo .tap está incompleto.", "The .tap file is incomplete."));
            blocks.Add(TapeBlock.Standard(data.AsSpan(pos, length).ToArray()));
            pos += length;
        }
        if (blocks.Count == 0) throw new InvalidDataException(Loc.T("El archivo .tap no contiene ningún bloque.", "The .tap file does not contain any block."));
        return new TapeFile { Blocks = blocks, Format = ".tap" };
    }

    /// <summary>Number of blocks that carry signal (the ones a person would count on the tape).</summary>
    public int SignalBlockCount => Blocks.Count(b => !b.IsSilent && b.Kind is not (TapeBlockKind.LoopStart or TapeBlockKind.LoopEnd or TapeBlockKind.Jump));

    /// <summary>True if every block with data can be read by the ROM loader (no custom loaders).</summary>
    public bool IsRomOnly => Blocks.All(b => b.IsRomBlock || b.IsSilent);

    /// <summary>
    /// The whole signal from a block onwards, following loops and jumps. A <see cref="TapeEdge.Stop"/>
    /// pulse means the tape stops there.
    /// </summary>
    public IEnumerable<TapePulse> Signal(int start = 0)
    {
        int loopStart = -1, loopCount = 0, idleJumps = 0;
        for (int i = Math.Max(start, 0); i < Blocks.Count; i++)
        {
            var block = Blocks[i];
            switch (block.Kind)
            {
                case TapeBlockKind.LoopStart:
                    loopStart = i;
                    loopCount = block.Count;
                    break;
                case TapeBlockKind.LoopEnd:
                    if (loopStart >= 0 && --loopCount > 0) i = loopStart;
                    else loopStart = -1;
                    break;
                case TapeBlockKind.Jump:
                    int target = i + block.Count;
                    if (block.Count == 0 || target < 0 || target >= Blocks.Count) break;
                    if (++idleJumps > Blocks.Count) yield break; // jumps going round in circles without any signal
                    i = target - 1;
                    break;
                case TapeBlockKind.Stop:
                    yield return new TapePulse(0, TapeEdge.Stop, i + 1);
                    break;
                default:
                    foreach (var pulse in block.Signal(i))
                    {
                        if (pulse.Length > 0) idleJumps = 0;
                        yield return pulse;
                    }
                    break;
            }
        }
    }

    /// <summary>
    /// What a person would see on the tape: each file (header + its data), data without a header
    /// and stretches of signal for custom loaders, with the block where each one starts.
    /// </summary>
    public IReadOnlyList<TapeEntry> Catalog()
    {
        var entries = new List<TapeEntry>();
        var info = new List<string>();
        for (int i = 0; i < Blocks.Count; i++)
        {
            var block = Blocks[i];
            // Texts and group names written before a file describe it ("SIDE A"...).
            if (!string.IsNullOrWhiteSpace(block.Text)) info.Add(block.Text);
            if (block.IsSilent || block.Kind is TapeBlockKind.LoopStart or TapeBlockKind.LoopEnd or TapeBlockKind.Jump) continue;

            string notes = string.Join(" · ", info.Distinct());
            info.Clear();
            int start = i;

            if (!block.IsRomBlock)
            {
                // Tones, pulses and raw data of one custom-loader block: a single entry.
                int size = 0;
                int? speed = null;
                for (; i < Blocks.Count && Blocks[i] is { IsRomBlock: false, Kind: not (TapeBlockKind.Stop or TapeBlockKind.Info) } part; i++)
                {
                    size += part.Data?.Length ?? (part.Samples?.Length ?? 0);
                    if (part.Data != null) speed ??= Baud(part);
                }
                i--;
                entries.Add(new TapeEntry(start, "", size, TapeEntryType.Custom, speed, notes));
                continue;
            }

            var data = block.Data!;
            if (data.Length != 19 || data[0] != 0x00 || data[1] > 3)
            {
                entries.Add(new TapeEntry(start, "", Math.Max(data.Length - 2, 0), TapeEntryType.Headerless, Baud(block), notes));
                continue;
            }

            int length = data[12] | data[13] << 8, param1 = data[14] | data[15] << 8;
            var type = data[1] switch
            {
                0 => TapeEntryType.Program,
                1 => TapeEntryType.NumberArray,
                2 => TapeEntryType.CharacterArray,
                _ => length == 6912 && param1 == 16384 ? TapeEntryType.Screen : TapeEntryType.Code,
            };
            if (type == TapeEntryType.Program && param1 < 0x8000) notes = notes.Length > 0 ? $"{notes} · LINE {param1}" : $"LINE {param1}";
            if (type == TapeEntryType.Code) notes = notes.Length > 0 ? $"{notes} · CODE {param1}" : $"CODE {param1}";

            // The data block of the header belongs to the same entry.
            int next = i + 1;
            while (next < Blocks.Count && Blocks[next].IsSilent) next++;
            if (next < Blocks.Count && Blocks[next] is { IsRomBlock: true, Data: { Length: > 0 } body } && body[0] != 0x00) i = next;
            entries.Add(new TapeEntry(start, HeaderName(data).TrimEnd(), length, type, Baud(block), notes));
        }
        return entries;
    }

    private static int? Baud(TapeBlock block)
    {
        int bit = block.ZeroPulse + block.OnePulse; // average bit: half zeros, half ones
        return bit > 0 ? (int)Math.Round(TapeBlock.TStatesPerMs * 1000.0 / bit / 50) * 50 : null;
    }

    /// <summary>The first BASIC program from a block onwards: a "Program:" header followed by its data block.</summary>
    public TapeProgram? FirstProgram(int from = 0)
    {
        for (int i = Math.Max(from, 0); i < Blocks.Count; i++)
        {
            if (Blocks[i] is not { IsRomBlock: true, Data: { Length: 19 } header } || header[0] != 0x00 || header[1] != 0) continue;
            int next = i + 1;
            while (next < Blocks.Count && Blocks[next].IsSilent) next++;
            if (next >= Blocks.Count || Blocks[next] is not { IsRomBlock: true, Data: { Length: >= 2 } data } || data[0] != 0xFF) continue;

            int total = Math.Min(header[12] | header[13] << 8, data.Length - 2);
            int programLength = Math.Min(header[16] | header[17] << 8, total); // the rest are saved variables
            int line = header[14] | header[15] << 8;
            return new TapeProgram(HeaderName(header).TrimEnd(), data.AsSpan(1, programLength).ToArray(),
                line < 0x8000 ? line : null, next + 1);
        }
        return null;
    }

    /// <summary>Editable text of a tokenized program, as it is saved on tape.</summary>
    public static DetokenizeResult Detokenize(byte[] program)
    {
        const int prog = 0x5CCB;
        var image = new byte[0x10000];
        program.AsSpan(0, Math.Min(program.Length, 0x10000 - prog - 1)).CopyTo(image.AsSpan(prog));
        int vars = Math.Min(prog + program.Length, 0xFFFF);
        image[SystemVariables.Prog] = prog & 0xFF;
        image[SystemVariables.Prog + 1] = prog >> 8;
        image[SystemVariables.Vars] = (byte)vars;
        image[SystemVariables.Vars + 1] = (byte)(vars >> 8);
        return BasicDetokenizer.Detokenize(image);
    }

    internal static string HeaderName(byte[] header)
    {
        var name = new StringBuilder(10);
        for (int i = 2; i < 12; i++) name.Append(header[i] is >= 32 and < 127 ? (char)header[i] : '?');
        return name.ToString();
    }
}

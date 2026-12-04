using System.Globalization;

namespace ZxSpectrum.Core.Cheats;

/// <summary>One POKE of a trainer. <see cref="Value"/> 256 means "ask the player".</summary>
/// <param name="Bank">128K memory page; 8 or more means "no page" (plain 48K address).</param>
public sealed record Poke(int Bank, int Address, int Value, int Original)
{
    public bool AsksValue => Value > 255;

    /// <summary>False when the POKE goes to a 128K page that a 48K Spectrum does not have at that address.</summary>
    public bool Works48K => (Bank & 8) != 0 || Address < 0xC000 || Bank == 0;
}

/// <summary>A named cheat ("vidas infinitas") made of one or more POKEs.</summary>
public sealed record Trainer(string Name, IReadOnlyList<Poke> Pokes)
{
    public bool AsksValue => Pokes.Any(p => p.AsksValue);
    public bool Works48K => Pokes.All(p => p.Works48K);
}

/// <summary>Reads cheats: .pok files and POKEs typed by hand.</summary>
public static class Pokes
{
    /// <summary>
    /// Parses a .pok file: an "N name" line starts each trainer, then "M bank address value original"
    /// lines (more follow) ending with a "Z ..." line; "Y" ends the file.
    /// </summary>
    public static IReadOnlyList<Trainer> ParsePokFile(string text)
    {
        var trainers = new List<Trainer>();
        string? name = null;
        var pokes = new List<Poke>();
        foreach (var raw in text.Split('\n'))
        {
            var line = raw.Trim();
            if (line.Length == 0) continue;
            char kind = char.ToUpperInvariant(line[0]);
            if (kind == 'Y') break;
            if (kind == 'N')
            {
                name = line[1..].Trim();
                pokes.Clear();
                continue;
            }
            if (kind is not ('M' or 'Z') || name is null) continue;

            var fields = line[1..].Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            if (fields.Length < 3) throw new FormatException(Loc.T($"Línea .pok incompleta: «{line}».", $"Incomplete .pok line: «{line}»."));
            int Field(int i) => i < fields.Length && int.TryParse(fields[i], NumberStyles.Integer, CultureInfo.InvariantCulture, out int v)
                ? v
                : throw new FormatException(Loc.T($"Número no válido en la línea .pok «{line}».", $"Invalid number in the .pok line «{line}»."));
            pokes.Add(new Poke(Field(0), Field(1), Field(2), fields.Length > 3 ? Field(3) : 0));

            if (kind == 'Z')
            {
                trainers.Add(new Trainer(name.Length > 0 ? name : Loc.T($"Truco {trainers.Count + 1}", $"Cheat {trainers.Count + 1}"), pokes.ToList()));
                name = null;
                pokes.Clear();
            }
        }
        return trainers;
    }

    /// <summary>
    /// Parses POKEs typed by hand, one or more per line separated by ':' ("POKE 35136,0: POKE 35137,0").
    /// The word POKE is optional, the separator can be a comma or spaces, and numbers can be hex (#8940, $8940, 0x8940).
    /// Lines starting with ';' or REM are comments. Problems go to <paramref name="errors"/>, with their line number.
    /// </summary>
    public static List<(int Address, byte Value)> ParseTyped(string text, out List<string> errors)
    {
        var result = new List<(int, byte)>();
        errors = [];
        var lines = text.Split('\n');
        for (int n = 0; n < lines.Length; n++)
        {
            var line = lines[n].Trim();
            if (line.Length == 0 || line.StartsWith(';') || line.StartsWith("REM", StringComparison.OrdinalIgnoreCase)) continue;
            foreach (var part in line.Split(':'))
            {
                var poke = part.Trim();
                if (poke.Length == 0) continue;
                if (poke.StartsWith("POKE", StringComparison.OrdinalIgnoreCase)) poke = poke[4..];
                var fields = poke.Split([',', ' ', '\t'], StringSplitOptions.RemoveEmptyEntries);
                if (fields.Length != 2 || !TryNumber(fields[0], out int address) || !TryNumber(fields[1], out int value))
                {
                    errors.Add(Loc.T($"Línea {n + 1}: «{part.Trim()}» no es «dirección,valor».", $"Line {n + 1}: «{part.Trim()}» is not «address,value»."));
                    continue;
                }
                if (address is < 16384 or > 65535)
                    errors.Add(Loc.T($"Línea {n + 1}: la dirección {address} no es de RAM (16384-65535).", $"Line {n + 1}: address {address} is not in RAM (16384-65535)."));
                else if (value is < 0 or > 255)
                    errors.Add(Loc.T($"Línea {n + 1}: el valor {value} no cabe en un byte (0-255).", $"Line {n + 1}: the value {value} does not fit in a byte (0-255)."));
                else
                    result.Add((address, (byte)value));
            }
        }
        return result;
    }

    private static bool TryNumber(string s, out int value)
    {
        if (s.StartsWith('#') || s.StartsWith('$'))
            return int.TryParse(s[1..], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out value);
        if (s.StartsWith("0x", StringComparison.OrdinalIgnoreCase))
            return int.TryParse(s[2..], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out value);
        return int.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out value);
    }
}

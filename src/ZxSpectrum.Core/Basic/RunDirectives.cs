using System.Globalization;

namespace ZxSpectrum.Core.Basic;

/// <summary>
/// Settings for ZX Developer written in the program itself, in a REM that a real Spectrum ignores:
/// <c>10 REM @zxdev speed=2.5</c> runs the program with the CPU at x2.5 (integer or decimal, 0.1 to 10).
/// </summary>
public sealed record RunDirectives(double? Speed)
{
    public const string Prefix = "@zxdev";
    public const double MinSpeed = 0.1;
    public const double MaxSpeed = 10;

    public static readonly RunDirectives None = new((double?)null);

    /// <summary>Reads the directives of the REMs of a program; problems are reported as warnings.</summary>
    internal static RunDirectives Read(IEnumerable<(string Text, int Line, int Column)> rems, List<Diagnostic> diagnostics)
    {
        double? speed = null;
        foreach (var (text, line, column) in rems)
        {
            if (!text.StartsWith(Prefix, StringComparison.OrdinalIgnoreCase)) continue;
            int i = Prefix.Length;
            if (i < text.Length && text[i] != ' ') continue; // "@zxdevelop…" is not a directive

            while (i < text.Length)
            {
                while (i < text.Length && text[i] == ' ') i++;
                int start = i;
                while (i < text.Length && text[i] != ' ') i++;
                if (i == start) break;

                string item = text[start..i];
                int col = column + start;
                int equals = item.IndexOf('=');
                string key = equals < 0 ? item : item[..equals];
                string value = equals < 0 ? "" : item[(equals + 1)..];

                if (!key.Equals("speed", StringComparison.OrdinalIgnoreCase))
                {
                    Warn(diagnostics, line, col, item.Length, Loc.T($"Opción de {Prefix} desconocida: '{key}'. La única que hay es speed=n (por ejemplo speed=2.5).", $"Unknown {Prefix} option: '{key}'. The only one is speed=n (for example speed=2.5)."));
                    continue;
                }
                if (!TryParseSpeed(value, out double s))
                {
                    Warn(diagnostics, line, col, item.Length, Loc.T($"{Prefix} speed: '{value}' no es un número; escribe por ejemplo speed=2 o speed=2.5.", $"{Prefix} speed: '{value}' is not a number; write for example speed=2 or speed=2.5."));
                    continue;
                }
                if (s < MinSpeed || s > MaxSpeed)
                {
                    Warn(diagnostics, line, col, item.Length, Loc.T($"{Prefix} speed debe estar entre {MinSpeed.ToString(CultureInfo.InvariantCulture)} y {MaxSpeed}; se ignora.", $"{Prefix} speed must be between {MinSpeed.ToString(CultureInfo.InvariantCulture)} and {MaxSpeed}; it is ignored."));
                    continue;
                }
                if (speed != null)
                {
                    Warn(diagnostics, line, col, item.Length, Loc.T($"La velocidad ya está fijada en otro REM {Prefix}; se usará la primera.", $"The speed is already set in another REM {Prefix}; the first one will be used."));
                    continue;
                }
                speed = s;
            }
        }
        return speed == null ? None : new RunDirectives(speed);
    }

    /// <summary>An integer or a decimal number, with a point or a comma: 3, 2.5, 2,5, .5</summary>
    private static bool TryParseSpeed(string text, out double value)
    {
        value = 0;
        if (text.Length == 0 || text.Any(c => !char.IsAsciiDigit(c) && c is not ('.' or ','))) return false;
        if (text.Count(c => c is '.' or ',') > 1 || !text.Any(char.IsAsciiDigit)) return false;
        return double.TryParse(text.Replace(',', '.'), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out value);
    }

    private static void Warn(List<Diagnostic> diagnostics, int line, int column, int length, string message) =>
        diagnostics.Add(new Diagnostic(line, column, Math.Max(1, length), message, DiagnosticSeverity.Warning));
}

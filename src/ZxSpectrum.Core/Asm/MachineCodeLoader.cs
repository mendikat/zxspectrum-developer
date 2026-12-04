using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Core.Asm;

/// <summary>Generates a BASIC subroutine that POKEs machine code from DATA lines (and optionally runs it).</summary>
public static class MachineCodeLoader
{
    public const string Marker = "Codigo maquina";
    private const int BytesPerData = 16;

    /// <param name="bytes">Code to load at <paramref name="address"/>.</param>
    /// <param name="entry">Address for RANDOMIZE USR when <paramref name="run"/> is true.</param>
    /// <returns>The subroutine lines and the line to put at the start of the program (CLEAR + GO SUB).</returns>
    public static (IReadOnlyList<GeneratedLine> Lines, GeneratedLine GoSub) Generate(
        byte[] bytes, int address, int entry, int startLine, int step, bool run)
    {
        if (bytes.Length == 0) throw new ArgumentException(Loc.T("No hay código que cargar.", "There is no code to load."), nameof(bytes));
        if (step < 1) throw new ArgumentOutOfRangeException(nameof(step));

        var lines = new List<GeneratedLine>();
        int number = startLine;
        int dataStart = startLine + 2 * step;
        lines.Add(new(number, $"REM {Marker}: {bytes.Length} bytes en {address}"));
        number += step;
        string usr = run ? $": RANDOMIZE USR {entry}" : "";
        lines.Add(new(number, $"RESTORE {dataStart}: FOR q=0 TO {bytes.Length - 1}: READ w: POKE {address}+q,w: NEXT q{usr}: RETURN"));
        number += step;

        for (int i = 0; i < bytes.Length; i += BytesPerData)
        {
            var chunk = bytes.Skip(i).Take(BytesPerData);
            lines.Add(new(number, "DATA " + string.Join(",", chunk)));
            number += step;
        }

        if (lines[^1].Number > BasicCompiler.MaxLineNumber)
            throw new ArgumentOutOfRangeException(nameof(startLine),
                Loc.T($"El cargador necesita {lines.Count} líneas y pasaría de la {BasicCompiler.MaxLineNumber}: usa una línea inicial o un paso menor.", $"The loader needs {lines.Count} lines and would go past line {BasicCompiler.MaxLineNumber}: use a lower start line or a smaller step."));

        // Code above the BASIC area must be protected with CLEAR before the program grows into it.
        string clear = address is >= 0x5D00 and < 0xFF58 ? $"CLEAR {address - 1}: " : "";
        return (lines, new GeneratedLine(1, $"{clear}GO SUB {startLine}"));
    }
}

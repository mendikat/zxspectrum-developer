using ZxSpectrum.Core.Localization;

namespace ZxSpectrum.Core.Machine;

/// <summary>ROM report messages ("2 Variable not found") with an explanation in the user's language.</summary>
public static class Reports
{
    private static readonly (string Rom, string Spanish, string English)[] Messages =
    [
        ("OK", "Programa terminado correctamente.", "Program finished successfully."),
        ("NEXT without FOR", "NEXT sin su FOR correspondiente.", "NEXT without its matching FOR."),
        ("Variable not found", "Variable no definida: falta un LET, DIM o INPUT antes de usarla.", "Undefined variable: a LET, DIM or INPUT is missing before using it."),
        ("Subscript wrong", "Índice fuera de rango en una matriz o cadena.", "Index out of range in an array or string."),
        ("Out of memory", "Memoria agotada.", "Out of memory."),
        ("Out of screen", "Fuera de la pantalla (fila o columna no válida).", "Off the screen (invalid row or column)."),
        ("Number too big", "Número demasiado grande (por ejemplo, división entre cero).", "Number too big (for example, division by zero)."),
        ("RETURN without GOSUB", "RETURN sin GO SUB previo.", "RETURN without a previous GO SUB."),
        ("End of file", "Fin de archivo.", "End of file."),
        ("STOP statement", "Programa detenido con STOP.", "Program stopped by STOP."),
        ("Invalid argument", "Argumento no válido para la función.", "Invalid argument for the function."),
        ("Integer out of range", "Número entero fuera de rango.", "Integer out of range."),
        ("Nonsense in BASIC", "Expresión sin sentido (por ejemplo, VAL de un texto no numérico).", "Nonsense expression (for example, VAL of non-numeric text)."),
        ("BREAK - CONT repeats", "Interrumpido con BREAK.", "Interrupted with BREAK."),
        ("Out of DATA", "READ sin más DATA que leer.", "READ with no more DATA to read."),
        ("Invalid file name", "Nombre de archivo no válido.", "Invalid file name."),
        ("No room for line", "No hay memoria para la línea.", "No memory left for the line."),
        ("STOP in INPUT", "STOP introducido en un INPUT.", "STOP typed in an INPUT."),
        ("FOR without NEXT", "FOR sin NEXT.", "FOR without NEXT."),
        ("Invalid I/O device", "Dispositivo de E/S no válido.", "Invalid I/O device."),
        ("Invalid colour", "Color no válido.", "Invalid colour."),
        ("BREAK into program", "Interrumpido con BREAK.", "Interrupted with BREAK."),
        ("RAMTOP no good", "Valor de RAMTOP no válido.", "Invalid RAMTOP value."),
        ("Statement lost", "Sentencia perdida.", "Statement lost."),
        ("Invalid stream", "Canal (stream) no válido.", "Invalid stream."),
        ("FN without DEF", "FN sin su DEF FN.", "FN without its DEF FN."),
        ("Parameter error", "Número o tipo de parámetros incorrecto en FN.", "Wrong number or type of parameters in FN."),
        ("Tape loading error", "Error de carga de cinta.", "Tape loading error."),
    ];

    public static string CodeChar(int code) => code < 10 ? code.ToString() : ((char)('A' + code - 10)).ToString();

    public static string RomMessage(int code) =>
        code >= 0 && code < Messages.Length ? $"{CodeChar(code)} {Messages[code].Rom}" : Loc.T("Informe ", "Report ") + code;

    public static string Explanation(int code) =>
        code >= 0 && code < Messages.Length ? Loc.T(Messages[code].Spanish, Messages[code].English) : "";

    public static bool IsError(int code) => code is not (0 or 9); // OK and STOP are normal endings
}

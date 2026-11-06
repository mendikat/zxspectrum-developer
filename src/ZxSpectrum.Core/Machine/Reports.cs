namespace ZxSpectrum.Core.Machine;

/// <summary>ROM report messages ("2 Variable not found") with a Spanish explanation.</summary>
public static class Reports
{
    private static readonly (string Rom, string Spanish)[] Messages =
    [
        ("OK", "Programa terminado correctamente."),
        ("NEXT without FOR", "NEXT sin su FOR correspondiente."),
        ("Variable not found", "Variable no definida: falta un LET, DIM o INPUT antes de usarla."),
        ("Subscript wrong", "Índice fuera de rango en una matriz o cadena."),
        ("Out of memory", "Memoria agotada."),
        ("Out of screen", "Fuera de la pantalla (fila o columna no válida)."),
        ("Number too big", "Número demasiado grande (por ejemplo, división entre cero)."),
        ("RETURN without GOSUB", "RETURN sin GO SUB previo."),
        ("End of file", "Fin de archivo."),
        ("STOP statement", "Programa detenido con STOP."),
        ("Invalid argument", "Argumento no válido para la función."),
        ("Integer out of range", "Número entero fuera de rango."),
        ("Nonsense in BASIC", "Expresión sin sentido (por ejemplo, VAL de un texto no numérico)."),
        ("BREAK - CONT repeats", "Interrumpido con BREAK."),
        ("Out of DATA", "READ sin más DATA que leer."),
        ("Invalid file name", "Nombre de archivo no válido."),
        ("No room for line", "No hay memoria para la línea."),
        ("STOP in INPUT", "STOP introducido en un INPUT."),
        ("FOR without NEXT", "FOR sin NEXT."),
        ("Invalid I/O device", "Dispositivo de E/S no válido."),
        ("Invalid colour", "Color no válido."),
        ("BREAK into program", "Interrumpido con BREAK."),
        ("RAMTOP no good", "Valor de RAMTOP no válido."),
        ("Statement lost", "Sentencia perdida."),
        ("Invalid stream", "Canal (stream) no válido."),
        ("FN without DEF", "FN sin su DEF FN."),
        ("Parameter error", "Número o tipo de parámetros incorrecto en FN."),
        ("Tape loading error", "Error de carga de cinta."),
    ];

    public static string CodeChar(int code) => code < 10 ? code.ToString() : ((char)('A' + code - 10)).ToString();

    public static string RomMessage(int code) =>
        code >= 0 && code < Messages.Length ? $"{CodeChar(code)} {Messages[code].Rom}" : $"Informe {code}";

    public static string Explanation(int code) =>
        code >= 0 && code < Messages.Length ? Messages[code].Spanish : "";

    public static bool IsError(int code) => code is not (0 or 9); // OK and STOP are normal endings
}

namespace ZxSpectrum.Core.Basic;

/// <summary>Sinclair BASIC (48K) keyword tokens 0xA5..0xFF.</summary>
public static class BasicKeywords
{
    public const byte FirstToken = 0xA5;

    // Order matters: index + 0xA5 = token code.
    private static readonly string[] Names =
    [
        "RND", "INKEY$", "PI", "FN", "POINT", "SCREEN$", "ATTR", "AT", "TAB", "VAL$",
        "CODE", "VAL", "LEN", "SIN", "COS", "TAN", "ASN", "ACS", "ATN", "LN",
        "EXP", "INT", "SQR", "SGN", "ABS", "PEEK", "IN", "USR", "STR$", "CHR$",
        "NOT", "BIN", "OR", "AND", "<=", ">=", "<>", "LINE", "THEN", "TO",
        "STEP", "DEF FN", "CAT", "FORMAT", "MOVE", "ERASE", "OPEN #", "CLOSE #", "MERGE", "VERIFY",
        "BEEP", "CIRCLE", "INK", "PAPER", "FLASH", "BRIGHT", "INVERSE", "OVER", "OUT", "LPRINT",
        "LLIST", "STOP", "READ", "DATA", "RESTORE", "NEW", "BORDER", "CONTINUE", "DIM", "REM",
        "FOR", "GO TO", "GO SUB", "INPUT", "LOAD", "LIST", "LET", "PAUSE", "NEXT", "POKE",
        "PRINT", "PLOT", "RUN", "SAVE", "RANDOMIZE", "IF", "CLS", "DRAW", "CLEAR", "RETURN",
        "COPY",
    ];

    // Token codes used by the parser.
    public const byte Rnd = 0xA5, Inkey = 0xA6, Pi = 0xA7, Fn = 0xA8, Point = 0xA9, Screen = 0xAA,
        Attr = 0xAB, At = 0xAC, Tab = 0xAD, ValStr = 0xAE, Code = 0xAF, Val = 0xB0, Len = 0xB1,
        Sin = 0xB2, Cos = 0xB3, Tan = 0xB4, Asn = 0xB5, Acs = 0xB6, Atn = 0xB7, Ln = 0xB8, Exp = 0xB9,
        Int = 0xBA, Sqr = 0xBB, Sgn = 0xBC, Abs = 0xBD, Peek = 0xBE, In = 0xBF, Usr = 0xC0,
        Str = 0xC1, Chr = 0xC2, Not = 0xC3, Bin = 0xC4, Or = 0xC5, And = 0xC6,
        LessEqual = 0xC7, GreaterEqual = 0xC8, NotEqual = 0xC9,
        Line = 0xCA, Then = 0xCB, To = 0xCC, Step = 0xCD, DefFn = 0xCE,
        Cat = 0xCF, Format = 0xD0, Move = 0xD1, Erase = 0xD2, Open = 0xD3, Close = 0xD4,
        Merge = 0xD5, Verify = 0xD6, Beep = 0xD7, Circle = 0xD8, Ink = 0xD9, Paper = 0xDA,
        Flash = 0xDB, Bright = 0xDC, Inverse = 0xDD, Over = 0xDE, Out = 0xDF, LPrint = 0xE0,
        LList = 0xE1, Stop = 0xE2, Read = 0xE3, Data = 0xE4, Restore = 0xE5, New = 0xE6,
        Border = 0xE7, Continue = 0xE8, Dim = 0xE9, Rem = 0xEA, For = 0xEB, GoTo = 0xEC,
        GoSub = 0xED, Input = 0xEE, Load = 0xEF, List = 0xF0, Let = 0xF1, Pause = 0xF2,
        Next = 0xF3, Poke = 0xF4, Print = 0xF5, Plot = 0xF6, Run = 0xF7, Save = 0xF8,
        Randomize = 0xF9, If = 0xFA, Cls = 0xFB, Draw = 0xFC, Clear = 0xFD, Return = 0xFE, Copy = 0xFF;

    /// <summary>Alphabetic keywords, longest first, for greedy matching.</summary>
    internal static readonly (string Name, byte Code)[] MatchOrder = Names
        .Select((name, i) => (name, code: (byte)(FirstToken + i)))
        .Where(k => char.IsLetter(k.name[0]))
        .OrderByDescending(k => k.name.Replace(" ", "").Length)
        .ToArray();

    public static IReadOnlyList<string> All => Names;

    public static string NameOf(byte code) =>
        code >= FirstToken ? Names[code - FirstToken] : throw new ArgumentOutOfRangeException(nameof(code));

    public static bool IsColourItem(byte code) => code is >= Ink and <= Over;
}

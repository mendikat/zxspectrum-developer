using System.Globalization;

namespace ZxSpectrum.Core.Basic;

/// <summary>
/// Splits the text of a BASIC line (after its line number) into tokens.
/// Keywords are recognised case-insensitively, "GOTO"/"GO TO" style spacing is flexible,
/// and spaces outside strings and REM are not significant.
/// </summary>
/// <remarks>
/// Escapes inside strings and REM (zmakebas style):
/// \a..\u UDG characters, \\ backslash, \* copyright, \{n} any code 0-255,
/// and block graphics with two characters from " '.:" (left and right half), e.g. \:' or \..
/// </remarks>
public static class BasicLexer
{
    private const string Symbols = "=+-*/^(),;:'#<>";
    private const string BlockChars = " '.:";

    public static List<BasicToken> Lex(string text, int start, int line, List<Diagnostic> diagnostics)
    {
        var tokens = new List<BasicToken>();
        int i = start;
        while (i < text.Length)
        {
            char c = text[i];
            if (c is ' ' or '\t') { i++; continue; }

            if (c == '"')
            {
                i = LexString(text, i, line, tokens, diagnostics);
                continue;
            }

            if (char.IsAsciiDigit(c) || (c == '.' && i + 1 < text.Length && char.IsAsciiDigit(text[i + 1])))
            {
                i = LexNumber(text, i, line, tokens, diagnostics);
                continue;
            }

            if (char.IsAsciiLetter(c))
            {
                if (TryMatchKeyword(text, i, out byte code, out int end))
                {
                    tokens.Add(new BasicToken { Kind = BasicTokenKind.Keyword, Start = i, Length = end - i, Code = code });
                    i = end;
                    if (code == BasicKeywords.Rem)
                    {
                        LexRem(text, i, line, tokens, diagnostics);
                        return tokens;
                    }
                    if (code == BasicKeywords.Bin) i = LexBinary(text, i, line, tokens, diagnostics);
                    continue;
                }

                int j = i + 1;
                while (j < text.Length && char.IsAsciiLetterOrDigit(text[j])) j++;
                if (j < text.Length && text[j] == '$') j++;
                tokens.Add(new BasicToken { Kind = BasicTokenKind.Identifier, Start = i, Length = j - i, Text = text[i..j] });
                i = j;
                continue;
            }

            if (c is '<' or '>' && i + 1 < text.Length)
            {
                byte? op = (c, text[i + 1]) switch
                {
                    ('<', '=') => BasicKeywords.LessEqual,
                    ('>', '=') => BasicKeywords.GreaterEqual,
                    ('<', '>') => BasicKeywords.NotEqual,
                    _ => null,
                };
                if (op is { } opCode)
                {
                    tokens.Add(new BasicToken { Kind = BasicTokenKind.Keyword, Start = i, Length = 2, Code = opCode });
                    i += 2;
                    continue;
                }
            }

            if (Symbols.Contains(c))
            {
                tokens.Add(new BasicToken { Kind = BasicTokenKind.Symbol, Start = i, Length = 1, Text = c.ToString() });
                i++;
                continue;
            }

            diagnostics.Add(new Diagnostic(line, i, 1, Loc.T($"Carácter no válido '{c}' fuera de una cadena.", $"Invalid character '{c}' outside a string."), DiagnosticSeverity.Error));
            i++;
        }
        return tokens;
    }

    private static bool TryMatchKeyword(string text, int start, out byte code, out int end)
    {
        foreach (var (name, kwCode) in BasicKeywords.MatchOrder)
        {
            int j = start;
            bool ok = true;
            foreach (char k in name)
            {
                if (k == ' ')
                {
                    while (j < text.Length && text[j] == ' ') j++;
                    continue;
                }
                if (j >= text.Length || char.ToUpperInvariant(text[j]) != k) { ok = false; break; }
                j++;
            }
            if (!ok) continue;

            // A keyword ending in a letter must not run into a longer name ("total" is not TO + tal).
            if (char.IsAsciiLetter(name[^1]) && j < text.Length && (char.IsAsciiLetterOrDigit(text[j]) || text[j] == '$'))
                continue;

            code = kwCode;
            end = j;
            return true;
        }
        code = 0;
        end = start;
        return false;
    }

    private static int LexString(string text, int start, int line, List<BasicToken> tokens, List<Diagnostic> diagnostics)
    {
        var bytes = new List<byte>();
        int i = start + 1;
        bool closed = false;
        while (i < text.Length)
        {
            char c = text[i];
            if (c == '"')
            {
                if (i + 1 < text.Length && text[i + 1] == '"')
                {
                    bytes.Add((byte)'"');
                    i += 2;
                    continue;
                }
                i++;
                closed = true;
                break;
            }
            i = ReadChar(text, i, line, bytes, diagnostics);
        }

        if (!closed)
            diagnostics.Add(new Diagnostic(line, start, text.Length - start, Loc.T("Cadena sin cerrar: falta la comilla final (\").", "Unterminated string: the closing quote (\") is missing."), DiagnosticSeverity.Error));

        tokens.Add(new BasicToken { Kind = BasicTokenKind.String, Start = start, Length = i - start, Bytes = [.. bytes] });
        return i;
    }

    private static void LexRem(string text, int start, int line, List<BasicToken> tokens, List<Diagnostic> diagnostics)
    {
        int i = start;
        if (i < text.Length && text[i] == ' ') i++; // LIST prints a space after REM itself
        var bytes = new List<byte>();
        int contentStart = i;
        while (i < text.Length) i = ReadChar(text, i, line, bytes, diagnostics);
        tokens.Add(new BasicToken { Kind = BasicTokenKind.RemText, Start = contentStart, Length = text.Length - contentStart, Bytes = [.. bytes] });
    }

    private static int LexNumber(string text, int start, int line, List<BasicToken> tokens, List<Diagnostic> diagnostics)
    {
        int i = start;
        while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
        if (i < text.Length && text[i] == '.')
        {
            i++;
            while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
        }
        if (i < text.Length && text[i] is 'e' or 'E')
        {
            int j = i + 1;
            if (j < text.Length && text[j] is '+' or '-') j++;
            if (j < text.Length && char.IsAsciiDigit(text[j]))
            {
                while (j < text.Length && char.IsAsciiDigit(text[j])) j++;
                i = j;
            }
        }

        string literal = text[start..i];
        double value = double.Parse(literal, NumberStyles.Float, CultureInfo.InvariantCulture);
        if (value > SpectrumNumber.MaxValue)
        {
            diagnostics.Add(new Diagnostic(line, start, i - start, Loc.T("Número demasiado grande (error 6 Number too big).", "Number too big (error 6 Number too big)."), DiagnosticSeverity.Error));
            value = 0;
        }
        tokens.Add(new BasicToken { Kind = BasicTokenKind.Number, Start = start, Length = i - start, Text = literal, Value = value });
        return i;
    }

    private static int LexBinary(string text, int start, int line, List<BasicToken> tokens, List<Diagnostic> diagnostics)
    {
        int i = start;
        while (i < text.Length && text[i] == ' ') i++;
        int digitsStart = i;
        while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
        string digits = text[digitsStart..i];

        double value = 0;
        foreach (char d in digits)
        {
            if (d is not ('0' or '1'))
            {
                diagnostics.Add(new Diagnostic(line, digitsStart, digits.Length, Loc.T("BIN solo admite los dígitos 0 y 1.", "BIN only accepts the digits 0 and 1."), DiagnosticSeverity.Error));
                value = 0;
                break;
            }
            value = value * 2 + (d - '0');
        }
        if (value > 65535)
            diagnostics.Add(new Diagnostic(line, digitsStart, digits.Length, Loc.T("Número BIN demasiado grande (máximo 16 bits).", "BIN number too big (16 bits at most)."), DiagnosticSeverity.Error));

        tokens.Add(new BasicToken { Kind = BasicTokenKind.Number, Start = digitsStart, Length = digits.Length, Text = digits, Value = value });
        return i;
    }

    /// <summary>Reads one source character (or escape sequence) as a Spectrum character code.</summary>
    private static int ReadChar(string text, int i, int line, List<byte> bytes, List<Diagnostic> diagnostics)
    {
        char c = text[i];
        if (c != '\\')
        {
            byte? b = c switch
            {
                '£' => 0x60,
                '©' => 0x7F,
                '\t' => (byte)' ',
                >= ' ' and <= '~' => (byte)c,
                _ => null,
            };
            if (b is { } code) bytes.Add(code);
            else diagnostics.Add(new Diagnostic(line, i, 1, Loc.T($"El carácter '{c}' no existe en el Spectrum.", $"The character '{c}' does not exist on the Spectrum."), DiagnosticSeverity.Error));
            return i + 1;
        }

        if (i + 1 >= text.Length)
        {
            diagnostics.Add(new Diagnostic(line, i, 1, Loc.T("Secuencia de escape incompleta.", "Incomplete escape sequence."), DiagnosticSeverity.Error));
            return i + 1;
        }

        char n = text[i + 1];
        if (n == '\\') { bytes.Add((byte)'\\'); return i + 2; }
        if (n == '*') { bytes.Add(0x7F); return i + 2; }
        if (n is >= 'a' and <= 'u') { bytes.Add((byte)(0x90 + (n - 'a'))); return i + 2; }
        if (n is >= 'A' and <= 'U') { bytes.Add((byte)(0x90 + (n - 'A'))); return i + 2; }

        if (n == '{')
        {
            int close = text.IndexOf('}', i + 2);
            if (close > 0 && int.TryParse(text.AsSpan(i + 2, close - i - 2), out int value) && value is >= 0 and <= 255)
            {
                bytes.Add((byte)value);
                return close + 1;
            }
            diagnostics.Add(new Diagnostic(line, i, Math.Max(2, (close > 0 ? close + 1 : text.Length) - i),
                Loc.T("Escape \\{n} no válido: n debe ser un número entre 0 y 255.", "Invalid \\{n} escape: n must be a number between 0 and 255."), DiagnosticSeverity.Error));
            return close > 0 ? close + 1 : text.Length;
        }

        if (i + 2 < text.Length && BlockChars.Contains(n) && BlockChars.Contains(text[i + 2]))
        {
            int left = BlockChars.IndexOf(n), right = BlockChars.IndexOf(text[i + 2]);
            // index: 0 = empty, 1 = top, 2 = bottom, 3 = both
            int code = 0x80
                | ((right & 1) != 0 ? 1 : 0) | ((left & 1) != 0 ? 2 : 0)
                | ((right & 2) != 0 ? 4 : 0) | ((left & 2) != 0 ? 8 : 0);
            bytes.Add((byte)code);
            return i + 3;
        }

        diagnostics.Add(new Diagnostic(line, i, 2, Loc.T($"Secuencia de escape '\\{n}' no válida.", $"Invalid escape sequence '\\{n}'."), DiagnosticSeverity.Error));
        return i + 2;
    }
}

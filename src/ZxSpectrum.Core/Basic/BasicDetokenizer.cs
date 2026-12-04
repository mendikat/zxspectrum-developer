using System.Globalization;
using System.Text;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Basic;

public sealed record DetokenizeResult(string Source, int LineCount, IReadOnlyList<string> Notes);

/// <summary>
/// Turns the BASIC program stored in memory (PROG..VARS) back into editable text.
/// Text that the lexer reads back produces the same bytes, except for the cases listed in the notes.
/// </summary>
public static class BasicDetokenizer
{
    private const string BlockChars = " '.:";

    public static DetokenizeResult Detokenize(byte[] memory)
    {
        var notes = new List<string>();
        int prog = Word(memory, SystemVariables.Prog);
        int vars = Word(memory, SystemVariables.Vars);

        if (prog < 0x5C00 || vars < prog || vars > 0xFFFF)
        {
            notes.Add(Loc.T("Las variables del sistema PROG/VARS no son válidas: el snapshot no parece contener un programa BASIC.", "The PROG/VARS system variables are not valid: the snapshot does not seem to contain a BASIC program."));
            return new DetokenizeResult("", 0, notes);
        }

        var source = new StringBuilder();
        int lines = 0;
        int pos = prog;
        while (pos + 4 <= vars)
        {
            int number = memory[pos] << 8 | memory[pos + 1];
            if (number >= 0x4000) break; // the ROM treats this as the end of the program
            int length = memory[pos + 2] | memory[pos + 3] << 8;
            int bodyStart = pos + 4;
            int bodyEnd = bodyStart + length;
            if (bodyEnd > vars)
            {
                notes.Add(Loc.T($"La línea {number} está cortada (su longitud sale del área del programa).", $"Line {number} is truncated (its length goes past the program area)."));
                bodyEnd = vars;
            }
            if (number > BasicCompiler.MaxLineNumber)
                notes.Add(Loc.T($"La línea {number} supera 9999 (truco de protección); habrá que renumerarla.", $"Line {number} is above 9999 (a protection trick); it will have to be renumbered."));
            if (number == 0)
                notes.Add(Loc.T("Hay una línea 0 (truco habitual para que no se pueda editar en el Spectrum).", "There is a line 0 (a common trick so it cannot be edited on the Spectrum)."));

            source.Append(number).Append(' ');
            source.Append(new LineWriter(memory, number, notes).Write(bodyStart, bodyEnd));
            source.Append('\n');
            lines++;
            pos = bodyEnd;
        }

        if (lines == 0) notes.Add(Loc.T("El snapshot no contiene ningún programa BASIC.", "The snapshot does not contain any BASIC program."));
        return new DetokenizeResult(source.ToString(), lines, notes.Distinct().ToList());
    }

    private static int Word(byte[] memory, int address) => memory[address] | memory[address + 1] << 8;

    private sealed class LineWriter(byte[] memory, int lineNumber, List<string> notes)
    {
        private readonly StringBuilder _sb = new();
        private int _numberStart = -1;
        private bool _afterBin;
        private bool _pendingSpace;
        private bool _pendingSpaceBeforeParen;

        public string Write(int start, int end)
        {
            bool inString = false;
            bool inRem = false;
            int i = start;
            while (i < end)
            {
                byte b = memory[i];
                if (b == 0x0D) break;

                if (inRem)
                {
                    AppendCharacter(b);
                    i++;
                    continue;
                }

                if (inString)
                {
                    if (b == '"') inString = false;
                    AppendCharacter(b);
                    i++;
                    continue;
                }

                switch (b)
                {
                    case (byte)'"':
                        Append('"');
                        inString = true;
                        i++;
                        break;

                    case 0x0E: // hidden 5-byte number
                        if (i + 6 > end) { i = end; break; }
                        CheckHiddenNumber(memory.AsSpan(i + 1, 5));
                        i += 6;
                        break;

                    case >= 0xA5:
                        AppendKeyword(b);
                        if (b == BasicKeywords.Rem)
                        {
                            // The lexer drops exactly one space after REM; the rest is literal.
                            _sb.Append(' ');
                            _pendingSpace = false;
                            inRem = true;
                        }
                        i++;
                        break;

                    case 0xA3 or 0xA4:
                        AppendKeyword(b);
                        notes.Add(Loc.T("El programa usa comandos del 128K (SPECTRUM/PLAY), que no existen en el 48K.", "The program uses 128K commands (SPECTRUM/PLAY), which do not exist on the 48K."));
                        i++;
                        break;

                    case >= 0x10 and <= 0x15: // INK/PAPER/... control code + 1 parameter (coloured listings)
                        notes.Add(Loc.T("Se han quitado códigos de color incrustados en el listado (no afectan a la ejecución).", "Colour codes embedded in the listing have been removed (they do not affect execution)."));
                        i += 2;
                        break;

                    case 0x16 or 0x17: // AT / TAB control code + 2 parameters
                        notes.Add(Loc.T("Se han quitado códigos AT/TAB incrustados en el listado (no afectan a la ejecución).", "AT/TAB codes embedded in the listing have been removed (they do not affect execution)."));
                        i += 3;
                        break;

                    case < 0x20:
                        i++;
                        break;

                    case >= 0x80:
                        AppendCharacter(b);
                        i++;
                        break;

                    default:
                        AppendPlain((char)b);
                        i++;
                        break;
                }
            }
            return inRem ? _sb.ToString() : _sb.ToString().TrimEnd(); // REM text is kept byte for byte
        }

        private char Last => _sb.Length > 0 ? _sb[^1] : ' ';

        private void AppendPlain(char c)
        {
            if (c == ' ')
            {
                _pendingSpace = false;
                if (Last != ' ') _sb.Append(' ');
                _numberStart = -1;
                return;
            }

            bool startsNumber = char.IsAsciiDigit(c) || c == '.';
            bool continuesNumber = _numberStart >= 0 &&
                (startsNumber || c is 'e' or 'E' || (c is '+' or '-' && Last is 'e' or 'E'));
            if (!continuesNumber) _numberStart = -1;

            Append(c);
            if (startsNumber && _numberStart < 0 && !IsIdentifierChar(_sb.Length >= 2 ? _sb[^2] : ' '))
                _numberStart = _sb.Length - 1;
        }

        private static bool IsIdentifierChar(char c) => char.IsAsciiLetterOrDigit(c);

        private void Append(char c)
        {
            if (_pendingSpace)
            {
                bool skip = c is ':' or ')' or ',' or ';' or '\'' or ' ' or '=' or '<' or '>' or '+' or '*' or '/' or '^'
                    || (c == '(' && !_pendingSpaceBeforeParen);
                if (!skip && Last != ' ') _sb.Append(' ');
                _pendingSpace = false;
            }
            _sb.Append(c);
        }

        private void AppendKeyword(byte code)
        {
            string name = code switch { 0xA3 => "SPECTRUM", 0xA4 => "PLAY", _ => BasicKeywords.NameOf(code) };
            _numberStart = -1;

            if (name is "<=" or ">=" or "<>")
            {
                _pendingSpace = false;
                _sb.Append(name);
                _afterBin = false;
                return;
            }

            if (_pendingSpace && Last != ' ') _sb.Append(' ');
            _pendingSpace = false;
            if (_sb.Length > 0 && (char.IsAsciiLetterOrDigit(Last) || Last is '$' or '"' or ')' or '.' or ':' or ';'))
                _sb.Append(' ');

            _sb.Append(name);
            _pendingSpace = true;
            // Commands keep a space before '(' ("PRINT (a+b)"); functions don't ("ATTR(0,0)").
            _pendingSpaceBeforeParen = code is >= BasicKeywords.DefFn or BasicKeywords.Then or BasicKeywords.To
                or BasicKeywords.Step or BasicKeywords.Line or BasicKeywords.Not or BasicKeywords.And or BasicKeywords.Or;
            _afterBin = code == BasicKeywords.Bin;
        }

        private void CheckHiddenNumber(ReadOnlySpan<byte> stored)
        {
            if (_numberStart < 0)
            {
                _afterBin = false;
                return; // e.g. DEF FN parameter slots
            }

            double actual = SpectrumNumber.Decode(stored);
            string literal = _sb.ToString(_numberStart, _sb.Length - _numberStart);
            double? shown = _afterBin ? ParseBinary(literal)
                : double.TryParse(literal, NumberStyles.Float, CultureInfo.InvariantCulture, out var v) ? v : null;

            bool same = shown is { } s && Math.Abs(s - actual) <= Math.Max(1e-30, Math.Abs(actual) * 1e-8);
            if (!same)
            {
                string real = FormatNumber(actual);
                notes.Add(Loc.T($"Línea {lineNumber}: el listado muestra '{literal}' pero el valor guardado es {real} ", $"Line {lineNumber}: the listing shows '{literal}' but the stored value is {real} ") +
                          Loc.T("(número oculto, truco de protección). Se ha puesto el valor real.", "(hidden number, a protection trick). The real value has been used."));
                _sb.Length = _numberStart;
                if (_afterBin)
                {
                    // BIN cannot hold an arbitrary value: replace "BIN digits" by the plain number.
                    int binStart = _sb.ToString().LastIndexOf("BIN", StringComparison.Ordinal);
                    if (binStart >= 0) _sb.Length = binStart;
                }
                _sb.Append(real);
            }
            _numberStart = -1;
            _afterBin = false;
        }

        private static double? ParseBinary(string digits)
        {
            double value = 0;
            foreach (char c in digits)
            {
                if (c is not ('0' or '1')) return null;
                value = value * 2 + (c - '0');
            }
            return value;
        }

        private static string FormatNumber(double value) =>
            value == Math.Floor(value) && Math.Abs(value) < 1e10
                ? value.ToString("0", CultureInfo.InvariantCulture)
                : value.ToString("R", CultureInfo.InvariantCulture);

        /// <summary>Characters inside strings and REM, using the editor's escape sequences.</summary>
        private void AppendCharacter(byte b)
        {
            _pendingSpace = false;
            switch (b)
            {
                case (byte)'\\': _sb.Append(@"\\"); break;
                case 0x60: _sb.Append('£'); break;
                case 0x7F: _sb.Append('©'); break;
                case >= 0x20 and < 0x7F: _sb.Append((char)b); break;
                case >= 0x80 and <= 0x8F:
                {
                    int left = ((b & 2) != 0 ? 1 : 0) | ((b & 8) != 0 ? 2 : 0);
                    int right = ((b & 1) != 0 ? 1 : 0) | ((b & 4) != 0 ? 2 : 0);
                    _sb.Append('\\').Append(BlockChars[left]).Append(BlockChars[right]);
                    break;
                }
                case >= 0x90 and <= 0xA4: _sb.Append('\\').Append((char)('a' + b - 0x90)); break;
                default: _sb.Append(@"\{").Append(b).Append('}'); break;
            }
        }
    }
}

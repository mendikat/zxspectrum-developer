using static ZxSpectrum.Core.Basic.BasicKeywords;

namespace ZxSpectrum.Core.Basic;

public enum ExprType { Number, String }

/// <summary>
/// A line number used by GO TO, GO SUB, RUN, RESTORE, LIST, SAVE ... LINE.
/// When it is an expression (GO TO a*10), <see cref="IsComputed"/> is true, TargetLine is -1
/// and Token is the first token of the expression.
/// </summary>
public sealed record LineReference(int TargetLine, string Command, BasicToken Token)
{
    public bool IsComputed => TargetLine < 0;
}

/// <summary>
/// Recursive-descent checker for one line of Sinclair BASIC (48K).
/// Reports the first error of each statement, then continues with the next statement.
/// </summary>
public sealed class SyntaxChecker
{
    private readonly IReadOnlyList<BasicToken> _tokens;
    private readonly int _line;
    private readonly int _lineEndColumn;
    private readonly List<Diagnostic> _diagnostics;
    private int _pos;

    private sealed class StatementAbortedException : Exception;

    public SyntaxChecker(IReadOnlyList<BasicToken> tokens, int line, int lineEndColumn, List<Diagnostic> diagnostics)
    {
        _tokens = tokens;
        _line = line;
        _lineEndColumn = lineEndColumn;
        _diagnostics = diagnostics;
    }

    public List<LineReference> References { get; } = [];

    public void CheckLine()
    {
        while (!AtEnd)
        {
            try
            {
                ParseStatement();
                if (!AtEnd && !Current.IsSymbol(':'))
                    Fail(Current, Loc.T($"Sobra '{Current.Display}': se esperaba ':' o el final de la línea.", $"Unexpected '{Current.Display}': ':' or the end of the line was expected."));
            }
            catch (StatementAbortedException)
            {
                while (!AtEnd && !Current.IsSymbol(':')) _pos++;
            }
            if (!AtEnd) _pos++; // ':'
        }
    }

    // ----- Token helpers -------------------------------------------------------

    private bool AtEnd => _pos >= _tokens.Count;
    private BasicToken Current => _tokens[_pos];
    private bool AtStatementEnd => AtEnd || Current.IsSymbol(':');

    private BasicToken Take()
    {
        if (AtEnd) FailAtEnd(Loc.T("La sentencia está incompleta.", "The statement is incomplete."));
        return _tokens[_pos++];
    }

    private bool Accept(char symbol)
    {
        if (!AtEnd && Current.IsSymbol(symbol)) { _pos++; return true; }
        return false;
    }

    private bool AcceptKeyword(byte code)
    {
        if (!AtEnd && Current.IsKeyword(code)) { _pos++; return true; }
        return false;
    }

    private void Expect(char symbol)
    {
        if (Accept(symbol)) return;
        FailHere(Loc.T($"Se esperaba '{symbol}'.", $"'{symbol}' was expected."));
    }

    private void ExpectKeyword(byte code)
    {
        if (AcceptKeyword(code)) return;
        FailHere(Loc.T($"Se esperaba {NameOf(code)}.", $"{NameOf(code)} was expected."));
    }

    private void FailHere(string message)
    {
        if (AtEnd) FailAtEnd(message);
        Fail(Current, message + Loc.T($" Se encontró '{Current.Display}'.", $" Found '{Current.Display}'."));
    }

    [System.Diagnostics.CodeAnalysis.DoesNotReturn]
    private void Fail(BasicToken token, string message) => Fail(token.Start, token.Length, message);

    [System.Diagnostics.CodeAnalysis.DoesNotReturn]
    private void Fail(int column, int length, string message)
    {
        _diagnostics.Add(new Diagnostic(_line, column, Math.Max(1, length), message, DiagnosticSeverity.Error));
        throw new StatementAbortedException();
    }

    [System.Diagnostics.CodeAnalysis.DoesNotReturn]
    private void FailAtEnd(string message)
    {
        int column = AtEnd
            ? (_tokens.Count > 0 ? _tokens[^1].End : _lineEndColumn)
            : Current.Start;
        Fail(Math.Max(0, column - (AtEnd ? 1 : 0)), 1, message);
    }

    private void Warn(BasicToken token, string message) =>
        _diagnostics.Add(new Diagnostic(_line, token.Start, Math.Max(1, token.Length), message, DiagnosticSeverity.Warning));

    // ----- Statements ----------------------------------------------------------

    private void ParseStatement()
    {
        if (AtEnd || Current.IsSymbol(':')) return; // empty statement

        var command = Take();
        if (command.Kind != BasicTokenKind.Keyword)
        {
            if (command.Kind == BasicTokenKind.Identifier && !AtEnd && (Current.IsSymbol('=') || Current.IsSymbol('(')))
                Fail(command, Loc.T("Falta LET: en Sinclair BASIC las asignaciones se escriben 'LET variable=valor'.", "LET is missing: in Sinclair BASIC assignments are written 'LET variable=value'."));
            Fail(command, Loc.T($"Se esperaba un comando y se encontró '{command.Display}'.", $"A command was expected and '{command.Display}' was found."));
        }

        switch (command.Code)
        {
            case Let:
            {
                var target = ParseVariable(allowSubscripts: true);
                Expect('=');
                ExpectType(ParseExpression(), target);
                break;
            }

            case Print:
            case LPrint:
                ParsePrintItems(isInput: false);
                break;

            case Input:
                ParsePrintItems(isInput: true);
                break;

            case If:
                ExpectNumber(ParseExpression(), Loc.T("La condición de IF debe ser numérica (verdadero/falso).", "The IF condition must be numeric (true/false)."));
                if (!AtEnd && Current.Kind == BasicTokenKind.Number)
                    Fail(Current, Loc.T("Falta THEN. Además, en Sinclair BASIC se escribe 'THEN GO TO n', no 'THEN n'.", "THEN is missing. Also, in Sinclair BASIC you write 'THEN GO TO n', not 'THEN n'."));
                ExpectKeyword(Then);
                if (!AtEnd && Current.Kind == BasicTokenKind.Number)
                    Fail(Current, Loc.T("En Sinclair BASIC no se puede saltar con 'THEN n': escribe 'THEN GO TO n'.", "In Sinclair BASIC you cannot jump with 'THEN n': write 'THEN GO TO n'."));
                if (AtStatementEnd) FailAtEnd(Loc.T("Falta la sentencia después de THEN.", "The statement after THEN is missing."));
                ParseStatement();
                break;

            case GoTo:
            case GoSub:
                ParseLineNumberArgument(command, optional: false);
                break;

            case Run:
            case Restore:
            case List:
            case LList:
                ParseLineNumberArgument(command, optional: true);
                break;

            case Clear:
            case Randomize:
                if (!AtStatementEnd) ExpectNumber(ParseExpression());
                break;

            case For:
            {
                var variable = ExpectLoopVariable();
                Expect('=');
                ExpectNumber(ParseExpression());
                ExpectKeyword(To);
                ExpectNumber(ParseExpression());
                if (AcceptKeyword(Step)) ExpectNumber(ParseExpression());
                _ = variable;
                break;
            }

            case Next:
                ExpectLoopVariable();
                break;

            case Dim:
            {
                var name = Take();
                if (name.Kind != BasicTokenKind.Identifier || name.Text.TrimEnd('$').Length != 1)
                    Fail(name, Loc.T("DIM necesita el nombre de una matriz de una sola letra (por ejemplo a o a$).", "DIM needs the name of a one-letter array (for example a or a$)."));
                Expect('(');
                do ExpectNumber(ParseExpression()); while (Accept(','));
                Expect(')');
                break;
            }

            case Read:
                do ParseVariable(allowSubscripts: true); while (Accept(','));
                break;

            case Data:
                do ParseExpression(); while (Accept(','));
                break;

            case DefFn:
                ParseDefFn();
                break;

            case Rem:
                if (!AtEnd && Current.Kind == BasicTokenKind.RemText) _pos++;
                break;

            case Poke:
            case Out:
            case Beep:
                ExpectNumber(ParseExpression());
                Expect(',');
                ExpectNumber(ParseExpression());
                break;

            case Plot:
                ParseGraphicsColourItems();
                ParseNumbers(2);
                break;

            case Draw:
                ParseGraphicsColourItems();
                ParseNumbers(2);
                if (Accept(',')) ExpectNumber(ParseExpression());
                break;

            case Circle:
                ParseGraphicsColourItems();
                ParseNumbers(3);
                break;

            case Border:
            case Pause:
            case Ink:
            case Paper:
            case Flash:
            case Bright:
            case Inverse:
            case Over:
                ExpectNumber(ParseExpression());
                break;

            case Cls:
            case Stop:
            case Return:
            case New:
            case Continue:
            case Copy:
                break;

            case Load:
            case Save:
            case Verify:
            case Merge:
                ParseTapeCommand(command.Code);
                break;

            case Open:
                ExpectNumber(ParseExpression());
                Expect(',');
                ExpectString(ParseExpression());
                break;

            case Close:
                ExpectNumber(ParseExpression());
                break;

            case Cat:
            case Format:
            case Move:
            case Erase:
                Warn(command, Loc.T($"{NameOf(command.Code)} necesita Interface 1/Microdrive; en un 48K sin periféricos da error.", $"{NameOf(command.Code)} needs Interface 1/Microdrive; on a 48K without peripherals it gives an error."));
                while (!AtStatementEnd) _pos++;
                break;

            default:
                Fail(command, Loc.T($"'{NameOf(command.Code)}' no es un comando: no puede empezar una sentencia.", $"'{NameOf(command.Code)}' is not a command: it cannot start a statement."));
                break;
        }
    }

    private void ParseLineNumberArgument(BasicToken command, bool optional)
    {
        if (optional && AtStatementEnd) return;
        int first = _pos;
        ExpectNumber(ParseExpression());
        AddReference(first, NameOf(command.Code));
    }

    private void AddReference(int first, string command)
    {
        bool literal = _pos == first + 1 && _tokens[first].Kind == BasicTokenKind.Number;
        References.Add(new LineReference(literal ? (int)_tokens[first].Value : -1, command, _tokens[first]));
    }

    private void ParseNumbers(int count)
    {
        for (int i = 0; i < count; i++)
        {
            if (i > 0) Expect(',');
            ExpectNumber(ParseExpression());
        }
    }

    /// <summary>INK/PAPER/... items before PLOT, DRAW and CIRCLE coordinates, each followed by ';' or ','.</summary>
    private void ParseGraphicsColourItems()
    {
        while (!AtEnd && Current.Kind == BasicTokenKind.Keyword && IsColourItem(Current.Code))
        {
            _pos++;
            ExpectNumber(ParseExpression());
            if (!Accept(';') && !Accept(',')) FailHere(Loc.T("Se esperaba ';' después del atributo de color.", "';' was expected after the colour attribute."));
        }
    }

    private void ParseDefFn()
    {
        var name = Take();
        if (name.Kind != BasicTokenKind.Identifier || name.Text.TrimEnd('$').Length != 1)
            Fail(name, Loc.T("El nombre de una función DEF FN debe ser una sola letra (por ejemplo f o f$).", "The name of a DEF FN function must be a single letter (for example f or f$)."));
        Expect('(');
        if (!Accept(')'))
        {
            do
            {
                var parameter = Take();
                if (parameter.Kind != BasicTokenKind.Identifier || parameter.Text.TrimEnd('$').Length != 1)
                    Fail(parameter, Loc.T("Los parámetros de DEF FN deben ser variables de una sola letra.", "The parameters of DEF FN must be one-letter variables."));
            } while (Accept(','));
            Expect(')');
        }
        Expect('=');
        var body = ParseExpression();
        ExpectType(body, name.IsStringIdentifier ? ExprType.String : ExprType.Number);
    }

    private void ParseTapeCommand(byte command)
    {
        if (Accept('*'))
        {
            Warn(_tokens[_pos - 1], Loc.T("Las operaciones de Microdrive (*) necesitan Interface 1.", "Microdrive operations (*) need Interface 1."));
            while (!AtStatementEnd) _pos++;
            return;
        }

        ExpectString(ParseExpression(), Loc.T("El nombre del archivo debe ser una cadena.", "The file name must be a string."));
        if (AtStatementEnd) return;

        if (AcceptKeyword(Code))
        {
            if (!AtStatementEnd)
            {
                ExpectNumber(ParseExpression());
                if (Accept(',')) ExpectNumber(ParseExpression());
            }
        }
        else if (AcceptKeyword(Screen))
        {
        }
        else if (AcceptKeyword(Data))
        {
            var name = Take();
            if (name.Kind != BasicTokenKind.Identifier || name.Text.TrimEnd('$').Length != 1)
                Fail(name, Loc.T("DATA necesita el nombre de una matriz (por ejemplo a() o a$()).", "DATA needs the name of an array (for example a() or a$())."));
            Expect('(');
            Expect(')');
        }
        else if (command == Save && AcceptKeyword(Line))
        {
            int first = _pos;
            ExpectNumber(ParseExpression());
            AddReference(first, "SAVE ... LINE");
        }
        else
        {
            FailHere(Loc.T("Se esperaba CODE, SCREEN$, DATA", "CODE, SCREEN$, DATA") + (command == Save ? ", LINE" : "") + Loc.T(" o el final de la sentencia.", " or the end of the statement was expected."));
        }
    }

    private void ParsePrintItems(bool isInput)
    {
        bool needSeparator = false;
        while (!AtStatementEnd)
        {
            var t = Current;
            if (t.IsSymbol(';') || t.IsSymbol(',') || t.IsSymbol('\''))
            {
                _pos++;
                needSeparator = false;
                continue;
            }

            if (needSeparator)
                Fail(t, Loc.T("Falta un separador (; , o ') entre los elementos.", "A separator (; , or ') is missing between the items."));

            if (t.IsSymbol('#'))
            {
                _pos++;
                ExpectNumber(ParseExpression());
            }
            else if (t.IsKeyword(At))
            {
                _pos++;
                ExpectNumber(ParseExpression());
                Expect(',');
                ExpectNumber(ParseExpression());
            }
            else if (t.IsKeyword(Tab))
            {
                _pos++;
                ExpectNumber(ParseExpression());
            }
            else if (t.Kind == BasicTokenKind.Keyword && IsColourItem(t.Code))
            {
                _pos++;
                ExpectNumber(ParseExpression());
            }
            else if (isInput && t.IsKeyword(Line))
            {
                _pos++;
                var target = Current;
                if (ParseVariable(allowSubscripts: true) != ExprType.String)
                    Fail(target, Loc.T("INPUT LINE necesita una variable de cadena.", "INPUT LINE needs a string variable."));
            }
            else if (isInput && t.Kind == BasicTokenKind.Identifier)
            {
                ParseVariable(allowSubscripts: true);
            }
            else if (isInput && !(t.Kind == BasicTokenKind.String || t.IsSymbol('(')))
            {
                Fail(t, Loc.T("INPUT solo admite variables, textos entre comillas o expresiones entre paréntesis.", "INPUT only accepts variables, quoted texts or expressions in brackets."));
            }
            else
            {
                ParseExpression();
            }
            needSeparator = true;
        }
    }

    private ExprType ParseVariable(bool allowSubscripts)
    {
        var name = Take();
        if (name.Kind != BasicTokenKind.Identifier)
            Fail(name, Loc.T($"Se esperaba una variable y se encontró '{name.Display}'.", $"A variable was expected and '{name.Display}' was found."));

        bool isString = name.IsStringIdentifier;
        if (isString && name.Text.Length > 2)
            Fail(name, Loc.T("Las variables de cadena deben tener una sola letra seguida de $ (por ejemplo a$).", "String variables must have a single letter followed by $ (for example a$)."));

        if (allowSubscripts && !AtEnd && Current.IsSymbol('('))
        {
            if (!isString && name.Text.Length > 1)
                Fail(name, Loc.T("Las matrices deben tener nombres de una sola letra.", "Arrays must have one-letter names."));
            ParseSubscripts(allowSlices: isString);
        }
        return isString ? ExprType.String : ExprType.Number;
    }

    private BasicToken ExpectLoopVariable()
    {
        var name = Take();
        if (name.Kind != BasicTokenKind.Identifier || name.Text.Length != 1)
            Fail(name, Loc.T("La variable de control de FOR/NEXT debe ser una sola letra numérica.", "The FOR/NEXT control variable must be a single numeric letter."));
        return name;
    }

    /// <summary>( ... ) after an array or string: indexes, and for strings also slices "a TO b".</summary>
    private void ParseSubscripts(bool allowSlices)
    {
        Expect('(');
        do
        {
            bool hasStart = false;
            if (!AtEnd && !Current.IsSymbol(',') && !Current.IsSymbol(')') && !Current.IsKeyword(To))
            {
                ExpectNumber(ParseExpression());
                hasStart = true;
            }
            if (!AtEnd && Current.IsKeyword(To))
            {
                if (!allowSlices) Fail(Current, Loc.T("TO solo puede usarse para extraer partes de una cadena.", "TO can only be used to slice a string."));
                _pos++;
                if (!AtEnd && !Current.IsSymbol(',') && !Current.IsSymbol(')'))
                    ExpectNumber(ParseExpression());
            }
            else if (!hasStart)
            {
                FailHere(Loc.T("Se esperaba un índice.", "An index was expected."));
            }
        } while (Accept(','));
        Expect(')');
    }

    // ----- Expressions ---------------------------------------------------------

    private readonly record struct Expr(ExprType Type, int FirstToken, int LastToken);

    private Expr ParseExpression() => ParseBinary(1);

    private static int BinaryPriority(BasicToken t)
    {
        if (t.Kind == BasicTokenKind.Symbol)
        {
            return t.Text[0] switch
            {
                '^' => 10,
                '*' or '/' => 8,
                '+' or '-' => 6,
                '=' or '<' or '>' => 5,
                _ => 0,
            };
        }
        if (t.Kind == BasicTokenKind.Keyword)
        {
            return t.Code switch
            {
                LessEqual or GreaterEqual or NotEqual => 5,
                And => 3,
                Or => 2,
                _ => 0,
            };
        }
        return 0;
    }

    private Expr ParseBinary(int minPriority)
    {
        var left = ParseUnary();
        while (!AtEnd)
        {
            var op = Current;
            int priority = BinaryPriority(op);
            if (priority == 0 || priority < minPriority) break;
            _pos++;
            var right = ParseBinary(priority + 1);
            left = new Expr(CombineTypes(op, left, right), left.FirstToken, right.LastToken);
        }
        return left;
    }

    private ExprType CombineTypes(BasicToken op, Expr left, Expr right)
    {
        string name = op.Display;
        if (op.Kind == BasicTokenKind.Symbol && op.Text[0] == '+')
        {
            if (left.Type != right.Type) TypeMismatch(op, left, right, Loc.T("No se pueden sumar un número y una cadena.", "A number and a string cannot be added."));
            return left.Type;
        }
        if (BinaryPriority(op) == 5) // comparisons
        {
            if (left.Type != right.Type) TypeMismatch(op, left, right, Loc.T($"'{name}' debe comparar dos números o dos cadenas.", $"'{name}' must compare two numbers or two strings."));
            return ExprType.Number;
        }
        if (op.IsKeyword(And))
        {
            if (right.Type != ExprType.Number) TypeMismatch(op, right, right, Loc.T("La parte derecha de AND debe ser numérica.", "The right side of AND must be numeric."));
            return left.Type; // a$ AND n is valid and gives a string
        }
        if (left.Type != ExprType.Number || right.Type != ExprType.Number)
            TypeMismatch(op, left, right, Loc.T($"'{name}' solo funciona con números.", $"'{name}' only works with numbers."));
        return ExprType.Number;
    }

    [System.Diagnostics.CodeAnalysis.DoesNotReturn]
    private void TypeMismatch(BasicToken op, Expr left, Expr right, string message)
    {
        _ = op;
        Fail(_tokens[left.FirstToken].Start, _tokens[right.LastToken].End - _tokens[left.FirstToken].Start, message);
    }

    private Expr ParseUnary()
    {
        if (AtEnd) FailAtEnd(Loc.T("Falta una expresión.", "An expression is missing."));
        int first = _pos;
        var t = Current;

        if (t.IsSymbol('-') || t.IsSymbol('+'))
        {
            _pos++;
            var operand = ParseBinary(10); // unary minus binds tighter than * but looser than ^
            ExpectNumber(operand, Loc.T("El signo solo puede aplicarse a números.", "The sign can only be applied to numbers."));
            return new Expr(ExprType.Number, first, operand.LastToken);
        }
        if (t.IsKeyword(Not))
        {
            _pos++;
            var operand = ParseBinary(5);
            ExpectNumber(operand, Loc.T("NOT solo puede aplicarse a números.", "NOT can only be applied to numbers."));
            return new Expr(ExprType.Number, first, operand.LastToken);
        }
        return ParsePrimary();
    }

    /// <summary>Operand of a function such as SIN or LEN: binds tighter than any operator.</summary>
    private Expr ParseFunctionArgument()
    {
        if (AtEnd) FailAtEnd(Loc.T("Falta el argumento de la función.", "The function argument is missing."));
        int first = _pos;
        if (Current.IsSymbol('-') || Current.IsSymbol('+'))
        {
            _pos++;
            var operand = ParseFunctionArgument();
            ExpectNumber(operand);
            return new Expr(ExprType.Number, first, operand.LastToken);
        }
        return ParsePrimary();
    }

    private Expr ParsePrimary()
    {
        if (AtEnd) FailAtEnd(Loc.T("Falta una expresión.", "An expression is missing."));
        int first = _pos;
        var t = Take();

        switch (t.Kind)
        {
            case BasicTokenKind.Number:
                return new Expr(ExprType.Number, first, first);

            case BasicTokenKind.String:
                return WithOptionalSlice(first);

            case BasicTokenKind.Identifier:
            {
                _pos--;
                var type = ParseVariable(allowSubscripts: true);
                return new Expr(type, first, _pos - 1);
            }

            case BasicTokenKind.Symbol when t.Text[0] == '(':
            {
                var inner = ParseExpression();
                Expect(')');
                return inner.Type == ExprType.String
                    ? WithOptionalSlice(first)
                    : new Expr(ExprType.Number, first, _pos - 1);
            }

            case BasicTokenKind.Keyword:
                return ParseFunction(t, first);
        }

        _pos--;
        Fail(t, Loc.T($"Se esperaba una expresión y se encontró '{t.Display}'.", $"An expression was expected and '{t.Display}' was found."));
        return default;
    }

    private Expr WithOptionalSlice(int first)
    {
        if (!AtEnd && Current.IsSymbol('(')) ParseSubscripts(allowSlices: true);
        return new Expr(ExprType.String, first, _pos - 1);
    }

    private Expr ParseFunction(BasicToken t, int first)
    {
        ExprType result;
        switch (t.Code)
        {
            case Rnd:
            case Pi:
                result = ExprType.Number;
                break;

            case Inkey:
                if (Accept('#')) ExpectNumber(ParseFunctionArgument());
                return WithOptionalSlice(first);

            case Bin:
                if (!AtEnd && Current.Kind == BasicTokenKind.Number) _pos++;
                result = ExprType.Number;
                break;

            case Fn:
            {
                var name = Take();
                if (name.Kind != BasicTokenKind.Identifier || name.Text.TrimEnd('$').Length != 1)
                    Fail(name, Loc.T("FN necesita el nombre de una función de una sola letra (por ejemplo FN f(x)).", "FN needs the name of a one-letter function (for example FN f(x))."));
                Expect('(');
                if (!Accept(')'))
                {
                    do ParseExpression(); while (Accept(','));
                    Expect(')');
                }
                if (name.IsStringIdentifier) return WithOptionalSlice(first);
                result = ExprType.Number;
                break;
            }

            case Point:
            case Attr:
            case Screen:
                Expect('(');
                ExpectNumber(ParseExpression());
                Expect(',');
                ExpectNumber(ParseExpression());
                Expect(')');
                if (t.Code == Screen) return WithOptionalSlice(first);
                result = ExprType.Number;
                break;

            case Sin: case Cos: case Tan: case Asn: case Acs: case Atn: case Ln: case Exp:
            case Int: case Sqr: case Sgn: case Abs: case Peek: case In:
                ExpectNumber(ParseFunctionArgument(), Loc.T($"{NameOf(t.Code)} necesita un argumento numérico.", $"{NameOf(t.Code)} needs a numeric argument."));
                result = ExprType.Number;
                break;

            case Code:
            case Val:
            case Len:
                ExpectString(ParseFunctionArgument(), Loc.T($"{NameOf(t.Code)} necesita un argumento de cadena.", $"{NameOf(t.Code)} needs a string argument."));
                result = ExprType.Number;
                break;

            case Usr:
                ParseFunctionArgument(); // USR n (machine code) or USR "a" (UDG address)
                result = ExprType.Number;
                break;

            case Str:
            case Chr:
                ExpectNumber(ParseFunctionArgument(), Loc.T($"{NameOf(t.Code)} necesita un argumento numérico.", $"{NameOf(t.Code)} needs a numeric argument."));
                return WithOptionalSlice(first);

            case ValStr:
                ExpectString(ParseFunctionArgument(), Loc.T("VAL$ necesita un argumento de cadena.", "VAL$ needs a string argument."));
                return WithOptionalSlice(first);

            default:
                _pos--;
                Fail(t, Loc.T($"'{NameOf(t.Code)}' no puede usarse dentro de una expresión.", $"'{NameOf(t.Code)}' cannot be used inside an expression."));
                return default;
        }
        return new Expr(result, first, _pos - 1);
    }

    private void ExpectNumber(Expr e, string? message = null) => ExpectType(e, ExprType.Number, message);
    private void ExpectString(Expr e, string? message = null) => ExpectType(e, ExprType.String, message);

    private void ExpectType(Expr e, ExprType expected, string? message = null)
    {
        if (e.Type == expected) return;
        message ??= expected == ExprType.Number
            ? Loc.T("Se esperaba una expresión numérica y esto es una cadena.", "A numeric expression was expected and this is a string.")
            : Loc.T("Se esperaba una cadena y esto es una expresión numérica.", "A string was expected and this is a numeric expression.");
        var firstToken = _tokens[e.FirstToken];
        Fail(firstToken.Start, _tokens[e.LastToken].End - firstToken.Start, message);
    }
}

using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Core.Tests;

public class BasicTests
{
    [Fact]
    public void KeywordCodes_MatchTheRom()
    {
        Assert.Equal(0xA5, BasicKeywords.Rnd);
        Assert.Equal("PRINT", BasicKeywords.NameOf(0xF5));
        Assert.Equal("COPY", BasicKeywords.NameOf(0xFF));
        Assert.Equal("GO TO", BasicKeywords.NameOf(0xEC));
    }

    [Theory]
    [InlineData(1.0, new byte[] { 0x00, 0x00, 0x01, 0x00, 0x00 })]
    [InlineData(65535.0, new byte[] { 0x00, 0x00, 0xFF, 0xFF, 0x00 })]
    [InlineData(0.5, new byte[] { 0x80, 0x00, 0x00, 0x00, 0x00 })]
    [InlineData(2.5, new byte[] { 0x82, 0x20, 0x00, 0x00, 0x00 })]
    [InlineData(65536.0, new byte[] { 0x91, 0x00, 0x00, 0x00, 0x00 })]
    [InlineData(-0.5, new byte[] { 0x80, 0x80, 0x00, 0x00, 0x00 })]
    public void SpectrumNumber_Encodes(double value, byte[] expected) =>
        Assert.Equal(expected, SpectrumNumber.Encode(value));

    [Fact]
    public void Tokenizer_ProducesRomFormat()
    {
        var c = BasicCompiler.Analyze("10 goto 20\n20 PRINT \"A\"");
        Assert.False(c.HasErrors);
        byte[] expected =
        [
            0x00, 10, 10, 0, 0xEC, (byte)'2', (byte)'0', 0x0E, 0, 0, 20, 0, 0, 0x0D,
            0x00, 20, 5, 0, 0xF5, (byte)'"', (byte)'A', (byte)'"', 0x0D,
        ];
        Assert.Equal(expected, c.ToProgramBytes());
    }

    [Fact]
    public void Lexer_DoesNotSplitIdentifiersContainingKeywords()
    {
        var c = BasicCompiler.Analyze("10 LET total=1: LET tony=total");
        Assert.Empty(c.Diagnostics);
        Assert.Contains(c.Lines[0].Tokens, t => t.Kind == BasicTokenKind.Identifier && t.Text == "total");
    }

    [Fact]
    public void Escapes_ProduceGraphicsAndUdgs()
    {
        var c = BasicCompiler.Analyze("10 PRINT \"\\a\\::\\{65}\\*\"");
        Assert.False(c.HasErrors);
        var s = c.Lines[0].Tokens.Single(t => t.Kind == BasicTokenKind.String);
        Assert.Equal(new byte[] { 0x90, 0x8F, 65, 0x7F }, s.Bytes);
    }

    [Theory]
    [InlineData("10 PRINT \"HOLA\"")]
    [InlineData("10 LET a=1: LET b$=\"x\": PRINT a;b$")]
    [InlineData("10 FOR i=1 TO 10 STEP 2: PRINT AT i,0; INK 2;\"*\": NEXT i")]
    [InlineData("10 IF a$<>\"\" AND x>=1 OR NOT y THEN GO TO 100")]
    [InlineData("10 PRINT SIN PI/2, LEN a$, CODE \"A\", CHR$ 65, STR$ 3.5, VAL \"2+2\"")]
    [InlineData("10 PRINT a$(2 TO 3), b$( TO 2), \"abc\"(2), m(1,2)")]
    [InlineData("10 DIM a(10,2): DIM b$(5,10)")]
    [InlineData("10 DEF FN f(x)=x*2: DEF FN s$(a$)=a$+a$: PRINT FN f(2), FN s$(\"x\")")]
    [InlineData("10 INPUT \"Nombre: \";n$, (\"Edad\"); e: INPUT LINE l$")]
    [InlineData("10 PLOT 0,0: DRAW INK 2;100,50: DRAW 10,10,PI: CIRCLE 128,88,40")]
    [InlineData("10 BORDER 1: PAPER 7: INK 0: CLS: BEEP 0.5,10: PAUSE 50")]
    [InlineData("10 SAVE \"prog\" LINE 10: LOAD \"\" CODE 32768,100: LOAD \"pic\" SCREEN$")]
    [InlineData("10 REM esto es un comentario: PRINT no se analiza")]
    [InlineData("10 POKE 23609,100: RANDOMIZE USR 32768: LET a=PEEK 23560")]
    [InlineData("10 LET a=BIN 10101010 + -2^2")]
    [InlineData("10 PRINT INKEY$: PRINT POINT (1,1), ATTR (0,0), SCREEN$ (0,0)")]
    [InlineData("10 IF INKEY$=\"q\" THEN STOP")]
    public void Checker_AcceptsValidCode(string line)
    {
        var c = BasicCompiler.Analyze(line);
        Assert.False(c.HasErrors, string.Join("\n", c.Diagnostics));
    }

    [Theory]
    [InlineData("PRINT \"sin número\"", "número de línea")]
    [InlineData("10 PRINT \"sin cerrar", "sin cerrar")]
    [InlineData("10 LET a=\"texto\"", "numérica")]
    [InlineData("10 a=1", "Falta LET")]
    [InlineData("10 GO TO", "Falta")]
    [InlineData("10 FOR i=1 TO", "expresión")]
    [InlineData("10 PRINT (1+2", "')'")]
    [InlineData("10 IF a=1 THEN 100", "THEN GO TO")]
    [InlineData("10 PRINT \"a\" \"b\"", "separador")]
    [InlineData("10 LET a=1+\"x\"", "sumar")]
    [InlineData("10 NEXT ab", "una sola letra")]
    [InlineData("10 SIN 3", "no es un comando")]
    [InlineData("10 PRINT LEN 3", "cadena")]
    [InlineData("10 PRINT 1 ? 2", "Carácter no válido")]
    [InlineData("10 LET ab$=\"x\"", "una sola letra")]
    [InlineData("10 PRINT a: PRINT b PRINT c", "separador")]
    [InlineData("10 CLS 5", "Sobra")]
    public void Checker_ReportsErrors(string line, string expectedMessagePart)
    {
        var c = BasicCompiler.Analyze(line);
        Assert.True(c.HasErrors, "Se esperaba un error");
        Assert.Contains(c.Diagnostics, d => d.IsError && d.Message.Contains(expectedMessagePart, StringComparison.OrdinalIgnoreCase));
    }

    [Fact]
    public void Checker_WarnsAboutMissingJumpTarget()
    {
        var c = BasicCompiler.Analyze("10 GO TO 50\n20 STOP");
        Assert.False(c.HasErrors);
        var warning = Assert.Single(c.Diagnostics);
        Assert.Equal(DiagnosticSeverity.Warning, warning.Severity);
        Assert.Contains("no existe", warning.Message);
    }

    [Fact]
    public void Diagnostics_PointToTheRightColumn()
    {
        var c = BasicCompiler.Analyze("10 PRINT 1\n20 LET x=\"a\"");
        var d = Assert.Single(c.Diagnostics);
        Assert.Equal(1, d.Line);
        Assert.Equal(9, d.Column); // the string literal
    }
}

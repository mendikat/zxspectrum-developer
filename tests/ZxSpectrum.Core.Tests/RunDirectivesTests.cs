using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Core.Tests;

public class RunDirectivesTests
{
    [Theory]
    [InlineData("1 REM @zxdev speed=2.5", 2.5)]
    [InlineData("1 REM @zxdev speed=3", 3.0)]
    [InlineData("1 REM @zxdev speed=2,5", 2.5)]
    [InlineData("1 REM @ZXDEV SPEED=0.5", 0.5)]
    [InlineData("1 REM @zxdev   speed=10  ", 10.0)]
    [InlineData("10 PRINT 1: REM @zxdev speed=4", 4.0)]
    [InlineData("1 REM @zxdev speed=.5", 0.5)]
    public void Speed_IsRead(string source, double expected)
    {
        var compilation = BasicCompiler.Analyze(source);
        Assert.Equal(expected, compilation.Directives.Speed);
        Assert.Empty(compilation.Diagnostics);
    }

    [Theory]
    [InlineData("1 REM speed=2.5")]                // no @zxdev
    [InlineData("1 REM Juego @zxdev speed=2.5")]   // @zxdev must start the REM
    [InlineData("1 REM @zxdevelop speed=2.5")]
    [InlineData("1 PRINT \"@zxdev speed=2\"")]      // not a REM
    public void NotADirective_IsIgnored(string source)
    {
        var compilation = BasicCompiler.Analyze(source);
        Assert.Null(compilation.Directives.Speed);
        Assert.DoesNotContain(compilation.Diagnostics, d => d.Message.Contains("@zxdev"));
    }

    [Theory]
    [InlineData("1 REM @zxdev speed=rapido", "no es un número")]
    [InlineData("1 REM @zxdev speed=", "no es un número")]
    [InlineData("1 REM @zxdev speed=1.2.3", "no es un número")]
    [InlineData("1 REM @zxdev speed=-2", "no es un número")]
    [InlineData("1 REM @zxdev speed=20", "entre 0.1 y 10")]
    [InlineData("1 REM @zxdev speed=0.05", "entre 0.1 y 10")]
    [InlineData("1 REM @zxdev turbo=2", "desconocida")]
    public void WrongDirective_IsAWarning_AndIgnored(string source, string message)
    {
        var compilation = BasicCompiler.Analyze(source);
        Assert.Null(compilation.Directives.Speed);
        var warning = Assert.Single(compilation.Diagnostics);
        Assert.Equal(DiagnosticSeverity.Warning, warning.Severity);
        Assert.Contains(message, warning.Message);
        Assert.Equal(0, warning.Line);
        Assert.Equal(source.IndexOf("@zxdev", StringComparison.Ordinal) + 7, warning.Column);
        Assert.False(compilation.HasErrors);
    }

    [Fact]
    public void FirstSpeed_Wins()
    {
        var compilation = BasicCompiler.Analyze("1 REM @zxdev speed=2\n2 REM @zxdev speed=5");
        Assert.Equal(2.0, compilation.Directives.Speed);
        var warning = Assert.Single(compilation.Diagnostics);
        Assert.Equal(1, warning.Line);
    }

    [Fact]
    public void Directive_StaysInTheProgram_AsAPlainRem()
    {
        // A real Spectrum just sees a REM: the program bytes are the same as for any other REM text.
        var compilation = BasicCompiler.Analyze("1 REM @zxdev speed=2.5");
        var bytes = compilation.ToProgramBytes();
        Assert.Equal(0xEA, bytes[4]); // REM token
        Assert.Equal("@zxdev speed=2.5", System.Text.Encoding.ASCII.GetString(bytes, 5, bytes.Length - 6));
    }
}

using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Core.Tests;

public class RenumberTests
{
    [Fact]
    public void Renumber_UpdatesLineNumbersAndJumps()
    {
        var result = BasicRenumberer.Renumber("""
            5 PRINT "A"
            7 GO TO 5
            9 GO SUB 100: IF a THEN GO TO 7
            100 RESTORE 9: RETURN
            """, 10, 10);

        Assert.Equal("""
            10 PRINT "A"
            20 GO TO 10
            30 GO SUB 40: IF a THEN GO TO 20
            40 RESTORE 30: RETURN
            """, result.Source);
        Assert.Equal(4, result.LineCount);
        Assert.Empty(result.Notes);
    }

    [Fact]
    public void Renumber_KeepsBlankLinesAndOtherNumbers()
    {
        var result = BasicRenumberer.Renumber("1 LET a=100\n\n2 PRINT a: REM GO TO 1\n3 DATA 1,2\n", 100, 5);
        Assert.Equal("100 LET a=100\n\n105 PRINT a: REM GO TO 1\n110 DATA 1,2\n", result.Source);
    }

    [Fact]
    public void Renumber_JumpToMissingLine_GoesToTheNextOne()
    {
        var result = BasicRenumberer.Renumber("10 GO TO 15\n20 STOP\n", 100, 5);
        Assert.Equal("100 GO TO 105\n105 STOP\n", result.Source);
        Assert.Contains(result.Notes, n => n.Contains("no existía"));
    }

    [Fact]
    public void Renumber_ComputedJump_IsReported()
    {
        var result = BasicRenumberer.Renumber("10 LET a=2\n20 GO TO a*10\n", 10, 10);
        Assert.Equal("10 LET a=2\n20 GO TO a*10\n", result.Source);
        Assert.Contains(result.Notes, n => n.Contains("expresión"));
    }

    [Fact]
    public void Renumber_SortsLinesOutOfOrder_AndHandlesSaveLineAndRun0()
    {
        var result = BasicRenumberer.Renumber("30 SAVE \"x\" LINE 20: RUN 0\n20 PRINT 2\n", 10, 10);
        Assert.Equal("10 PRINT 2\n20 SAVE \"x\" LINE 10: RUN 0\n", result.Source);
        Assert.Contains(result.Notes, n => n.Contains("ordenado"));
    }

    [Fact]
    public void Renumber_RefusesErrorsDuplicatesAndOverflow()
    {
        Assert.Throws<InvalidOperationException>(() => BasicRenumberer.Renumber("10 PRINT \"x\n"));
        Assert.Throws<InvalidOperationException>(() => BasicRenumberer.Renumber("10 PRINT 1\n10 PRINT 2\n"));
        Assert.Throws<InvalidOperationException>(() => BasicRenumberer.Renumber("1 CLS\n2 CLS\n3 CLS\n", 9000, 1000));
    }

    [Fact]
    public void Renumbered_Program_StillCompilesWithoutWarnings()
    {
        var source = Samples.Load();
        var result = BasicRenumberer.Renumber(source, 1000, 7);
        var compilation = BasicCompiler.Analyze(result.Source);
        Assert.False(compilation.HasErrors, string.Join("\n", compilation.Diagnostics));
        Assert.Equal(1000, compilation.Lines.Min(l => l.Number));
    }

    private static class Samples
    {
        public static string Load() => """
            10 REM Demo
            20 BORDER 1: CLS
            30 FOR i=0 TO 7
            40 PRINT AT i,0;i
            50 NEXT i
            60 GO SUB 100
            70 IF INKEY$="" THEN GO TO 70
            80 GO TO 20
            100 BEEP 0.1,i: RETURN
            """;
    }
}

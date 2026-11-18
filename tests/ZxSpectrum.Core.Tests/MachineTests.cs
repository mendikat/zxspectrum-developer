using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tests;

public class MachineTests
{
    private static readonly Lazy<(Spectrum48 Machine, MachineSnapshot Booted)> Booted = new(() =>
    {
        var zx = new Spectrum48();
        zx.Boot();
        return (zx, zx.SaveSnapshot());
    });

    /// <summary>Loads the program, types RUN and returns the screen text after the given frames.</summary>
    private static string[] Run(string source, int frames = 150)
    {
        var compilation = BasicCompiler.Analyze(source);
        Assert.False(compilation.HasErrors, string.Join("\n", compilation.Diagnostics));

        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value.Booted);
        zx.LoadBasicProgram(compilation.ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < frames; i++) zx.RunFrame();
        return ScreenText.Read(zx.Memory);
    }

    [Fact]
    public void Boot_ShowsCopyrightMessage()
    {
        var screen = ScreenText.Read(Booted.Value.Booted.Memory);
        Assert.Contains(screen, l => l.Contains("© 1982 Sinclair Research Ltd"));
    }

    [Fact]
    public void Run_PrintsText_AndEndsWithOk()
    {
        var screen = Run("10 PRINT \"HOLA\"");
        Assert.Equal("HOLA", screen[0]);
        Assert.Contains(screen, l => l.StartsWith("0 OK, 10:1"));
    }

    [Fact]
    public void Run_ForLoopWithDecimals()
    {
        var screen = Run("10 FOR i=1 TO 3: PRINT i*2.5: NEXT i");
        Assert.Equal(["2.5", "5", "7.5"], screen[..3]);
    }

    [Fact]
    public void Run_DefFn_And_GoSub()
    {
        var screen = Run("""
            10 DEF FN f(x,y)=x*x+y
            20 GO SUB 100
            30 STOP
            100 PRINT FN f(3,1)
            110 RETURN
            """);
        Assert.Equal("10", screen[0]);
    }

    [Fact]
    public void Run_StringSlicing_AndReadData()
    {
        var screen = Run("""
            10 LET a$="HOLA MUNDO"
            20 PRINT a$(6 TO)
            30 READ n,b$: PRINT n;b$
            40 DATA 42,"!"
            """);
        Assert.Equal("MUNDO", screen[0]);
        Assert.Equal("42!", screen[1]);
    }

    [Fact]
    public void Run_RuntimeError_IsReportedByRom()
    {
        var screen = Run("10 PRINT 1/0");
        Assert.Contains(screen, l => l.StartsWith("6 Number too big, 10:1"));
    }

    [Theory]
    [InlineData("10 PRINT 1\n20 PRINT x", true, 2, 20)]
    [InlineData("10 PRINT 1", true, 0, 10)]
    [InlineData("10 INPUT a", false, -1, -1)]
    [InlineData("10 PAUSE 0", false, -1, -1)]
    [InlineData("10 GO TO 10", false, -1, -1)]
    public void Machine_KnowsWhenProgramFinished(string source, bool finished, int report, int line)
    {
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value.Booted);
        Assert.True(zx.IsWaitingForCommand);

        zx.LoadBasicProgram(BasicCompiler.Analyze(source).ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 100; i++) zx.RunFrame();

        Assert.Equal(finished, zx.IsWaitingForCommand);
        if (finished)
        {
            Assert.Equal(report, zx.LastReportCode);
            Assert.Equal(line, zx.CurrentLine.Line);
        }
    }

    [Fact]
    public void Machine_PrintingInALoop_IsNeverTakenAsFinished()
    {
        // PRINT goes through OUT-CODE, PRINT-A-2 and CALL-SUB (0x15EF-0x1601), right after the editor's WAIT-KEY routines.
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value.Booted);
        zx.LoadBasicProgram(BasicCompiler.Analyze("10 PRINT AT 0,0;\"HOLA\";AT 1,0;1234: GO TO 10").ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 20; i++) zx.RunFrame();

        var hits = new List<string>();
        for (int i = 0; i < 3000; i++)
        {
            zx.Cpu.Step();
            if (zx.IsWaitingForCommand) hits.Add($"PC={zx.Cpu.PC:X4}");
        }
        Assert.Empty(hits);
    }

    [Fact]
    public void Beep_ProducesATone_WithTheRightPitch()
    {
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value.Booted);
        zx.LoadBasicProgram(BasicCompiler.Analyze("10 BEEP 0.5,0").ToProgramBytes()); // middle C, 261.63 Hz
        zx.TypeRun();

        var samples = new List<short>();
        var edgesPerFrame = new List<long>();
        for (int i = 0; i < 80; i++)
        {
            long before = zx.Beeper.EdgeCount;
            zx.RunFrame();
            edgesPerFrame.Add(zx.Beeper.EdgeCount - before);
            samples.AddRange(zx.Beeper.Samples);
        }

        // 261.63 Hz = 10.5 speaker changes per 20 ms frame, for 0.5 s (~25 frames).
        var toneFrames = edgesPerFrame.Where(e => e is >= 9 and <= 12).ToList();
        Assert.InRange(toneFrames.Count, 22, 27);
        Assert.Contains(samples, s => s > 3000);
        Assert.Contains(samples, s => s < -3000);
    }

    [Fact]
    public void Keyboard_VeryShortTapIsNotLost()
    {
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value.Booted);
        zx.SetKey(SpectrumKey.P, true);   // in K mode, P types the PRINT keyword
        zx.SetKey(SpectrumKey.P, false);  // released before the ROM could scan it
        for (int i = 0; i < 10; i++) zx.RunFrame();

        var screen = ScreenText.Read(zx.Memory);
        Assert.True(screen.Any(l => l.StartsWith("PRINT")), string.Join("|", screen));
    }

    [Fact]
    public void Run_UnknownVariable_IsReportedByRom()
    {
        var screen = Run("10 PRINT x");
        Assert.Contains(screen, l => l.StartsWith("2 Variable not found, 10:1"));
    }
}

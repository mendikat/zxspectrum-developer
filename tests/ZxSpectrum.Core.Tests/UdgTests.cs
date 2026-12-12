using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tests;

public class UdgTests
{
    private static readonly byte[] Smiley = [0x3C, 0x42, 0xA5, 0x81, 0xA5, 0x99, 0x42, 0x3C];

    [Fact]
    public void BootedMachine_HasLettersAsDefaultUdgs()
    {
        var zx = new Spectrum48();
        zx.Boot();
        var udgs = zx.ReadUdgs();
        // UDG A is a copy of the ROM's letter A (character 65 at 0x3D00 + (65-32)*8).
        Assert.Equal(zx.Memory.AsSpan(0x3D00 + (65 - 32) * 8, 8).ToArray(), udgs[..8]);
    }

    [Theory]
    [InlineData(UdgCodeStyle.Subroutine, true)]
    [InlineData(UdgCodeStyle.Subroutine, false)]
    [InlineData(UdgCodeStyle.DataOnly, true)]
    public void GeneratedCode_IsValidBasic(UdgCodeStyle style, bool binary)
    {
        var udgs = new byte[Spectrum48.UdgBytes];
        Smiley.CopyTo(udgs, 8 * 2);
        var lines = UdgCode.Generate(udgs, 0, 3, 9000, 10, style, binary);

        var compilation = BasicCompiler.Analyze(UdgCode.ToText(lines));
        Assert.False(compilation.HasErrors, string.Join("\n", compilation.Diagnostics));
        Assert.Equal(style == UdgCodeStyle.Subroutine ? 6 : 4, lines.Count);
    }

    [Fact]
    public void GeneratedSubroutine_DefinesTheGraphicsWhenRun()
    {
        var udgs = new byte[Spectrum48.UdgBytes];
        Smiley.CopyTo(udgs, 8 * 2); // UDG C
        var subroutine = UdgCode.Generate(udgs, 2, 2, 9000, 10, UdgCodeStyle.Subroutine, binary: true);
        string program = "10 GO SUB 9000: PRINT \"\\c\": STOP\n" + UdgCode.ToText(subroutine);

        var zx = new Spectrum48();
        zx.Boot();
        zx.LoadBasicProgram(BasicCompiler.Analyze(program).ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 100; i++) zx.RunFrame();

        Assert.Equal(Smiley, zx.ReadUdgs()[16..24]);
        var screen = ScreenText.Read(zx.Memory);
        Assert.True(screen.Any(l => l.StartsWith("9 STOP statement")), string.Join("|", screen));
        for (int row = 0; row < 8; row++) // the smiley is on screen at 0,0
            Assert.Equal(Smiley[row], zx.Memory[ScreenRenderer.PixelAddress(row, 0)]);
    }

    [Fact]
    public void Preview_ReadsGeneratedSubroutineWithoutRunning()
    {
        var udgs = new byte[Spectrum48.UdgBytes];
        Smiley.CopyTo(udgs, 8 * 2); // UDG C
        var lines = UdgCode.Generate(udgs, 2, 3, 9000, 10, UdgCodeStyle.Subroutine, binary: true);
        var compilation = BasicCompiler.Analyze("10 GO SUB 9000\n" + UdgCode.ToText(lines));

        var preview = UdgPreview.FromSource(compilation, new byte[Spectrum48.UdgBytes]);

        Assert.NotNull(preview);
        Assert.Equal(Smiley, preview[16..24]);
    }

    [Fact]
    public void Preview_ReadsHandWrittenLoopAfterOtherData()
    {
        string program = """
            10 RESTORE 100: FOR i=0 TO 7: READ a: POKE USR "b"+i,a: NEXT i
            20 POKE USR "U"+1,BIN 11111111
            90 DATA "texto",1,2
            100 DATA 60,66,165,129
            110 DATA 165,153,66,60
            """;
        var basis = new byte[Spectrum48.UdgBytes];
        var preview = UdgPreview.FromSource(BasicCompiler.Analyze(program), basis);

        Assert.NotNull(preview);
        Assert.Equal(Smiley, preview[8..16]);
        Assert.Equal(255, preview[20 * 8 + 1]);
        Assert.All(preview[..8], b => Assert.Equal(0, b));
    }

    private static MachineSnapshot BootedEditor()
    {
        var zx = new Spectrum48();
        zx.Boot();
        return zx.SaveSnapshot();
    }

    [Fact]
    public void PreviewByRunning_HandlesAnyWayOfPoking()
    {
        string program = """
            10 GO SUB 100: PAUSE 0: STOP
            100 RESTORE 200: FOR f=USR "d" TO USR "d"+7: READ x: POKE f,x: NEXT f: RETURN
            200 DATA 60,66,165,129,165,153,66,60
            """;
        var compilation = BasicCompiler.Analyze(program);
        Assert.Null(UdgPreview.FromSource(compilation, new byte[Spectrum48.UdgBytes])); // too clever for the static reader

        var preview = UdgPreview.ByRunning(compilation.ToProgramBytes(), BootedEditor(), CancellationToken.None);

        Assert.NotNull(preview);
        Assert.Equal(Smiley, preview[24..32]);
    }

    [Fact]
    public void PreviewByRunning_RatonSample()
    {
        string dir = AppContext.BaseDirectory;
        while (!File.Exists(Path.Combine(dir, "ZxDeveloper.sln"))) dir = Path.GetDirectoryName(dir)!;
        var compilation = BasicCompiler.Analyze(File.ReadAllText(Path.Combine(dir, "samples", "RATON", "RATON.BAS")));

        var preview = UdgPreview.ByRunning(compilation.ToProgramBytes(), BootedEditor(), CancellationToken.None);

        Assert.NotNull(preview);
        Assert.Equal(new byte[] { 24, 60, 126, 189, 60, 60, 24, 8 }, preview[..8]); // first DATA line at 9100
    }

    [Fact]
    public void Preview_IsNullWithoutUdgDefinitions() =>
        Assert.Null(UdgPreview.FromSource(BasicCompiler.Analyze("10 PRINT \"\\a\""), new byte[Spectrum48.UdgBytes]));

    [Fact]
    public void WriteUdgs_PokesIntoTheUdgArea()
    {
        var zx = new Spectrum48();
        zx.Boot();
        zx.WriteUdgs(Smiley, firstIndex: 20); // U
        Assert.Equal(Smiley, zx.ReadUdgs()[160..168]);
    }
}

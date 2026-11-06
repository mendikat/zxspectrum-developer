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
    public void WriteUdgs_PokesIntoTheUdgArea()
    {
        var zx = new Spectrum48();
        zx.Boot();
        zx.WriteUdgs(Smiley, firstIndex: 20); // U
        Assert.Equal(Smiley, zx.ReadUdgs()[160..168]);
    }
}

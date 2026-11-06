using ZxSpectrum.Core.Asm;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Core.Tests;

public class AssemblerTests
{
    private static byte[] Bytes(string source)
    {
        var result = Z80Assembler.Assemble(source);
        Assert.False(result.HasErrors, string.Join("\n", result.Diagnostics));
        return result.Flatten();
    }

    [Fact]
    public void Disassembler_ReadsTheRomStart()
    {
        var rom = Spectrum48.LoadEmbeddedRom();
        var code = Z80Disassembler.Disassemble(a => rom[a], 0, 4);
        Assert.Equal(["DI", "XOR A", "LD DE,$FFFF", "JP $11CB"], code.Select(i => i.Text));
    }

    [Fact]
    public void EveryInstructionForm_AssemblesAndDisassemblesBack()
    {
        Assert.True(Z80Disassembler.AllForms.Count > 650, $"Solo {Z80Disassembler.AllForms.Count} formas");
        foreach (var form in Z80Disassembler.AllForms)
        {
            string text = form.Template.Replace("{nn}", "$1234").Replace("{n}", "$12")
                .Replace("{d}", "+5").Replace("{e}", "$8010");
            var result = Z80Assembler.Assemble("ORG $8000\n " + text);
            Assert.False(result.HasErrors, $"{text}: {string.Join("; ", result.Diagnostics.Select(d => d.Message))}");

            byte[] bytes = result.Flatten();
            Assert.Equal(form.Length, bytes.Length);
            var back = Z80Disassembler.Disassemble(a => a - 0x8000 < bytes.Length ? bytes[a - 0x8000] : (byte)0, 0x8000);
            Assert.Equal(text, back.Text);
        }
    }

    [Theory]
    [InlineData("LD A,5", new byte[] { 0x3E, 0x05 })]
    [InlineData("ld (ix+3),$ff", new byte[] { 0xDD, 0x36, 0x03, 0xFF })]
    [InlineData("LD A,(IX)", new byte[] { 0xDD, 0x7E, 0x00 })]
    [InlineData("BIT 7,(IY-1)", new byte[] { 0xFD, 0xCB, 0xFF, 0x7E })]
    [InlineData("EX AF,AF'", new byte[] { 0x08 })]
    [InlineData("RST 38h", new byte[] { 0xFF })]
    [InlineData("IN A,(254)", new byte[] { 0xDB, 0xFE })]
    [InlineData("OUT (C),A", new byte[] { 0xED, 0x79 })]
    [InlineData("SUB A,B", new byte[] { 0x90 })]
    [InlineData("ADD B", new byte[] { 0x80 })]
    [InlineData("JP HL", new byte[] { 0xE9 })]
    [InlineData("LD HL,(23606)", new byte[] { 0x2A, 0x36, 0x5C })]
    [InlineData("LD (HL),%10101010", new byte[] { 0x36, 0xAA })]
    [InlineData("LD BC,0x4000+6144", new byte[] { 0x01, 0x00, 0x58 })]
    [InlineData("LD A,'A'+1", new byte[] { 0x3E, 0x42 })]
    [InlineData("LD IXH,7", new byte[] { 0xDD, 0x26, 0x07 })]
    [InlineData("IM 2", new byte[] { 0xED, 0x5E })]
    public void Assembles_KnownEncodings(string instruction, byte[] expected) =>
        Assert.Equal(expected, Bytes(" " + instruction));

    [Fact]
    public void Labels_Directives_AndRelativeJumps()
    {
        var result = Z80Assembler.Assemble("""
                    ORG 40000
            SCREEN  EQU $4000
            start:  LD HL,SCREEN
                    LD B,count
            loop    LD (HL),$FF     ; fill
                    INC HL
                    DJNZ loop
                    JR end
            text:   DB "AB",13,'C'
                    DW start,$1234
                    DS 3,$EE
            end:    RET
            count   EQU 4
            """);

        Assert.False(result.HasErrors, string.Join("\n", result.Diagnostics));
        Assert.Equal(40000, result.Symbols["start"]);
        Assert.Equal(40000, result.EntryPoint);
        Assert.Equal(new byte[]
        {
            0x21, 0x00, 0x40, 0x06, 0x04, 0x36, 0xFF, 0x23, 0x10, 0xFB, 0x18, 0x0B,
            0x41, 0x42, 0x0D, 0x43, 0x40, 0x9C, 0x34, 0x12, 0xEE, 0xEE, 0xEE, 0xC9,
        }, result.Flatten());
    }

    [Theory]
    [InlineData(" LD A,HL", "no existe")]
    [InlineData(" FOO 3", "desconocida")]
    [InlineData(" LD A,300", "rango")]
    [InlineData(" JP nowhere", "no definido")]
    [InlineData(" LD A,(IX+200)", "rango")]
    [InlineData("x1: NOP\nx1: NOP", "repetida")]
    [InlineData("a: NOP", "registro")]
    [InlineData(" JR far\n DS 200\nfar: RET", "demasiado lejos")]
    public void Reports_Errors(string source, string message)
    {
        var result = Z80Assembler.Assemble(source);
        Assert.True(result.HasErrors);
        Assert.Contains(result.Diagnostics, d => d.Message.Contains(message, StringComparison.OrdinalIgnoreCase));
    }

    [Fact]
    public void BasicLoader_PokesAndRunsTheCode()
    {
        var code = Z80Assembler.Assemble("""
                    ORG 40000
                    LD A,4          ; green border
                    OUT (254),A
                    RET
                    DS 20,$AA       ; more than one DATA line
            """);
        var (lines, goSub) = MachineCodeLoader.Generate(code.Flatten(), code.Start, code.EntryPoint, 9000, 10, run: true);
        string program = goSub + "\n10 PRINT PEEK 40023: STOP\n" + UdgCode.ToText(lines);

        var compilation = BasicCompiler.Analyze(program);
        Assert.False(compilation.HasErrors, string.Join("\n", compilation.Diagnostics));
        Assert.StartsWith("CLEAR 39999", goSub.Text);

        var zx = new Spectrum48();
        zx.Boot();
        zx.LoadBasicProgram(compilation.ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 150; i++) zx.RunFrame();

        var screen = ScreenText.Read(zx.Memory);
        Assert.Equal("170", screen[0]); // $AA, the last byte loaded
        Assert.Equal(4, zx.BorderColor);
        Assert.Equal(39999, zx.ReadWord(SystemVariables.RamTop));
    }

    [Fact]
    public void AssembledCode_RunsOnTheSpectrum()
    {
        var code = Z80Assembler.Assemble("""
                    ORG 32768
                    LD A,2          ; red border
                    OUT (254),A
                    LD BC,1234      ; USR returns BC
                    RET
            """);
        Assert.False(code.HasErrors);

        var zx = new Spectrum48();
        zx.Boot();
        foreach (var segment in code.Segments)
            for (int i = 0; i < segment.Bytes.Length; i++) zx.WriteMemory((ushort)(segment.Address + i), segment.Bytes[i]);
        zx.LoadBasicProgram(BasicCompiler.Analyze("10 PRINT USR 32768").ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 80; i++) zx.RunFrame();

        Assert.Equal("1234", ScreenText.Read(zx.Memory)[0]);
        Assert.Equal(2, zx.BorderColor);
    }
}

using ZxSpectrum.Core.Asm;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Snapshots;

namespace ZxSpectrum.Core.Tests;

public class ProgramDisassemblerTests
{
    private const string Program = """
                ORG $8000
        start:  LD HL,message
                CALL print
                LD A,(counter)
                INC A
                LD (patch+1),A          ; self-modifying code
                RST $28                 ; ROM calculator
                DEFB $34,$40,$B0,$00,$0A ; stk-data 10 (contains no $38 by accident)
                DEFB $0F,$38            ; addition, end-calc
                LD B,10
        loop:   DJNZ loop
                CALL tableJump
        patch:  LD A,0
                JR start
        print:  LD A,(HL)
                AND A
                RET Z
                RST $10
                INC HL
                JR print
        tableJump:
                LD HL,$5800
                LD DE,$ED6B
                DEFB $ED,$6B            ; LD HL,(nn) with the long encoding
                DEFW counter
                RET
        message:
                DEFM "HELLO WORLD"
                DEFB 0
        counter:
                DEFB 7
        graphics:
                DEFB $FF,$81,$81,$FF,$00,$18,$3C,$7E
                DEFS 20,0
                DEFB $C9,$01                 ; looks like code but nothing reaches it
        error:  RST $08
                DEFB 4                       ; error code byte
        """;

    private static (byte[] Memory, AsmResult Result) Build()
    {
        var result = Z80Assembler.Assemble(Program);
        Assert.False(result.HasErrors, string.Join("\n", result.Diagnostics));
        var memory = new byte[0x10000];
        foreach (var s in result.Segments) s.Bytes.CopyTo(memory, s.Address);
        return (memory, result);
    }

    [Fact]
    public void Source_AssemblesBackToTheSameBytes()
    {
        var (memory, result) = Build();
        var disassembly = ProgramDisassembler.Disassemble(memory,
            [new EntryPoint(0x8000, "inicio", "test"), new EntryPoint((ushort)result.Symbols["error"], null, "error")]);

        var again = Z80Assembler.Assemble(disassembly.Source);
        Assert.False(again.HasErrors, string.Join("\n", again.Diagnostics) + "\n" + disassembly.Source);
        Assert.Equal(disassembly.Start, again.Start);
        Assert.Equal(memory[disassembly.Start..disassembly.End], again.Flatten());
        Assert.Equal(0x8000, disassembly.Start);
        Assert.Equal(result.End, disassembly.End);
    }

    [Fact]
    public void Separates_CodeFromData_AndLabelsTheFlow()
    {
        var (memory, result) = Build();
        var source = ProgramDisassembler.Disassemble(memory,
            [new EntryPoint(0x8000, "inicio", "test"), new EntryPoint((ushort)result.Symbols["error"], null, "error")]).Source;
        string Sym(string name) => result.Symbols[name].ToString("X4");

        Assert.Contains("inicio:", source);
        Assert.Contains($"CALL S{Sym("print")}", source);
        Assert.Contains($"S{Sym("print")}:", source);
        Assert.Contains($"DJNZ L{Sym("loop")}", source);
        Assert.Contains($"LD HL,D{Sym("message")}", source);
        Assert.Contains($"LD A,(D{Sym("counter")})", source);
        Assert.Contains($"LD (L{Sym("patch")}+1),A", source);
        Assert.Contains("JR inicio", source);
        Assert.Contains("LD HL,$5800", source);                 // outside the program: stays a number
        Assert.Contains("DEFM \"HELLO WORLD\"", source);
        Assert.Contains("DEFS 20,$00", source);
        Assert.Contains("DEFB $34,$40,$B0,$00,$0A,$0F,$38", source); // calculator bytes are data
        Assert.Contains("(codificación alternativa)", source);
        Assert.Contains("DEFB $C9,$01", source);                // looks like RET but nothing reaches it
    }

    [Fact]
    public void Finds_EntryPoints_OfASnapshot()
    {
        var memory = new byte[0x10000];
        Array.Copy(Spectrum48.LoadEmbeddedRom(), memory, 0x4000);
        // Stack: a return address right after a CALL at $9000.
        memory[0x9000] = 0xCD; memory[0x9001] = 0x00; memory[0x9002] = 0xA0;
        memory[0xFF00] = 0x03; memory[0xFF01] = 0x90;
        // IM 2 vector at $B0FF pointing to $C000.
        memory[0xB0FF] = 0x00; memory[0xB100] = 0xC0;
        var state = new MachineSnapshot(memory, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, SP: 0xFF00, PC: 0x8000,
            I: 0xB0, R: 0, IFF1: true, IFF2: true, InterruptMode: 2, Halted: false, BorderColor: 0);
        var snapshot = new SnapshotFile { Memory = memory, State = state, Format = ".z80", Hardware = "48K" };

        var entries = ProgramDisassembler.FindEntryPoints(snapshot);

        Assert.Equal(0x8000, entries[0].Address);
        Assert.Equal("inicio", entries[0].Name);
        Assert.Contains(entries, e => e.Name == "interrupcion");
        Assert.Contains(entries, e => e.Address == 0x9000 && e.Name == null);
    }

    [Fact]
    public void Finds_UsrEntryPoints_OfTheBasicInMemory_AndOfTheEditor()
    {
        var zx = new Spectrum48();
        zx.Boot();
        zx.LoadBasicProgram(BasicCompiler.Analyze("10 CLEAR 30699\n20 LOAD \"\" CODE\n30 RANDOMIZE USR 30700").ToProgramBytes());
        var memory = (byte[])zx.Memory.Clone();
        memory[30700] = 0x3E; memory[30701] = 0x02; // LD A,2
        memory[30702] = 0xC9;                       // RET

        var entries = ProgramDisassembler.FindUsrEntryPoints(memory, "10 PRINT USR 40000");
        var disassembly = ProgramDisassembler.Disassemble(memory, entries.Take(1).ToList());

        Assert.Equal([30700, 40000], entries.Select(e => (int)e.Address));
        Assert.Equal("usr_30700", entries[0].Name);
        Assert.Equal(2, disassembly.Instructions);
        Assert.Contains("RET", disassembly.Source);
    }

    [Fact]
    public void RealCode_TheRomCopiedToRam_AssemblesBackIdentically()
    {
        var memory = new byte[0x10000];
        Array.Copy(Spectrum48.LoadEmbeddedRom(), 0, memory, 0x4000, 0x4000);
        var entries = Enumerable.Range(0, 0x4000 / 0x40)
            .Select(i => new EntryPoint((ushort)(0x4000 + i * 0x40), null, "test")).ToList();

        var disassembly = ProgramDisassembler.Disassemble(memory, entries);
        var again = Z80Assembler.Assemble(disassembly.Source);

        Assert.False(again.HasErrors, string.Join("\n", again.Diagnostics.Take(5)));
        Assert.True(disassembly.Instructions > 2000, $"{disassembly.Instructions} instrucciones");
        Assert.Equal(disassembly.Start, again.Start);
        Assert.Equal(memory[disassembly.Start..disassembly.End], again.Flatten());
    }
}

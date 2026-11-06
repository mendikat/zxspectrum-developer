using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Snapshots;

namespace ZxSpectrum.Core.Tests;

public class SnapshotTests
{
    private static readonly Lazy<MachineSnapshot> Booted = new(() =>
    {
        var zx = new Spectrum48();
        zx.Boot();
        return zx.SaveSnapshot();
    });

    private static Spectrum48 WithProgram(string source)
    {
        var compilation = BasicCompiler.Analyze(source);
        Assert.False(compilation.HasErrors, string.Join("\n", compilation.Diagnostics));
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value);
        zx.LoadBasicProgram(compilation.ToProgramBytes());
        return zx;
    }

    [Theory]
    [InlineData(0.0)]
    [InlineData(1.0)]
    [InlineData(-1.0)]
    [InlineData(65535.0)]
    [InlineData(-65535.0)]
    [InlineData(0.5)]
    [InlineData(3.14159265)]
    [InlineData(-1e-5)]
    [InlineData(1e30)]
    public void SpectrumNumber_DecodeIsInverseOfEncode(double value) =>
        Assert.Equal(value, SpectrumNumber.Decode(SpectrumNumber.Encode(value)), Math.Abs(value) * 1e-9 + 1e-38);

    public static TheoryData<string> Programs =>
    [
        "10 PRINT \"HOLA\"",
        "10 FOR i=1 TO 10 STEP 2: PRINT AT i,0; INK 2;\"*\": NEXT i",
        "10 IF a$<>\"\" AND x>=1 OR NOT y THEN GO TO 100\n100 STOP",
        "10 PRINT SIN PI/2, LEN a$, CODE \"A\", CHR$ 65, STR$ 3.5, VAL \"2+2\"",
        "10 PRINT a$(2 TO 3), b$( TO 2), \"abc\"(2), m(1,2)",
        "10 DEF FN f(x,y)=x*y: DEF FN s$(a$)=a$+a$: PRINT FN f(2,3), FN s$(\"x\")",
        "10 INPUT \"Nombre: \";n$, (\"Edad\"); e: INPUT LINE l$",
        "10 PLOT 0,0: DRAW INK 2;100,50: DRAW 10,10,PI: CIRCLE 128,88,40",
        "10 SAVE \"prog\" LINE 10: LOAD \"\" CODE 32768,100: LOAD \"pic\" SCREEN$",
        "10 REM \\:: ma\\{200}quina \\a \\\\ \"comillas\"",
        "10 LET a=BIN 10101010 + -2^2: LET b=1.5E-3: LET c=.25",
        "10 PRINT \"\\a\\b\\::\\.'\\*£\"\"\"",
        "10 PRINT INKEY$: PRINT POINT (1,1), ATTR (0,0), SCREEN$ (0,0)",
        "0 REM linea cero\n10 RANDOMIZE USR 32768: POKE 23609,100",
        "10 LET total=1: LET tony=total*2",
        "10 PRINT -1: PRINT RND*10: GO SUB 20\n20 RETURN",
    ];

    [Theory]
    [MemberData(nameof(Programs))]
    public void Detokenize_RoundTripsToTheSameBytes(string source)
    {
        var original = BasicCompiler.Analyze(source).ToProgramBytes();
        var zx = WithProgram(source);

        var result = BasicDetokenizer.Detokenize(zx.Memory);
        var again = BasicCompiler.Analyze(result.Source);

        Assert.False(again.HasErrors, result.Source + "\n" + string.Join("\n", again.Diagnostics));
        Assert.Equal(original, again.ToProgramBytes());
        Assert.DoesNotContain(result.Notes, n => !n.Contains("línea 0"));
    }

    [Fact]
    public void Detokenize_ProducesReadableListing()
    {
        var zx = WithProgram("10 for i=1to 5:print at i,0;\"x\";tab 3;i:next i\n20 if inkey$=\"q\" then go to 10");
        var source = BasicDetokenizer.Detokenize(zx.Memory).Source;
        Assert.Equal("10 FOR i=1 TO 5: PRINT AT i,0;\"x\"; TAB 3;i: NEXT i\n20 IF INKEY$=\"q\" THEN GO TO 10\n", source);
    }

    [Fact]
    public void Detokenize_RevealsHiddenNumbers()
    {
        var zx = WithProgram("10 RANDOMIZE USR 0");
        int prog = zx.ReadWord(SystemVariables.Prog);
        int marker = Array.IndexOf(zx.Memory, (byte)0x0E, prog);
        SpectrumNumber.Encode(23760).CopyTo(zx.Memory, marker + 1);

        var result = BasicDetokenizer.Detokenize(zx.Memory);

        Assert.Equal("10 RANDOMIZE USR 23760\n", result.Source);
        Assert.Contains(result.Notes, n => n.Contains("oculto"));
    }

    [Fact]
    public void Z80_WriteThenRead_KeepsMemoryAndRegisters()
    {
        var zx = WithProgram("10 PRINT \"HOLA\": GO TO 10");
        zx.TypeRun();
        for (int i = 0; i < 30; i++) zx.RunFrame();
        var state = zx.SaveSnapshot();

        var loaded = Z80Snapshot.Read(Z80Snapshot.Write(state));

        Assert.Equal(".z80 v3", loaded.Format);
        Assert.False(loaded.Is128K);
        Assert.Equal(state.Memory, loaded.Memory);
        Assert.Equal(state with { Memory = loaded.State.Memory, Halted = false }, loaded.State with { Halted = false });
        Assert.Equal("10 PRINT \"HOLA\": GO TO 10\n", BasicDetokenizer.Detokenize(loaded.Memory).Source);
    }

    [Fact]
    public void Z80_ReadsVersion1Compressed()
    {
        var zx = WithProgram("10 BEEP 1,0");
        var state = zx.SaveSnapshot();

        var header = new byte[30];
        header[0] = (byte)(state.AF >> 8);
        header[6] = (byte)state.PC;
        header[7] = (byte)(state.PC >> 8);
        header[8] = (byte)state.SP;
        header[9] = (byte)(state.SP >> 8);
        header[12] = 0x20 | (2 << 1); // compressed, border red
        header[29] = 1;
        var data = header
            .Concat(Z80Snapshot.Compress(state.Memory.AsSpan(0x4000, 0xC000)))
            .Concat(new byte[] { 0x00, 0xED, 0xED, 0x00 })
            .ToArray();

        var loaded = Z80Snapshot.Read(data);

        Assert.Equal(".z80 v1", loaded.Format);
        Assert.Equal(state.Memory, loaded.Memory);
        Assert.Equal(state.PC, loaded.State.PC);
        Assert.Equal(2, loaded.State.BorderColor);
    }

    [Fact]
    public void Compress_HandlesEdgeCasesOfTheEncoding()
    {
        byte[] data = [0xED, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xED, 0xED, 1, 2, 2, 2, 2, 2, 0xED];
        var packed = Z80Snapshot.Compress(data);
        Assert.Equal(data, Z80Snapshot.Decompress(packed, 0, packed.Length, 1000));
    }

    [Fact]
    public void Sna_WriteThenRead_KeepsState()
    {
        var zx = WithProgram("10 PRINT 1");
        var state = zx.SaveSnapshot();

        var loaded = SnaSnapshot.Read(SnaSnapshot.Write(state));

        Assert.Equal(state.PC, loaded.State.PC);
        Assert.Equal(state.SP, loaded.State.SP);
        // .sna stores PC on the stack, overwriting the two bytes below SP.
        state.Memory[(ushort)(state.SP - 1)] = loaded.Memory[(ushort)(state.SP - 1)];
        state.Memory[(ushort)(state.SP - 2)] = loaded.Memory[(ushort)(state.SP - 2)];
        Assert.Equal(state.Memory, loaded.Memory);
    }

    [Fact]
    public void ResumedSnapshot_KeepsRunning()
    {
        var zx = WithProgram("10 PRINT \"ABC\"");
        var image = Z80Snapshot.Write(zx.SaveSnapshot());

        var other = new Spectrum48();
        other.RestoreSnapshot(Z80Snapshot.Read(image).State);
        other.TypeRun();
        for (int i = 0; i < 60; i++) other.RunFrame();

        Assert.Equal("ABC", ScreenText.Read(other.Memory)[0]);
    }

    [Fact]
    public void SnapshotMemory_ProvidesMachineCodeAndLoadCode()
    {
        // A snapshot whose RAMTOP is 39999, with data above it and a code block below it.
        var image = (byte[])Booted.Value.Memory.Clone();
        image[SystemVariables.RamTop] = 39999 & 0xFF;
        image[SystemVariables.RamTop + 1] = 39999 >> 8;
        image[40000] = 123;
        image[30000] = 7; image[30001] = 8; image[30002] = 9;

        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value);
        Assert.Equal(39999, zx.AttachSnapshotMemory(image));
        zx.TapeSource = image;

        var program = BasicCompiler.Analyze("10 LOAD \"\" CODE 30000,3: PRINT PEEK 40000;\" \";PEEK 30001").ToProgramBytes();
        zx.LoadBasicProgram(program);
        zx.TypeRun();
        for (int i = 0; i < 100; i++) zx.RunFrame();

        var screen = ScreenText.Read(zx.Memory);
        Assert.Contains(screen, l => l == "123 8");
        Assert.Contains(screen, l => l.StartsWith("0 OK"));
    }
}

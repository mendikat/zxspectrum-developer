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
    public void Szx_WriteThenRead_KeepsMemoryAndRegisters()
    {
        var zx = WithProgram("10 PRINT \"HOLA\": GO TO 10");
        zx.TypeRun();
        for (int i = 0; i < 30; i++) zx.RunFrame();
        var state = zx.SaveSnapshot() with { BorderColor = 3 };

        var data = SzxSnapshot.Write(state);
        var loaded = SnapshotFile.Load(data, ".SZX");

        Assert.Equal("ZXST", System.Text.Encoding.ASCII.GetString(data, 0, 4));
        Assert.True(data.Length < 0xC000, "The RAM pages should be compressed");
        Assert.Equal(".szx v1.4", loaded.Format);
        Assert.Equal("48K", loaded.Hardware);
        Assert.False(loaded.Is128K);
        Assert.Equal(state.Memory, loaded.Memory);
        Assert.Equal(state with { Memory = loaded.State.Memory }, loaded.State);
        Assert.Equal("10 PRINT \"HOLA\": GO TO 10\n", BasicDetokenizer.Detokenize(loaded.Memory).Source);
    }

    /// <summary>A .szx block: id, 32-bit length and data.</summary>
    private static IEnumerable<byte> SzxBlock(string id, byte[] data) =>
        System.Text.Encoding.ASCII.GetBytes(id).Concat(BitConverter.GetBytes((uint)data.Length)).Concat(data);

    private static byte[] SzxPage(int page, byte[] memory, int address) =>
        [0, 0, (byte)page, .. memory.AsSpan(address, 0x4000)]; // uncompressed

    [Fact]
    public void Szx_ReadsUncompressedPagesAndSkipsUnknownBlocks()
    {
        // As another emulator could save it: version 1.3 registers (no MEMPTR), blocks we do not use,
        // and uncompressed pages in any order.
        var state = WithProgram("10 BEEP 1,0").SaveSnapshot();
        var regs = new byte[35];
        regs[22] = (byte)state.PC; regs[23] = (byte)(state.PC >> 8);
        regs[20] = (byte)state.SP; regs[21] = (byte)(state.SP >> 8);
        regs[26] = regs[27] = 1;
        regs[28] = 1;
        byte[] data =
        [
            .. "ZXST"u8, 1, 3, 1, 0,
            .. SzxBlock("CRTR", new byte[36]),
            .. SzxBlock("KEYB", new byte[5]),
            .. SzxBlock("RAMP", SzxPage(0, state.Memory, 0xC000)),
            .. SzxBlock("Z80R", regs),
            .. SzxBlock("SPCR", [2, 0, 0, 2, 0, 0, 0, 0]),
            .. SzxBlock("RAMP", SzxPage(5, state.Memory, 0x4000)),
            .. SzxBlock("RAMP", SzxPage(2, state.Memory, 0x8000)),
        ];

        var loaded = SzxSnapshot.Read(data);

        Assert.Equal(".szx v1.3", loaded.Format);
        Assert.Equal(state.Memory, loaded.Memory);
        Assert.Equal(state.PC, loaded.State.PC);
        Assert.Equal(state.SP, loaded.State.SP);
        Assert.True(loaded.State.IFF1);
        Assert.Equal(1, loaded.State.InterruptMode);
        Assert.Equal(2, loaded.State.BorderColor);
    }

    [Fact]
    public void Szx_128K_ShowsThePagedBankAndCannotBeResumed()
    {
        var memory = new byte[0x10000];
        memory[0xC000] = 7; // marks the page placed at 0xC000
        var regs = new byte[37];
        byte[] data =
        [
            .. "ZXST"u8, 1, 4, 2 /* 128K */, 0,
            .. SzxBlock("Z80R", regs),
            .. SzxBlock("SPCR", [0, 3 /* bank 3 paged in */, 0, 0, 0, 0, 0, 0]),
            .. SzxBlock("RAMP", SzxPage(5, memory, 0x4000)),
            .. SzxBlock("RAMP", SzxPage(2, memory, 0x4000)),
            .. SzxBlock("RAMP", SzxPage(0, memory, 0x4000)),
            .. SzxBlock("RAMP", SzxPage(3, memory, 0xC000)),
        ];

        var loaded = SzxSnapshot.Read(data);

        Assert.True(loaded.Is128K);
        Assert.Equal("128K", loaded.Hardware);
        Assert.Equal(7, loaded.Memory[0xC000]);
    }

    [Theory]
    [InlineData(new byte[] { (byte)'Z', (byte)'X', (byte)'S', (byte)'X', 1, 4, 1, 0 })] // bad signature
    [InlineData(new byte[] { (byte)'Z', (byte)'X', (byte)'S', (byte)'T', 1, 4, 1, 0 })] // no Z80R block
    [InlineData(new byte[] { (byte)'Z', (byte)'X', (byte)'S', (byte)'T', 1, 4, 1, 0, (byte)'Z', (byte)'8', (byte)'0', (byte)'R', 37, 0, 0, 0, 1 })] // truncated
    public void Szx_RejectsDamagedFiles(byte[] data) =>
        Assert.Throws<InvalidDataException>(() => SzxSnapshot.Read(data));

    [Fact]
    public void Szx_ResumedSnapshot_KeepsRunning()
    {
        var zx = WithProgram("10 PRINT \"ABC\"");
        var other = new Spectrum48();
        other.RestoreSnapshot(SzxSnapshot.Read(SzxSnapshot.Write(zx.SaveSnapshot())).State);
        other.TypeRun();
        for (int i = 0; i < 60; i++) other.RunFrame();

        Assert.Equal("ABC", ScreenText.Read(other.Memory)[0]);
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

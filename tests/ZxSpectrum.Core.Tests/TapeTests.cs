using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Tapes;

namespace ZxSpectrum.Core.Tests;

public class TapeTests
{
    private static readonly Lazy<MachineSnapshot> Booted = new(() =>
    {
        var zx = new Spectrum48();
        zx.Boot();
        return zx.SaveSnapshot();
    });

    private const string Loader = "10 LOAD \"\" CODE : PRINT PEEK 40000;\" \";PEEK 40002";

    private static byte[] WithChecksum(byte flag, byte[] contents)
    {
        var block = new byte[contents.Length + 2];
        block[0] = flag;
        contents.CopyTo(block, 1);
        byte parity = 0;
        for (int i = 0; i < block.Length - 1; i++) parity ^= block[i];
        block[^1] = parity;
        return block;
    }

    private static byte[] Header(byte type, string name, int length, int param1, int param2)
    {
        var header = new byte[17];
        header[0] = type;
        for (int i = 0; i < 10; i++) header[1 + i] = (byte)(i < name.Length ? name[i] : ' ');
        header[11] = (byte)length; header[12] = (byte)(length >> 8);
        header[13] = (byte)param1; header[14] = (byte)(param1 >> 8);
        header[15] = (byte)param2; header[16] = (byte)(param2 >> 8);
        return WithChecksum(0x00, header);
    }

    /// <summary>The four blocks of a tape: a BASIC loader that autostarts and the code it loads.</summary>
    private static List<byte[]> TapeBlocks()
    {
        var program = BasicCompiler.Analyze(Loader).ToProgramBytes();
        byte[] code = [11, 22, 33];
        return
        [
            Header(0, "loader", program.Length, 10, program.Length),
            WithChecksum(0xFF, program),
            Header(3, "code", code.Length, 40000, 32768),
            WithChecksum(0xFF, code),
        ];
    }

    private static byte[] Tap(List<byte[]> blocks)
    {
        var file = new List<byte>();
        foreach (var block in blocks)
        {
            file.Add((byte)block.Length);
            file.Add((byte)(block.Length >> 8));
            file.AddRange(block);
        }
        return file.ToArray();
    }

    private static List<byte> TzxHeader() => [.. "ZXTape!"u8, 0x1A, 1, 20];

    private static void Word(List<byte> file, int value)
    {
        file.Add((byte)value);
        file.Add((byte)(value >> 8));
    }

    private static string[] LoadAndRun(TapeFile tape, int maxFrames, bool realLoading = false) =>
        LoadAndRun(tape, maxFrames, realLoading, out _, out _);

    private static string[] LoadAndRun(TapeFile tape, int maxFrames, bool realLoading, out int stripedFrames, out bool tapeHeard)
    {
        stripedFrames = 0;
        tapeHeard = false;
        var zx = new Spectrum48 { RealTapeLoading = realLoading };
        zx.RestoreSnapshot(Booted.Value);
        zx.Tape = new TapePlayer(tape);
        zx.TypeLoad();
        string[] screen = [];
        for (int i = 0; i < maxFrames; i++)
        {
            zx.RunFrame();
            if (zx.LastFrameBorder.Changes.Length > 10) stripedFrames++;
            if (zx.IsTapeLoading && zx.Beeper.Samples.Any(s => Math.Abs((int)s) > 500)) tapeHeard = true;
            if (i % 50 != 0 || zx.Injector.IsBusy) continue;
            screen = ScreenText.Read(zx.Memory);
            if (screen.Any(l => l.StartsWith("0 OK"))) break;
        }
        return screen;
    }

    [Fact]
    public void Tap_LoadsThroughTheRomInstantly()
    {
        var tape = TapeFile.Load(Tap(TapeBlocks()), ".tap");
        Assert.Equal(4, tape.Blocks.Count);
        Assert.True(tape.IsRomOnly);
        Assert.Equal("Program: loader     LINE 10", tape.Blocks[0].Description);

        var screen = LoadAndRun(tape, 300);
        Assert.Contains(screen, l => l == "11 33");
        Assert.Contains(screen, l => l.StartsWith("0 OK"));
    }

    [Fact]
    public void Tap_LoadsInRealTimeWithBorderStripesAndSound()
    {
        var tape = TapeFile.Load(Tap(TapeBlocks()), ".tap");

        var screen = LoadAndRun(tape, 50 * 60, realLoading: true, out int stripedFrames, out bool tapeHeard);

        Assert.Contains(screen, l => l == "11 33");
        Assert.Contains(screen, l => l.StartsWith("0 OK"));
        Assert.True(stripedFrames > 100, $"Only {stripedFrames} frames with border stripes");
        Assert.True(tapeHeard, "The tape signal was not mixed into the sound");
    }

    [Fact]
    public void BorderStripes_FollowTheBeam()
    {
        // A change half way through the frame paints the top of the picture with the old colour
        // and the bottom with the new one.
        var memory = new byte[0x10000];
        var pixels = new int[ScreenRenderer.Width * ScreenRenderer.Height];
        int middle = ScreenRenderer.TStateAt(0, ScreenRenderer.Height / 2);
        ScreenRenderer.Render(memory, new BorderTimeline(2, [(middle, 6)]), false, pixels);

        Assert.Equal(ScreenRenderer.Palette[2], pixels[0]);
        Assert.Equal(ScreenRenderer.Palette[6], pixels[^1]);
        Assert.Equal(ScreenRenderer.Palette[2], pixels[(ScreenRenderer.Height / 2 - 1) * ScreenRenderer.Width]);
        Assert.Equal(ScreenRenderer.Palette[6], pixels[(ScreenRenderer.Height / 2) * ScreenRenderer.Width + 1]);
    }

    [Fact]
    public void Tap_FirstProgramGoesToTheEditor()
    {
        var tape = TapeFile.Load(Tap(TapeBlocks()), ".tap");
        var program = tape.FirstProgram();
        Assert.NotNull(program);
        Assert.Equal("loader", program.Name);
        Assert.Equal(10, program.AutoStartLine);
        Assert.Equal(2, program.NextBlock);

        var listing = TapeFile.Detokenize(program.Program);
        Assert.Equal(1, listing.LineCount);
        Assert.Equal(BasicCompiler.Analyze(Loader).ToProgramBytes(), BasicCompiler.Analyze(listing.Source).ToProgramBytes());
    }

    [Fact]
    public void Tap_RunningTheEditedLoaderStillFindsItsCode()
    {
        // What F5 does: the BASIC comes from the editor and the tape waits after the program block.
        var tape = TapeFile.Load(Tap(TapeBlocks()), ".tap");
        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value);
        zx.Tape = new TapePlayer(tape, tape.FirstProgram()!.NextBlock);
        zx.LoadBasicProgram(BasicCompiler.Analyze("10 LOAD \"\" CODE : PRINT PEEK 40001").ToProgramBytes());
        zx.TypeRun();
        for (int i = 0; i < 100; i++) zx.RunFrame();

        Assert.Contains(ScreenText.Read(zx.Memory), l => l == "22");
    }

    /// <summary>A tape with two programs: the loader with its code, and a second program on its own.</summary>
    private static List<byte[]> TwoProgramBlocks()
    {
        var blocks = TapeBlocks();
        var second = BasicCompiler.Analyze("10 PRINT \"SEGUNDO\"").ToProgramBytes();
        blocks.Add(Header(0, "segundo", second.Length, 10, second.Length));
        blocks.Add(WithChecksum(0xFF, second));
        blocks.Add(WithChecksum(0xFF, new byte[6912])); // a screen saved without header
        return blocks;
    }

    [Fact]
    public void Catalog_ListsFilesWithTheBlockWhereTheyStart()
    {
        var tape = TapeFile.Load(Tap(TwoProgramBlocks()), ".tap");
        var catalog = tape.Catalog();

        Assert.Equal(
            [(0, "loader", TapeEntryType.Program), (2, "code", TapeEntryType.Code), (4, "segundo", TapeEntryType.Program), (6, "", TapeEntryType.Headerless)],
            catalog.Select(e => (e.Block, e.Name, e.Type)));
        Assert.Equal([3, 6912], catalog.Where(e => e.Type != TapeEntryType.Program).Select(e => e.Size));
        Assert.Equal("LINE 10", catalog[0].Info);
        Assert.Equal("CODE 40000", catalog[1].Info);
        Assert.All(catalog, e => Assert.Equal(1350, e.Baud));
    }

    [Fact]
    public void Catalog_TzxTextsDescribeTheNextFile()
    {
        var file = TzxHeader();
        file.Add(0x30); file.Add(6); file.AddRange("SIDE A"u8);
        foreach (var block in TapeBlocks())
        {
            file.Add(0x10); Word(file, 1000); Word(file, block.Length); file.AddRange(block);
        }
        var catalog = TapeFile.Load(file.ToArray(), ".tzx").Catalog();

        Assert.Equal(2, catalog.Count);
        Assert.Equal("SIDE A · LINE 10", catalog[0].Info);
        Assert.Equal(1, catalog[0].Block);
    }

    [Fact]
    public void TapeHead_LoadsTheProgramChosenInTheCatalog()
    {
        var tape = TapeFile.Load(Tap(TwoProgramBlocks()), ".tap");
        int start = tape.Catalog().Single(e => e.Name == "segundo").Block;
        Assert.Equal("segundo", tape.FirstProgram(start)!.Name);
        Assert.Equal("loader", tape.FirstProgram()!.Name);
        Assert.Equal("segundo", tape.FirstProgram(2)!.Name); // from the code block onwards

        var zx = new Spectrum48();
        zx.RestoreSnapshot(Booted.Value);
        zx.Tape = new TapePlayer(tape, start);
        zx.TypeLoad();
        for (int i = 0; i < 200; i++) zx.RunFrame();

        Assert.Contains(ScreenText.Read(zx.Memory), l => l == "SEGUNDO");
    }

    [Fact]
    public void Tap_DamagedBlockGivesTapeLoadingError()
    {
        var blocks = TapeBlocks();
        blocks[3][^1] ^= 0x55;
        var screen = LoadAndRun(TapeFile.Load(Tap(blocks), ".tap"), 300);
        Assert.Contains(screen, l => l.StartsWith("R Tape loading error"));
    }

    [Fact]
    public void Tzx_StandardBlocksAndInfoBlocks()
    {
        var file = TzxHeader();
        file.Add(0x30); file.Add(4); file.AddRange("Hola"u8);            // text description
        file.Add(0x32); Word(file, 3); file.AddRange([1, 0, 0]);         // archive info
        foreach (var block in TapeBlocks())
        {
            file.Add(0x10); Word(file, 1000); Word(file, block.Length); file.AddRange(block);
        }
        file.Add(0x20); Word(file, 0);                                   // stop the tape

        var tape = TapeFile.Load(file.ToArray(), ".tzx");
        Assert.Equal(".tzx 1.20", tape.Format);
        Assert.Equal(7, tape.Blocks.Count);
        Assert.Equal(4, tape.SignalBlockCount);
        Assert.Equal(4, tape.FirstProgram()!.NextBlock);

        Assert.Contains(LoadAndRun(tape, 300), l => l == "11 33");
    }

    [Fact]
    public void Tzx_SignalIsReadByTheRomLoader()
    {
        // The same tape as tone + sync pulses + pure data: these are not ROM blocks, so nothing is
        // trapped and the ROM has to read every pulse from the EAR port.
        var file = TzxHeader();
        foreach (var block in TapeBlocks())
        {
            file.Add(0x12); Word(file, 2168); Word(file, block[0] == 0 ? 8063 : 3223);
            file.Add(0x13); file.Add(2); Word(file, 667); Word(file, 735);
            file.Add(0x14); Word(file, 855); Word(file, 1710); file.Add(8); Word(file, 1000);
            file.Add((byte)block.Length); file.Add((byte)(block.Length >> 8)); file.Add(0);
            file.AddRange(block);
        }

        var tape = TapeFile.Load(file.ToArray(), ".tzx");
        Assert.False(tape.IsRomOnly);
        Assert.Null(tape.FirstProgram());

        var screen = LoadAndRun(tape, 50 * 60);
        Assert.Contains(screen, l => l == "11 33");
        Assert.Contains(screen, l => l.StartsWith("0 OK"));
    }

    [Fact]
    public void Tzx_TurboBlockLoopsAndDirectRecordingProduceSignal()
    {
        var file = TzxHeader();
        file.Add(0x24); Word(file, 3);                                   // loop 3 times
        file.Add(0x12); Word(file, 1000); Word(file, 2);                 //   tone: 2 pulses
        file.Add(0x25);
        file.Add(0x15); Word(file, 100); Word(file, 0); file.Add(4);     // direct recording, 12 samples
        file.Add(2); file.Add(0); file.Add(0); file.AddRange([0b1111_0000, 0b1100_0000]);
        file.Add(0x11);                                                  // turbo block: 1 byte, 10 pilot pulses
        foreach (int value in new[] { 2000, 600, 700, 500, 1000, 10 }) Word(file, value);
        file.Add(8); Word(file, 0); file.AddRange([1, 0, 0, 0b1000_0001]);

        var tape = TapeFile.Load(file.ToArray(), ".tzx");
        var pulses = tape.Signal().ToList();

        Assert.Equal(6, pulses.Count(p => p.Length == 1000 && p.Block == 1));
        Assert.Equal([(400, TapeEdge.High), (400, TapeEdge.Low), (200, TapeEdge.High), (200, TapeEdge.Low)],
            pulses.Where(p => p.Block == 3).Select(p => (p.Length, p.Edge)));
        var turbo = pulses.Where(p => p.Block == 4).Select(p => p.Length).ToList();
        Assert.Equal(10 + 2 + 16, turbo.Count);
        Assert.Equal([600, 700, 1000, 1000, 500, 500], turbo.Skip(10).Take(6));
        Assert.Equal([1000, 1000], turbo.TakeLast(2));
    }

    [Theory]
    [InlineData(".tap", new byte[] { 5, 0, 1, 2 })]
    [InlineData(".tzx", new byte[] { 1, 2, 3 })]
    [InlineData(".tzx", new byte[] { (byte)'Z', (byte)'X', (byte)'T', (byte)'a', (byte)'p', (byte)'e', (byte)'!', 0x1A, 1, 20, 0x10, 0, 0, 9, 0 })]
    public void DamagedFilesAreRejected(string extension, byte[] data) =>
        Assert.Throws<InvalidDataException>(() => TapeFile.Load(data, extension));
}

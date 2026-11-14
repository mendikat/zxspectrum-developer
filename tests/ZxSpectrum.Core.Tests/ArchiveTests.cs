using System.IO.Compression;
using System.Text;
using ZxSpectrum.Core.Archives;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Snapshots;

namespace ZxSpectrum.Core.Tests;

public class ArchiveTests
{
    private static MemoryStream Zip(params (string Name, byte[] Data)[] files)
    {
        var stream = new MemoryStream();
        using (var zip = new ZipArchive(stream, ZipArchiveMode.Create, leaveOpen: true))
        {
            foreach (var (name, data) in files)
            {
                using var entry = zip.CreateEntry(name).Open();
                entry.Write(data);
            }
        }
        stream.Position = 0;
        return stream;
    }

    private static byte[] BootedSna()
    {
        var zx = new Spectrum48();
        zx.Boot();
        var state = zx.SaveSnapshot();
        var data = new byte[27 + 0xC000];
        // Registers do not matter here: only that the file has the size of a 48K .sna.
        Array.Copy(state.Memory, 0x4000, data, 27, 0xC000);
        return data;
    }

    [Fact]
    public void FindsProgramsScreenshotAndNotes()
    {
        var screen = new byte[SpectrumArchive.ScreenSize];
        screen[0x1800] = 0x38;
        using var stream = Zip(
            ("GAME.SNA", BootedSna()),
            ("INFO/GAME.TXT", Encoding.Latin1.GetBytes("  Un juego.\r\n")),
            ("SCRSHOT/GAME.SCR", screen),
            ("LEEME.DOC", [1, 2, 3]));

        var archive = SpectrumArchive.Read(stream);

        var program = Assert.Single(archive.Programs);
        Assert.Equal("GAME.SNA", program.FileName);
        Assert.Equal(".sna", program.Extension);
        Assert.False(program.IsTape);
        Assert.Equal(screen, archive.Screenshot);
        Assert.Equal("Un juego.", archive.Info);

        var snapshot = SnapshotFile.Load(program.Data, program.Extension);
        Assert.False(snapshot.Is128K);
    }

    [Fact]
    public void ListsSeveralProgramsInOrderAndIgnoresOtherScreens()
    {
        using var stream = Zip(
            ("SIDE B.TZX", [1]),
            ("SIDE A.TAP", [2]),
            ("game.z80", [3]),
            ("BAD.SCR", new byte[100]));

        var archive = SpectrumArchive.Read(stream);

        Assert.Equal(["game.z80", "SIDE A.TAP", "SIDE B.TZX"], archive.Programs.Select(p => p.Path));
        Assert.True(archive.Programs[1].IsTape);
        Assert.Null(archive.Screenshot);
        Assert.Null(archive.Info);
    }

    [Fact]
    public void RejectsFilesThatAreNotZips()
    {
        using var stream = new MemoryStream(Encoding.ASCII.GetBytes("no soy un zip"));
        Assert.Throws<InvalidDataException>(() => SpectrumArchive.Read(stream));
    }

    [Fact]
    public void RendersScreenshotAttributes()
    {
        var screen = new byte[SpectrumArchive.ScreenSize];
        screen[0] = 0x80;          // top-left pixel set
        screen[0x1800] = 0x42;     // BRIGHT, paper black, ink red
        var pixels = new int[ScreenRenderer.Width * ScreenRenderer.Height];

        SpectrumArchive.RenderScreen(screen, 1, pixels);

        int origin = ScreenRenderer.BorderY * ScreenRenderer.Width + ScreenRenderer.BorderX;
        Assert.Equal(ScreenRenderer.Palette[1], pixels[0]);          // blue border
        Assert.Equal(ScreenRenderer.Palette[10], pixels[origin]);    // bright red ink
        Assert.Equal(ScreenRenderer.Palette[8], pixels[origin + 1]); // black paper
    }
}

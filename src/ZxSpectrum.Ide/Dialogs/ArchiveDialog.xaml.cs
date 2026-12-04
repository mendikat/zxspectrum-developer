using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ZxSpectrum.Core.Archives;
using ZxSpectrum.Core.Machine;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Lists the snapshots and tapes of a .zip, with its screenshot and notes, and asks which one to load.</summary>
public partial class ArchiveDialog : Window
{
    public ArchiveDialog(SpectrumArchive archive, string fileName)
    {
        InitializeComponent();
        IntroText.Text = Loc.T($"{fileName} tiene {archive.Programs.Count} programas. Elige cuál cargar.", $"{fileName} has {archive.Programs.Count} programs. Choose which one to load.");
        ProgramList.ItemsSource = archive.Programs.Select(p => new Row(p)).ToList();
        ProgramList.SelectedIndex = 0;

        if (archive.Screenshot is { } screen) ScreenshotImage.Source = RenderScreenshot(screen);
        else ScreenshotImage.Visibility = Visibility.Collapsed;
        InfoText.Text = archive.Info ?? "";
        if (archive.Screenshot == null && archive.Info == null) PreviewPanel.Visibility = Visibility.Collapsed;
    }

    public ArchiveProgram? Program { get; private set; }

    /// <summary>Draws a .scr with a black border, at the size of the emulator's screen.</summary>
    public static BitmapSource RenderScreenshot(byte[] screen)
    {
        var pixels = new int[ScreenRenderer.Width * ScreenRenderer.Height];
        SpectrumArchive.RenderScreen(screen, 0, pixels);
        var bitmap = BitmapSource.Create(ScreenRenderer.Width, ScreenRenderer.Height, 96, 96, PixelFormats.Bgra32, null,
            pixels, ScreenRenderer.Width * 4);
        bitmap.Freeze();
        return bitmap;
    }

    private void ProgramList_MouseDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if ((e.OriginalSource as FrameworkElement)?.DataContext is Row) Accept();
    }

    private void Ok_Click(object sender, RoutedEventArgs e) => Accept();

    private void Accept()
    {
        if (ProgramList.SelectedItem is not Row row) return;
        Program = row.Program;
        DialogResult = true;
    }

    private sealed class Row(ArchiveProgram program)
    {
        public ArchiveProgram Program { get; } = program;
        public string Name => Program.Path;
        public string Size => Program.Data.Length.ToString("N0");
        public string Type => Program.IsTape ? Loc.T("Cinta", "Tape") : "Snapshot";
    }
}

using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Ide.Editor;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>What the UDG editor needs from the IDE.</summary>
public interface IUdgHost
{
    byte[] ReadUdgsFromSpectrum();
    byte[] DefaultUdgs();
    void ApplyUdgs(byte[] data, int firstIndex);

    /// <summary>A free line number for the generated subroutine.</summary>
    int SuggestStartLine();

    /// <summary>Adds the lines to the program (replacing existing ones if the user agrees). Returns a status message or null if cancelled.</summary>
    string? InsertCode(IReadOnlyList<GeneratedLine> lines, GeneratedLine? goSub);
}

public sealed class UdgItem(int index) : INotifyPropertyChanged
{
    private ImageSource? _image;

    public int Index { get; } = index;
    public string Letter => ((char)('A' + Index)).ToString();

    public ImageSource? Image
    {
        get => _image;
        set
        {
            _image = value;
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Image)));
        }
    }

    public event PropertyChangedEventHandler? PropertyChanged;
}

public partial class UdgEditorWindow : Window
{
    private static readonly Color Ink = Color.FromRgb(0, 0, 0);
    private static readonly Color Paper = Color.FromRgb(0xD7, 0xD7, 0xD7);

    private readonly IUdgHost _host;
    private readonly byte[] _udgs = new byte[Spectrum48.UdgBytes];
    private readonly ObservableCollection<UdgItem> _items = [];
    private readonly Stack<(int Index, byte[] Rows)> _undo = new();
    private int _current;
    private bool _loading;

    public UdgEditorWindow(IUdgHost host, byte[] initial)
    {
        _host = host;
        InitializeComponent();
        initial.AsSpan(0, Spectrum48.UdgBytes).CopyTo(_udgs);

        for (int i = 0; i < Spectrum48.UdgCount; i++)
        {
            _items.Add(new UdgItem(i));
            string label = $"{(char)('A' + i)}   (\\{(char)('a' + i)})";
            FirstCombo.Items.Add(label);
            LastCombo.Items.Add(label);
        }
        UdgList.ItemsSource = _items;

        Pixels.StrokeStarting += PushUndo;
        Pixels.PixelsChanged += () =>
        {
            Pixels.Rows.CopyTo(_udgs, _current * 8);
            RefreshCurrent();
        };

        _loading = true;
        StartLineBox.Text = host.SuggestStartLine().ToString();
        FirstCombo.SelectedIndex = 0;
        LastCombo.SelectedIndex = LastModifiedIndex();
        _loading = false;

        RefreshAll();
        UdgList.SelectedIndex = 0;
    }

    // ----- Selection & refresh -------------------------------------------------

    private void UdgList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (UdgList.SelectedItem is not UdgItem item) return;
        _current = item.Index;
        Pixels.Rows = _udgs[(_current * 8)..(_current * 8 + 8)];
        EditorTitle.Text = Loc.T($"UDG {item.Letter}   ·   en cadenas: \\{item.Letter.ToLowerInvariant()}   ·   dirección: USR \"{item.Letter.ToLowerInvariant()}\"", $"UDG {item.Letter}   ·   in strings: \\{item.Letter.ToLowerInvariant()}   ·   address: USR \"{item.Letter.ToLowerInvariant()}\"");
        RefreshCurrent();
    }

    private void RefreshAll()
    {
        for (int i = 0; i < Spectrum48.UdgCount; i++)
            _items[i].Image = SpectrumGlyphs.Render(_udgs.AsSpan(i * 8, 8), Ink, Paper);
        if (UdgList.SelectedItem != null) Pixels.Rows = _udgs[(_current * 8)..(_current * 8 + 8)];
        RefreshCurrent();
    }

    private void RefreshCurrent()
    {
        var rows = _udgs.AsSpan(_current * 8, 8);
        var image = SpectrumGlyphs.Render(rows, Ink, Paper);
        _items[_current].Image = image;
        Preview2.Source = image;
        Preview4.Source = image;
        PreviewTiled.Source = Tile(rows);

        var lines = new List<string>(8);
        foreach (byte b in rows) lines.Add($"BIN {Convert.ToString(b, 2).PadLeft(8, '0')}   {b,3}");
        RowBytes.ItemsSource = lines;

        UpdateCode();
    }

    private static BitmapSource Tile(ReadOnlySpan<byte> rows)
    {
        Span<byte> tiled = stackalloc byte[8];
        rows.CopyTo(tiled);
        var pixels = new int[16 * 16];
        for (int y = 0; y < 16; y++)
            for (int x = 0; x < 16; x++)
                pixels[y * 16 + x] = (tiled[y % 8] & (0x80 >> (x % 8))) != 0 ? unchecked((int)0xFF000000) : unchecked((int)0xFFD7D7D7);
        var bitmap = BitmapSource.Create(16, 16, 96, 96, PixelFormats.Bgra32, null, pixels, 16 * 4);
        bitmap.Freeze();
        return bitmap;
    }

    // ----- Tools ---------------------------------------------------------------

    private void PushUndo() => _undo.Push((_current, _udgs[(_current * 8)..(_current * 8 + 8)]));

    private void Transform(Func<byte[], byte[]> change)
    {
        PushUndo();
        var rows = change(_udgs[(_current * 8)..(_current * 8 + 8)]);
        rows.CopyTo(_udgs, _current * 8);
        Pixels.Rows = rows;
        RefreshCurrent();
    }

    private void Undo_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_undo.Count == 0) return;
        var (index, rows) = _undo.Pop();
        rows.CopyTo(_udgs, index * 8);
        if (index != _current) UdgList.SelectedIndex = index; // shows the restored UDG
        Pixels.Rows = rows;
        RefreshCurrent();
    }

    private void Clear_Click(object sender, RoutedEventArgs e) => Transform(_ => new byte[8]);

    private void Fill_Click(object sender, RoutedEventArgs e) => Transform(_ => [.. Enumerable.Repeat((byte)0xFF, 8)]);

    private void Invert_Click(object sender, RoutedEventArgs e) => Transform(r => [.. r.Select(b => (byte)~b)]);

    private void MirrorH_Click(object sender, RoutedEventArgs e) => Transform(r => [.. r.Select(ReverseBits)]);

    private void MirrorV_Click(object sender, RoutedEventArgs e) => Transform(r => [.. r.Reverse()]);

    private void ShiftLeft_Click(object sender, RoutedEventArgs e) => Transform(r => [.. r.Select(b => (byte)(b << 1))]);

    private void ShiftRight_Click(object sender, RoutedEventArgs e) => Transform(r => [.. r.Select(b => (byte)(b >> 1))]);

    private void ShiftUp_Click(object sender, RoutedEventArgs e) => Transform(r => [.. r.Skip(1), 0]);

    private void ShiftDown_Click(object sender, RoutedEventArgs e) => Transform(r => [0, .. r.Take(7)]);

    private void Rotate_Click(object sender, RoutedEventArgs e) => Transform(r =>
    {
        var result = new byte[8];
        for (int y = 0; y < 8; y++)
            for (int x = 0; x < 8; x++)
                if ((r[y] & (0x80 >> x)) != 0)
                    result[x] |= (byte)(0x80 >> (7 - y)); // clockwise: (x, y) -> (7 - y, x)
        return result;
    });

    private static byte ReverseBits(byte b)
    {
        int r = 0;
        for (int i = 0; i < 8; i++) if ((b & (1 << i)) != 0) r |= 0x80 >> i;
        return (byte)r;
    }

    private void LoadAll(byte[] data)
    {
        for (int i = 0; i < Spectrum48.UdgCount; i++) _undo.Push((i, _udgs[(i * 8)..(i * 8 + 8)]));
        data.AsSpan(0, Spectrum48.UdgBytes).CopyTo(_udgs);
        LastCombo.SelectedIndex = Math.Max(FirstCombo.SelectedIndex, LastModifiedIndex());
        RefreshAll();
    }

    /// <summary>Last UDG that differs from the default letters (0 if none), to propose the export range.</summary>
    private int LastModifiedIndex()
    {
        var defaults = _host.DefaultUdgs();
        for (int i = Spectrum48.UdgCount - 1; i > 0; i--)
            if (!_udgs.AsSpan(i * 8, 8).SequenceEqual(defaults.AsSpan(i * 8, 8))) return i;
        return 0;
    }

    private void ReadFromSpectrum_Click(object sender, RoutedEventArgs e)
    {
        LoadAll(_host.ReadUdgsFromSpectrum());
        ResultText.Text = Loc.T("UDG leídos de la memoria del Spectrum.", "UDGs read from the Spectrum memory.");
    }

    private void Defaults_Click(object sender, RoutedEventArgs e)
    {
        LoadAll(_host.DefaultUdgs());
        ResultText.Text = Loc.T("UDG restaurados a las letras A-U, como en un Spectrum recién encendido.", "UDGs reset to the letters A-U, as on a freshly switched-on Spectrum.");
    }

    // ----- Code generation -----------------------------------------------------

    private void Options_Changed(object sender, RoutedEventArgs e) => UpdateCode();

    private (IReadOnlyList<GeneratedLine> Lines, GeneratedLine? GoSub)? Generate(out string? error)
    {
        error = null;
        if (FirstCombo.SelectedIndex < 0 || LastCombo.SelectedIndex < 0) return null;
        int first = FirstCombo.SelectedIndex, last = LastCombo.SelectedIndex;
        if (last < first)
        {
            error = Loc.T("La letra final debe ser igual o posterior a la inicial.", "The last letter must be the same as or after the first one.");
            return null;
        }
        if (!int.TryParse(StartLineBox.Text, out int start) || start is < 1 or > 9999 ||
            !int.TryParse(StepBox.Text, out int step) || step is < 1 or > 1000)
        {
            error = Loc.T("Escribe una línea inicial (1-9999) y un paso (1-1000) válidos.", "Type a valid start line (1-9999) and step (1-1000).");
            return null;
        }

        bool subroutine = SubroutineRadio.IsChecked == true;
        try
        {
            var lines = UdgCode.Generate(_udgs, first, last, start, step,
                subroutine ? UdgCodeStyle.Subroutine : UdgCodeStyle.DataOnly, BinaryCheck.IsChecked == true);
            GeneratedLine? goSub = subroutine && GoSubCheck.IsChecked == true ? new GeneratedLine(1, $"GO SUB {start}") : null;
            return (lines, goSub);
        }
        catch (ArgumentOutOfRangeException ex)
        {
            error = ex.Message.Split(" (Parameter")[0];
            return null;
        }
    }

    private void UpdateCode()
    {
        if (_loading || CodePreview == null) return;
        GoSubCheck.IsEnabled = SubroutineRadio.IsChecked == true;
        var result = Generate(out string? error);
        if (result is not { } r)
        {
            CodePreview.Text = "";
            ResultText.Text = error ?? "";
            return;
        }
        var text = UdgCode.ToText(r.Lines);
        if (r.GoSub != null) text = r.GoSub + "\n...\n" + text;
        CodePreview.Text = text;
        ResultText.Text = SubroutineRadio.IsChecked == true
            ? Loc.T("La subrutina usa las variables q y w. Asegúrate de que el programa no llega a ella sin GO SUB (pon STOP antes).", "The subroutine uses the variables q and w. Make sure the program does not reach it without GO SUB (put STOP before it).")
            : "";
    }

    private void Copy_Click(object sender, RoutedEventArgs e)
    {
        if (Generate(out string? error) is not { } r)
        {
            ResultText.Text = error;
            return;
        }
        var lines = r.GoSub != null ? [r.GoSub, .. r.Lines] : r.Lines;
        Clipboard.SetText(UdgCode.ToText(lines));
        ResultText.Text = Loc.T("Código copiado al portapapeles.", "Code copied to the clipboard.");
    }

    private void Insert_Click(object sender, RoutedEventArgs e)
    {
        if (Generate(out string? error) is not { } r)
        {
            ResultText.Text = error;
            return;
        }
        string? message = _host.InsertCode(r.Lines, r.GoSub);
        if (message != null) ResultText.Text = message;
    }

    private void Apply_Click(object sender, RoutedEventArgs e)
    {
        _host.ApplyUdgs((byte[])_udgs.Clone(), 0);
        ResultText.Text = Loc.T("Los 21 UDG se han escrito en la memoria del Spectrum. Se verán al imprimirlos (PRINT \"\\a\"...).", "The 21 UDGs have been written to the Spectrum memory. They will show when printed (PRINT \"\\a\"...).");
    }
}

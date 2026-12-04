using System.Windows;
using System.Windows.Controls;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Asks for the first line number and the step of RENUM.</summary>
public partial class RenumberDialog : Window
{
    private readonly int _lineCount;

    public RenumberDialog(int lineCount)
    {
        _lineCount = lineCount;
        InitializeComponent();
        Loaded += (_, _) =>
        {
            StartBox.Focus();
            StartBox.SelectAll();
        };
        UpdatePreview();
    }

    public int Start { get; private set; } = 10;
    public int Step { get; private set; } = 10;

    private void Values_Changed(object sender, TextChangedEventArgs e) => UpdatePreview();

    private void UpdatePreview()
    {
        if (PreviewText == null) return;
        bool startOk = int.TryParse(StartBox.Text, out int start) && start is >= 1 and <= 9999;
        bool stepOk = int.TryParse(StepBox.Text, out int step) && step is >= 1 and <= 1000;
        if (!startOk || !stepOk)
        {
            PreviewText.Text = Loc.T("Escribe una línea inicial (1-9999) y un incremento (1-1000).", "Type a start line (1-9999) and a step (1-1000).");
            OkButton.IsEnabled = false;
            return;
        }
        int last = start + Math.Max(0, _lineCount - 1) * step;
        Start = start;
        Step = step;
        OkButton.IsEnabled = last <= 9999;
        PreviewText.Text = last <= 9999
            ? Loc.T($"{_lineCount} líneas: {start}, {start + step}, {start + 2 * step} … hasta la {last}.", $"{_lineCount} lines: {start}, {start + step}, {start + 2 * step} … up to {last}.")
            : Loc.T($"Con {_lineCount} líneas la última sería la {last}: el máximo es 9999. Usa un inicio o un incremento menor.", $"With {_lineCount} lines the last one would be {last}: the maximum is 9999. Use a lower start or a smaller step.");
    }

    private void Ok_Click(object sender, RoutedEventArgs e) => DialogResult = true;
}

using System.IO;
using System.Windows;
using Microsoft.Win32;
using ZxSpectrum.Core.Cheats;
using ZxSpectrum.Ide.Emulation;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Writes cheat POKEs (typed or from a .pok file) into the running Spectrum.</summary>
public partial class PokeDialog : Window
{
    // Kept between openings, so a cheat can be applied again after a reload without retyping it.
    private static string _typed = "";
    private static string? _pokName;
    private static List<Row> _rows = [];

    private readonly EmulatorHost _emulator;

    public PokeDialog(EmulatorHost emulator)
    {
        _emulator = emulator;
        InitializeComponent();
        TypedBox.Text = _typed;
        ShowTrainers();
        Closed += (_, _) => _typed = TypedBox.Text;
        Loaded += (_, _) => TypedBox.Focus();
    }

    private void ShowTrainers()
    {
        TrainerList.ItemsSource = _rows;
        NoPokText.Visibility = _rows.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        PokTitle.Text = _pokName is null ? Loc.T("Trucos de un fichero .pok", "Cheats from a .pok file") : Loc.T($"Trucos de {_pokName}", $"Cheats from {_pokName}");
    }

    private void LoadPok_Click(object sender, RoutedEventArgs e)
    {
        var dialog = new OpenFileDialog { Filter = Loc.T("Trucos (*.pok)|*.pok|Todos los archivos (*.*)|*.*", "Cheats (*.pok)|*.pok|All files (*.*)|*.*"), Title = Loc.T("Cargar trucos .pok", "Load .pok cheats") };
        if (dialog.ShowDialog(this) != true) return;
        try
        {
            var trainers = Pokes.ParsePokFile(File.ReadAllText(dialog.FileName));
            _rows = trainers.Select(t => new Row(t)).ToList();
            _pokName = Path.GetFileName(dialog.FileName);
            ShowTrainers();
            StatusText.Text = trainers.Count == 0
                ? Loc.T("El fichero no tiene ningún truco.", "The file has no cheats.")
                : Loc.T($"{trainers.Count} {(trainers.Count == 1 ? "truco" : "trucos")}. Marca los que quieras y pulsa Aplicar.", $"{trainers.Count} {(trainers.Count == 1 ? "cheat" : "cheats")}. Tick the ones you want and press Apply.");
        }
        catch (Exception ex) when (ex is IOException or FormatException or UnauthorizedAccessException)
        {
            StatusText.Text = Loc.T($"No se pudo leer el .pok: {ex.Message}", $"The .pok could not be read: {ex.Message}");
        }
    }

    private void Apply_Click(object sender, RoutedEventArgs e)
    {
        var pokes = Pokes.ParseTyped(TypedBox.Text, out var errors);
        int trainers = 0;
        foreach (var row in _rows.Where(r => r.IsChecked && r.Works48K))
        {
            int asked = 0;
            if (row.Trainer.AsksValue && !(int.TryParse(row.AskedValue, out asked) && asked is >= 0 and <= 255))
            {
                errors.Add(Loc.T($"«{row.Trainer.Name}» necesita un valor entre 0 y 255.", $"«{row.Trainer.Name}» needs a value between 0 and 255."));
                continue;
            }
            trainers++;
            foreach (var p in row.Trainer.Pokes.Where(p => p.Address is >= 16384 and <= 65535))
                pokes.Add((p.Address, (byte)(p.AsksValue ? asked : p.Value)));
        }

        if (errors.Count > 0)
        {
            StatusText.Text = Loc.T("No se ha aplicado nada:\n• ", "Nothing has been applied:\n• ") + string.Join("\n• ", errors);
            return;
        }
        if (pokes.Count == 0)
        {
            StatusText.Text = Loc.T("No hay ningún POKE que aplicar: escribe alguno o marca un truco.", "There are no POKEs to apply: type some or tick a cheat.");
            return;
        }
        _emulator.LoadMachineCode(pokes.Select(p => (p.Address, new[] { p.Value })));
        _typed = TypedBox.Text;
        StatusText.Text = Loc.T($"Aplicados {pokes.Count} POKEs", $"Applied {pokes.Count} POKEs") + (trainers > 0 ? Loc.T($" ({trainers} {(trainers == 1 ? "truco" : "trucos")} del .pok).", $" ({trainers} {(trainers == 1 ? "cheat" : "cheats")} from the .pok).") : ".");
    }

    private sealed class Row(Trainer trainer)
    {
        public Trainer Trainer { get; } = trainer;
        public bool IsChecked { get; set; }
        public string AskedValue { get; set; } = "";
        public bool Works48K => Trainer.Works48K;
        public string Label => Trainer.Works48K ? Trainer.Name : Trainer.Name + Loc.T("  (solo 128K)", "  (128K only)");
        public Visibility ValueVisibility => Trainer.AsksValue ? Visibility.Visible : Visibility.Collapsed;
    }
}

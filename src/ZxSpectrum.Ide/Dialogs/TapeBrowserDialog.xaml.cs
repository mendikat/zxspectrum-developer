using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using ZxSpectrum.Core.Tapes;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Lists what a tape holds and asks where to put the tape head before loading.</summary>
public partial class TapeBrowserDialog : Window
{
    private readonly TapeFile _tape;

    public TapeBrowserDialog(TapeFile tape, string fileName, int currentBlock)
    {
        _tape = tape;
        InitializeComponent();

        var rows = tape.Catalog().Select(e => new Row(e)).ToList();
        int programs = rows.Count(r => r.Entry.Type == TapeEntryType.Program);
        IntroText.Text = Loc.T($"{fileName} tiene {rows.Count} {(rows.Count == 1 ? "archivo" : "archivos")}", $"{fileName} has {rows.Count} {(rows.Count == 1 ? "file" : "files")}") +
                         (programs > 0 ? Loc.T($", {programs} de tipo Programa", $", {programs} of type Program") : "") +
                         Loc.T(". Elige dónde poner el cabezal: LOAD \"\" cargará el primer programa que encuentre a partir de ahí.", ". Choose where to put the tape head: LOAD \"\" will load the first program it finds from there.");
        EntryList.ItemsSource = rows;

        // Start on the entry the head is at (the last one that begins at or before it).
        var current = rows.LastOrDefault(r => r.Entry.Block <= currentBlock) ?? rows.FirstOrDefault();
        EntryList.SelectedItem = current;
        Loaded += (_, _) =>
        {
            if (current != null) EntryList.ScrollIntoView(current);
            (EntryList.ItemContainerGenerator.ContainerFromItem(current) as ListViewItem)?.Focus();
        };
    }

    /// <summary>Block where the tape head goes.</summary>
    public int Block { get; private set; }

    private void EntryList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        var row = EntryList.SelectedItem as Row;
        OkButton.IsEnabled = row != null;
        if (row == null)
        {
            SelectionText.Text = "";
            return;
        }
        var program = _tape.FirstProgram(row.Entry.Block);
        SelectionText.Text = program != null
            ? Loc.T($"Se cargará el programa «{program.Name}».", $"The program «{program.Name}» will be loaded.")
            : Loc.T("No hay ningún programa BASIC a partir de aquí: tendrás que cargarlo a mano (LOAD \"\" CODE…).", "There is no BASIC program from here on: you will have to load it by hand (LOAD \"\" CODE…).");
    }

    private void EntryList_MouseDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (EntryList.SelectedItem != null && (e.OriginalSource as FrameworkElement)?.DataContext is Row) Accept();
    }

    private void Ok_Click(object sender, RoutedEventArgs e) => Accept();

    private void Accept()
    {
        if (EntryList.SelectedItem is not Row row) return;
        Block = row.Entry.Block;
        DialogResult = true;
    }

    private sealed class Row(TapeEntry entry)
    {
        public TapeEntry Entry { get; } = entry;
        public string Name => Entry.Name;
        public string Size => Entry.Size.ToString();
        public string Baud => Entry.Baud?.ToString() ?? "";
        public string Info => Entry.Info;
        public FontWeight Weight => Entry.Type == TapeEntryType.Program ? FontWeights.SemiBold : FontWeights.Normal;

        public string Type => Entry.Type switch
        {
            TapeEntryType.Program => Loc.T("Programa", "Program"),
            TapeEntryType.NumberArray => Loc.T("Matriz numérica", "Number array"),
            TapeEntryType.CharacterArray => Loc.T("Matriz de caracteres", "Character array"),
            TapeEntryType.Code => Loc.T("Código", "Code"),
            TapeEntryType.Screen => Loc.T("Pantalla (SCREEN$)", "Screen (SCREEN$)"),
            TapeEntryType.Headerless => Loc.T("Datos sin cabecera", "Headerless data"),
            _ => Loc.T("Cargador propio", "Custom loader"),
        };
    }
}

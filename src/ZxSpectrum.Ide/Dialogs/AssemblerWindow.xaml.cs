using System.ComponentModel;
using System.IO;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Threading;
using ICSharpCode.AvalonEdit.Rendering;
using Microsoft.Win32;
using ZxSpectrum.Core.Asm;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Ide.Editor;
using ZxSpectrum.Ide.Emulation;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>What the assembler window needs from the IDE.</summary>
public interface IAsmHost
{
    EmulatorHost Emulator { get; }

    /// <summary>Adds lines to the BASIC program; returns a status message, or null if cancelled.</summary>
    string? InsertBasicCode(IReadOnlyList<GeneratedLine> lines, GeneratedLine? goSub);

    /// <summary>A free line number for the generated loader.</summary>
    int SuggestLoaderLine();

    void ShowTv();
}

public sealed record AsmProblem(string Row, string Message, int Line);

public sealed record SymbolItem(string Name, string Hex, string Decimal);

/// <summary>Z80 assembler: editor, listing, symbols, disassembler, CPU registers and BASIC loader.</summary>
public partial class AssemblerWindow : Window
{
    private static string FileFilter => Loc.T("Ensamblador Z80 (*.asm;*.z80s;*.s)|*.asm;*.z80s;*.s|Todos los archivos (*.*)|*.*", "Z80 assembler (*.asm;*.z80s;*.s)|*.asm;*.z80s;*.s|All files (*.*)|*.*");

    private const string Sample = """
        ; Ejemplo: borde rojo y pantalla de colores
                ORG 32768
        start:  LD A,2              ; 2 = rojo
                OUT (254),A         ; color del borde
                LD HL,$5800         ; atributos de la pantalla
                LD BC,768           ; 32 x 24 celdas
        fill:   LD (HL),%01010110   ; BRIGHT 1, PAPER 2, INK 6
                INC HL
                DEC BC
                LD A,B
                OR C
                JR NZ,fill
                RET                 ; vuelve al BASIC

        """;

    private readonly IAsmHost _host;
    private readonly SquiggleRenderer _squiggles = new();
    private readonly DispatcherTimer _checkTimer = new() { Interval = TimeSpan.FromMilliseconds(400) };
    private readonly DispatcherTimer _cpuTimer = new() { Interval = TimeSpan.FromMilliseconds(250) };
    private AsmResult? _result;
    private List<Z80Instruction> _disassembly = [];
    private string? _filePath;
    private string? _suggestedName; // name proposed when saving source that has no file yet (an example)
    private bool _dirty;

    public AssemblerWindow(IAsmHost host)
    {
        _host = host;
        InitializeComponent();

        Editor.Options.ConvertTabsToSpaces = false;
        Editor.Options.IndentationSize = 8;
        Editor.Options.HighlightCurrentLine = true;
        Editor.TextArea.TextView.LineTransformers.Add(new AsmColorizer());
        Editor.TextArea.TextView.BackgroundRenderers.Add(_squiggles);
        Editor.TextArea.TextView.CurrentLineBackground = Frozen(Color.FromRgb(0x2A, 0x2A, 0x32));
        Editor.TextArea.TextView.CurrentLineBorder = new Pen(Brushes.Transparent, 0);
        Editor.TextArea.SelectionBrush = Frozen(Color.FromArgb(0xB0, 0x26, 0x4F, 0x78));
        Editor.TextArea.SelectionForeground = null;
        Editor.TextArea.Caret.CaretBrush = Brushes.White;
        Editor.Text = Sample;
        Editor.TextChanged += (_, _) =>
        {
            SetDirty(true);
            _checkTimer.Stop();
            _checkTimer.Start();
        };
        Editor.TextArea.Caret.PositionChanged += (_, _) =>
            CaretText.Text = Loc.T($"Fila {Editor.TextArea.Caret.Line}, Col {Editor.TextArea.Caret.Column}", $"Row {Editor.TextArea.Caret.Line}, Col {Editor.TextArea.Caret.Column}");

        _checkTimer.Tick += (_, _) => { _checkTimer.Stop(); Assemble(); };
        _cpuTimer.Tick += (_, _) => RefreshCpu();
        LoaderLine.Text = host.SuggestLoaderLine().ToString();

        SetDirty(false);
        Assemble();
        Closing += Window_Closing;
        Closed += (_, _) => _cpuTimer.Stop();
        Loaded += (_, _) => Editor.Focus();
    }

    /// <summary>Opens the window on one of its tabs (used by the main menu).</summary>
    public void ShowTab(string name)
    {
        Tabs.SelectedItem = name switch
        {
            "disassembler" => DisassemblyTab,
            "cpu" => CpuTab,
            _ => Tabs.SelectedItem,
        };
        if (name == "disassembler" && _disassembly.Count == 0) Disassemble();
    }

    private static Brush Frozen(Color c)
    {
        var b = new SolidColorBrush(c);
        b.Freeze();
        return b;
    }

    private void Window_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        switch (e.Key)
        {
            case Key.F7: Assemble_Click(sender, e); e.Handled = true; break;
            case Key.F5: Run_Click(sender, e); e.Handled = true; break;
            case Key.F6: ShowTv_Click(sender, e); e.Handled = true; break;
            case Key.S when Keyboard.Modifiers == ModifierKeys.Control: Save(_filePath); e.Handled = true; break;
        }
    }

    // ----- Edit commands -------------------------------------------------------------

    private void Undo_Executed(object sender, ExecutedRoutedEventArgs e) => Editor.Undo();

    private void Redo_Executed(object sender, ExecutedRoutedEventArgs e) => Editor.Redo();

    private void Cut_Executed(object sender, ExecutedRoutedEventArgs e) => Editor.Cut();

    private void Copy_Executed(object sender, ExecutedRoutedEventArgs e) => Editor.Copy();

    private void Paste_Executed(object sender, ExecutedRoutedEventArgs e) => Editor.Paste();

    private void SelectAll_Executed(object sender, ExecutedRoutedEventArgs e) => Editor.SelectAll();

    private void Find_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        var findWindow = new FindReplaceWindow(Editor);
        findWindow.Owner = this;
        findWindow.Open(false);
    }

    private void Replace_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        var findWindow = new FindReplaceWindow(Editor);
        findWindow.Owner = this;
        findWindow.Open(true);
    }

    private void FindNext_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        var findWindow = new FindReplaceWindow(Editor);
        findWindow.Open(false);
        findWindow.FindNext(false);
    }

    private void FindPrevious_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        var findWindow = new FindReplaceWindow(Editor);
        findWindow.Open(false);
        findWindow.FindNext(true);
    }

    private void GoToStart_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        Editor.TextArea.Caret.Offset = 0;
        Editor.ScrollToHome();
        Editor.Focus();
    }

    private void GoToEnd_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        Editor.TextArea.Caret.Offset = Editor.Document.TextLength;
        Editor.ScrollToEnd();
        Editor.Focus();
    }

    // ----- Assembling --------------------------------------------------------------

    private AsmResult Assemble()
    {
        var result = Z80Assembler.Assemble(Editor.Text);
        _result = result;

        var document = Editor.Document;
        _squiggles.Squiggles = result.Diagnostics
            .Where(d => d.Line < document.LineCount)
            .Select(d =>
            {
                var line = document.GetLineByNumber(d.Line + 1);
                return new Squiggle(line.Offset, Math.Max(1, line.Length), d.IsError, d.Message);
            }).ToList();
        Editor.TextArea.TextView.InvalidateLayer(KnownLayer.Selection);

        ProblemList.ItemsSource = result.Diagnostics.Select(d => new AsmProblem((d.Line + 1).ToString(), d.Message, d.Line)).ToList();
        int errors = result.Diagnostics.Count(d => d.IsError);
        ProblemsHeader.Text = errors == 0
            ? Loc.T($"Problemas: ninguno ✓   ·   {result.ByteCount} bytes", $"Problems: none ✓   ·   {result.ByteCount} bytes") + (result.ByteCount > 0 ? Loc.T($" de {Hex(result.Start)} a {Hex(result.End - 1)}, entrada {Hex(result.EntryPoint)}", $" from {Hex(result.Start)} to {Hex(result.End - 1)}, entry {Hex(result.EntryPoint)}") : "")
            : Loc.T($"Problemas: {errors} {(errors == 1 ? "error" : "errores")}", $"Problems: {errors} {(errors == 1 ? "error" : "errors")}");

        ListingBox.Text = errors == 0 ? result.ListingText() : "";
        SymbolList.ItemsSource = result.Symbols.OrderBy(s => s.Value)
            .Select(s => new SymbolItem(s.Key, Hex(s.Value), s.Value.ToString())).ToList();
        UpdateLoader();
        return result;
    }

    private static string Hex(int value) => Z80Disassembler.Hex(value & 0xFFFF, 4);

    /// <summary>Assembles and reports; returns null (and shows why) if there is nothing to load.</summary>
    private AsmResult? AssembleForUse()
    {
        _checkTimer.Stop();
        var result = Assemble();
        if (result.HasErrors)
        {
            StatusText.Text = Loc.T("Hay errores: corrígelos antes de continuar.", "There are errors: fix them before going on.");
            GoToLine(result.Diagnostics.First(d => d.IsError).Line);
            return null;
        }
        if (result.ByteCount == 0)
        {
            StatusText.Text = Loc.T("El programa no genera ningún byte.", "The program generates no bytes.");
            return null;
        }
        if (result.Start < 0x4000)
        {
            StatusText.Text = Loc.T($"El código empieza en {Hex(result.Start)}, dentro de la ROM (0-16383): usa ORG 16384 o más (por ejemplo ORG 32768).", $"The code starts at {Hex(result.Start)}, inside the ROM (0-16383): use ORG 16384 or higher (for example ORG 32768).");
            return null;
        }
        return result;
    }

    private void Assemble_Click(object sender, RoutedEventArgs e)
    {
        _checkTimer.Stop();
        var result = Assemble();
        StatusText.Text = result.HasErrors
            ? Loc.T($"Ensamblado con {result.Diagnostics.Count(d => d.IsError)} errores.", $"Assembled with {result.Diagnostics.Count(d => d.IsError)} errors.")
            : Loc.T($"Ensamblado: {result.ByteCount} bytes de {Hex(result.Start)} a {Hex(result.End - 1)} ({result.Start}-{result.End - 1}). Entrada: {Hex(result.EntryPoint)} ({result.EntryPoint}).", $"Assembled: {result.ByteCount} bytes from {Hex(result.Start)} to {Hex(result.End - 1)} ({result.Start}-{result.End - 1}). Entry: {Hex(result.EntryPoint)} ({result.EntryPoint}).");
        if (result.HasErrors) GoToLine(result.Diagnostics.First(d => d.IsError).Line);
    }

    private void Run_Click(object sender, RoutedEventArgs e)
    {
        if (AssembleForUse() is not { } result) return;
        int ramTop = _host.Emulator.RunMachineCode(Blocks(result), result.Start, result.EntryPoint);
        StatusText.Text = Loc.T($"Ejecutando RANDOMIZE USR {result.EntryPoint} ({result.ByteCount} bytes en {result.Start}, RAMTOP {ramTop}). ", $"Running RANDOMIZE USR {result.EntryPoint} ({result.ByteCount} bytes at {result.Start}, RAMTOP {ramTop}). ") +
                          Loc.T("Si el código termina con RET, vuelve al BASIC con «0 OK».", "If the code ends with RET, it goes back to BASIC with «0 OK».");
        _host.ShowTv();
    }

    private void Load_Click(object sender, RoutedEventArgs e)
    {
        if (AssembleForUse() is not { } result) return;
        _host.Emulator.LoadMachineCode(Blocks(result));
        StatusText.Text = Loc.T($"{result.ByteCount} bytes escritos en la memoria del Spectrum ({result.Start}-{result.End - 1}). ", $"{result.ByteCount} bytes written to the Spectrum memory ({result.Start}-{result.End - 1}). ") +
                          Loc.T($"Ejecútalo desde BASIC con RANDOMIZE USR {result.EntryPoint}.", $"Run it from BASIC with RANDOMIZE USR {result.EntryPoint}.");
    }

    private static IEnumerable<(int, byte[])> Blocks(AsmResult result) => result.Segments.Select(s => (s.Address, s.Bytes));

    private void ShowTv_Click(object sender, RoutedEventArgs e) => _host.ShowTv();

    private void ProblemList_MouseDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (ProblemList.SelectedItem is AsmProblem p) GoToLine(p.Line);
    }

    private void GoToLine(int line)
    {
        if (line + 1 > Editor.Document.LineCount) return;
        var docLine = Editor.Document.GetLineByNumber(line + 1);
        Editor.Select(docLine.Offset, docLine.Length);
        Editor.ScrollToLine(line + 1);
        Editor.Focus();
    }

    // ----- Disassembler --------------------------------------------------------------

    private void Disassemble_Click(object sender, RoutedEventArgs e) => Disassemble();

    private void DisasmAddress_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Enter) return;
        Disassemble();
        e.Handled = true;
    }

    private void DisassembleNext_Click(object sender, RoutedEventArgs e)
    {
        if (_disassembly.Count == 0) { Disassemble(); return; }
        var last = _disassembly[^1];
        DisasmAddress.Text = Hex(last.Address + last.Length);
        Disassemble();
    }

    private void DisassembleFromPc_Click(object sender, RoutedEventArgs e)
    {
        DisasmAddress.Text = Hex(_host.Emulator.GetCpuState().PC);
        Disassemble();
    }

    private void Disassemble()
    {
        var symbols = _result?.Symbols;
        if (Z80Assembler.TryEvaluate(DisasmAddress.Text, symbols) is not { } address || address is < 0 or > 0xFFFF)
        {
            StatusText.Text = Loc.T($"Dirección no válida: «{DisasmAddress.Text}». Usa un número, $hex o una etiqueta.", $"Invalid address: «{DisasmAddress.Text}». Use a number, $hex or a label.");
            return;
        }
        if (!int.TryParse(DisasmCount.Text, out int count) || count is < 1 or > 2000) count = 64;

        byte[] memory = _host.Emulator.CopyMemory();
        _disassembly = Z80Disassembler.Disassemble(a => memory[a], (ushort)address, count);
        var labels = LabelsByAddress();

        var sb = new StringBuilder();
        foreach (var instruction in _disassembly)
        {
            if (labels.TryGetValue(instruction.Address, out var label)) sb.AppendLine(label + ":");
            string bytes = string.Join(" ", instruction.Bytes.Select(b => b.ToString("X2")));
            sb.Append(Hex(instruction.Address)).Append("  ").Append(bytes.PadRight(12)).Append("  ").AppendLine(instruction.Text);
        }
        DisasmBox.Text = sb.ToString();
        StatusText.Text = Loc.T($"Desensambladas {_disassembly.Count} instrucciones desde {Hex(address)} ({address}).", $"Disassembled {_disassembly.Count} instructions from {Hex(address)} ({address}).");
    }

    private Dictionary<int, string> LabelsByAddress()
    {
        var labels = new Dictionary<int, string>();
        if (_result != null)
            foreach (var (name, value) in _result.Symbols)
                labels.TryAdd(value, name);
        return labels;
    }

    private void DisassemblyToEditor_Click(object sender, RoutedEventArgs e)
    {
        if (_disassembly.Count == 0) Disassemble();
        if (_disassembly.Count == 0) return;
        var labels = LabelsByAddress();
        var sb = new StringBuilder();
        sb.AppendLine().AppendLine(Loc.T($"; Desensamblado de {Hex(_disassembly[0].Address)} ({_disassembly.Count} instrucciones)", $"; Disassembly from {Hex(_disassembly[0].Address)} ({_disassembly.Count} instructions)"));
        sb.AppendLine($"        ORG {Hex(_disassembly[0].Address)}");
        foreach (var instruction in _disassembly)
        {
            string label = labels.TryGetValue(instruction.Address, out var l) ? l + ":" : "";
            sb.Append(label.PadRight(8)).Append(instruction.Text.PadRight(24)).Append("; ").AppendLine(Hex(instruction.Address));
        }
        Editor.Document.Insert(Editor.Document.TextLength, sb.ToString());
        Editor.ScrollToEnd();
        StatusText.Text = Loc.T("Desensamblado añadido al final del editor.", "Disassembly added at the end of the editor.");
    }

    // ----- CPU -------------------------------------------------------------------------

    private void Tabs_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (e.Source != Tabs) return;
        if (Tabs.SelectedItem == CpuTab) { RefreshCpu(); _cpuTimer.Start(); }
        else _cpuTimer.Stop();
    }

    private void RefreshCpu()
    {
        var s = _host.Emulator.GetCpuState();
        byte[] memory = _host.Emulator.CopyMemory();
        var next = Z80Disassembler.Disassemble(a => memory[a], s.PC, 4);
        int f = s.AF & 0xFF;
        string flags = string.Concat("SZ5H3PNC".Select((name, i) => (f & (0x80 >> i)) != 0 ? name : '·'));

        var sb = new StringBuilder();
        sb.AppendLine($"PC  {Hex(s.PC)}   SP  {Hex(s.SP)}   ({s.PC}, {s.SP})");
        sb.AppendLine();
        sb.AppendLine($"AF  {Hex(s.AF)}   AF' {Hex(s.AFAlt)}     A = {s.AF >> 8}");
        sb.AppendLine($"BC  {Hex(s.BC)}   BC' {Hex(s.BCAlt)}     BC = {s.BC}");
        sb.AppendLine($"DE  {Hex(s.DE)}   DE' {Hex(s.DEAlt)}     DE = {s.DE}");
        sb.AppendLine($"HL  {Hex(s.HL)}   HL' {Hex(s.HLAlt)}     HL = {s.HL}");
        sb.AppendLine($"IX  {Hex(s.IX)}   IY  {Hex(s.IY)}");
        sb.AppendLine($"I   {Z80Disassembler.Hex(s.I, 2)}      R   {Z80Disassembler.Hex(s.R, 2)}");
        sb.AppendLine();
        sb.AppendLine($"Flags  {flags}   (S Z 5 H 3 P/V N C)");
        sb.AppendLine(Loc.T($"IM {s.InterruptMode}   Interrupciones {(s.InterruptsEnabled ? "activadas" : "desactivadas")}{(s.Halted ? "   HALT" : "")}", $"IM {s.InterruptMode}   Interrupts {(s.InterruptsEnabled ? "enabled" : "disabled")}{(s.Halted ? "   HALT" : "")}"));
        sb.AppendLine($"Frames {s.Frames}");
        sb.AppendLine();
        sb.AppendLine(Loc.T("Siguientes instrucciones:", "Next instructions:"));
        foreach (var i in next) sb.AppendLine($"  {Hex(i.Address)}  {i.Text}");
        CpuBox.Text = sb.ToString();
    }

    // ----- BASIC loader ------------------------------------------------------------------

    private void LoaderOptions_Changed(object sender, RoutedEventArgs e) => UpdateLoader();

    private (IReadOnlyList<GeneratedLine> Lines, GeneratedLine GoSub)? GenerateLoader(out string? error)
    {
        error = null;
        if (_result is not { HasErrors: false, ByteCount: > 0 } result)
        {
            error = Loc.T("Ensambla primero un programa sin errores.", "Assemble a program without errors first.");
            return null;
        }
        if (result.Start < 0x4000)
        {
            error = Loc.T("El código está en la ROM (por debajo de 16384).", "The code is in the ROM (below 16384).");
            return null;
        }
        if (!int.TryParse(LoaderLine.Text, out int line) || line is < 1 or > 9999 ||
            !int.TryParse(LoaderStep.Text, out int step) || step is < 1 or > 1000)
        {
            error = Loc.T("Escribe una línea (1-9999) y un paso (1-1000) válidos.", "Type a valid line (1-9999) and step (1-1000).");
            return null;
        }
        try
        {
            return MachineCodeLoader.Generate(result.Flatten(), result.Start, result.EntryPoint, line, step, LoaderRun.IsChecked == true);
        }
        catch (ArgumentOutOfRangeException ex)
        {
            error = ex.Message.Split(" (Parameter")[0];
            return null;
        }
    }

    private void UpdateLoader()
    {
        if (LoaderBox == null) return;
        var loader = GenerateLoader(out string? error);
        LoaderResult.Text = error ?? Loc.T("Se añade «1 ", "«1 ") + loader!.Value.GoSub.Text + Loc.T("» al principio. Asegúrate de que el programa no llega al cargador sin GO SUB (pon STOP antes).", "» is added at the start. Make sure the program does not reach the loader without GO SUB (put STOP before it).");
        LoaderBox.Text = loader is { } l ? l.GoSub + "\n...\n" + UdgCode.ToText(l.Lines) : "";
    }

    private void InsertLoader_Click(object sender, RoutedEventArgs e)
    {
        _checkTimer.Stop();
        Assemble();
        if (GenerateLoader(out string? error) is not { } loader)
        {
            LoaderResult.Text = error;
            return;
        }
        string? message = _host.InsertBasicCode(loader.Lines, loader.GoSub);
        if (message != null) LoaderResult.Text = message;
    }

    private void CopyLoader_Click(object sender, RoutedEventArgs e)
    {
        if (GenerateLoader(out string? error) is not { } loader)
        {
            LoaderResult.Text = error;
            return;
        }
        Clipboard.SetText(UdgCode.ToText([loader.GoSub, .. loader.Lines]));
        LoaderResult.Text = Loc.T("Cargador copiado al portapapeles.", "Loader copied to the clipboard.");
    }

    // ----- Files -----------------------------------------------------------------------

    private void SetDirty(bool dirty)
    {
        _dirty = dirty;
        string name = _filePath is not null ? Path.GetFileName(_filePath) : _suggestedName ?? Loc.T("sin título.asm", "untitled.asm");
        Title = $"{name}{(dirty ? " •" : "")} {Loc.T(" — Ensamblador Z80", " — Z80 Assembler")} — ZX Developer";
    }

    private bool ConfirmDiscard()
    {
        if (!_dirty) return true;
        var answer = DarkMessageBox.Show(this, Loc.T("¿Quieres guardar los cambios del programa en ensamblador?", "Do you want to save the changes to the assembler program?"), Loc.T("Ensamblador Z80", "Z80 Assembler"),
            MessageBoxButton.YesNoCancel, MessageBoxImage.Question);
        return answer switch
        {
            MessageBoxResult.Yes => Save(_filePath),
            MessageBoxResult.No => true,
            _ => false,
        };
    }

    /// <summary>
    /// Replaces the editor with source that has no file yet: generated, or an example of the samples folder,
    /// which is saved elsewhere under <paramref name="suggestedName"/> (asks first if there are unsaved changes).
    /// </summary>
    public bool ShowSource(string source, string status, string? suggestedName = null)
    {
        if (!ConfirmDiscard()) return false;
        Editor.Text = source;
        Editor.ScrollToHome();
        Editor.TextArea.Caret.Offset = 0;
        _filePath = null;
        _suggestedName = suggestedName;
        SetDirty(false);
        Assemble();
        StatusText.Text = status;
        Editor.Focus();
        return true;
    }

    private void New_Click(object sender, RoutedEventArgs e)
    {
        if (!ConfirmDiscard()) return;
        Editor.Text = "        ORG 32768\nstart:  \n        RET\n";
        _filePath = null;
        _suggestedName = null;
        SetDirty(false);
        Editor.Focus();
    }

    private void Open_Click(object sender, RoutedEventArgs e)
    {
        if (!ConfirmDiscard()) return;
        var dialog = new OpenFileDialog { Filter = FileFilter, Title = Loc.T("Abrir programa en ensamblador", "Open assembler program") };
        if (dialog.ShowDialog(this) != true) return;
        OpenFile(dialog.FileName, confirmed: true);
    }

    /// <summary>Opens a source file (asks first if there are unsaved changes, unless already asked).</summary>
    public void OpenFile(string path, bool confirmed = false)
    {
        if (!confirmed && !ConfirmDiscard()) return;
        try
        {
            Editor.Text = File.ReadAllText(path);
            _filePath = path;
            _suggestedName = null;
            SetDirty(false);
            Assemble();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo abrir el archivo:\n{ex.Message}", $"The file could not be opened:\n{ex.Message}"), Loc.T("Ensamblador Z80", "Z80 Assembler"), MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private void Save_Click(object sender, RoutedEventArgs e) => Save(_filePath);

    private bool Save(string? path)
    {
        if (path is null)
        {
            var dialog = new SaveFileDialog { Filter = FileFilter, Title = Loc.T("Guardar programa en ensamblador", "Save assembler program"), FileName = _suggestedName ?? Loc.T("programa.asm", "program.asm"), DefaultExt = ".asm" };
            if (dialog.ShowDialog(this) != true) return false;
            path = dialog.FileName;
        }
        try
        {
            File.WriteAllText(path, Editor.Text, new UTF8Encoding(false));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo guardar el archivo:\n{ex.Message}", $"The file could not be saved:\n{ex.Message}"), Loc.T("Ensamblador Z80", "Z80 Assembler"), MessageBoxButton.OK, MessageBoxImage.Error);
            return false;
        }
        _filePath = path;
        SetDirty(false);
        StatusText.Text = Loc.T($"Guardado {Path.GetFileName(path)}.", $"Saved {Path.GetFileName(path)}.");
        return true;
    }

    private void Window_Closing(object? sender, CancelEventArgs e)
    {
        if (!ConfirmDiscard()) e.Cancel = true;
    }
}

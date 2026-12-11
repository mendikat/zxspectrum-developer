using System.ComponentModel;
using System.IO;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using ICSharpCode.AvalonEdit.Rendering;
using Microsoft.Win32;
using ZxSpectrum.Core.Asm;
using ZxSpectrum.Core.Basic;
using ZxSpectrum.Core.Help;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Core.Archives;
using ZxSpectrum.Core.Snapshots;
using ZxSpectrum.Core.Tapes;
using ZxSpectrum.Ide.Assistant;
using ZxSpectrum.Ide.Dialogs;
using ZxSpectrum.Ide.Editor;
using ZxSpectrum.Ide.Emulation;

namespace ZxSpectrum.Ide;

/// <param name="HelpId">Page of the BASIC reference that explains the problem (null if none).</param>
public sealed record ProblemItem(string Icon, Brush IconBrush, string BasicLine, string Message,
    int SourceLine, int Column, int Length, string? HelpId = null)
{
    public Visibility HelpVisibility => HelpId == null ? Visibility.Hidden : Visibility.Visible;
}

public partial class MainWindow : Window, IUdgHost, IAsmHost, IHelpHost, IAssistantHost
{
    private const string AppName = "ZX Developer";

    /// <summary>Version from Directory.Build.props, e.g. "1.0.0".</summary>
    private static readonly string AppVersion =
        typeof(MainWindow).Assembly.GetName().Version?.ToString(3) ?? "";
    private static string FileFilter => Loc.T("Programas BASIC (*.bas)|*.bas|Archivos de texto (*.txt)|*.txt|Todos los archivos (*.*)|*.*", "BASIC programs (*.bas)|*.bas|Text files (*.txt)|*.txt|All files (*.*)|*.*");
    private static string OpenFilter => Loc.T("Programas, snapshots y cintas (*.bas;*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip)|*.bas;*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip|", "Programs, snapshots and tapes (*.bas;*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip)|*.bas;*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip|") +
                                      Loc.T("Programas BASIC (*.bas)|*.bas|Snapshots (*.z80;*.sna;*.szx)|*.z80;*.sna;*.szx|", "BASIC programs (*.bas)|*.bas|Snapshots (*.z80;*.sna;*.szx)|*.z80;*.sna;*.szx|") +
                                      Loc.T("Cintas (*.tap;*.tzx)|*.tap;*.tzx|Comprimidos (*.zip)|*.zip|Todos los archivos (*.*)|*.*", "Tapes (*.tap;*.tzx)|*.tap;*.tzx|Archives (*.zip)|*.zip|All files (*.*)|*.*");
    private static string SnapshotFilter => Loc.T("Snapshots y cintas de Spectrum (*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip)|*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip|", "Spectrum snapshots and tapes (*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip)|*.z80;*.sna;*.szx;*.tap;*.tzx;*.zip|") +
                                          Loc.T("Snapshots (*.z80;*.sna;*.szx)|*.z80;*.sna;*.szx|Cintas (*.tap;*.tzx)|*.tap;*.tzx|", "Snapshots (*.z80;*.sna;*.szx)|*.z80;*.sna;*.szx|Tapes (*.tap;*.tzx)|*.tap;*.tzx|") +
                                          Loc.T("Comprimidos (*.zip)|*.zip|Todos los archivos (*.*)|*.*", "Archives (*.zip)|*.zip|All files (*.*)|*.*");
    private const int DefaultRamTop = 65367;

    private static readonly Brush ErrorBrush = Freeze(new SolidColorBrush(Color.FromRgb(0xF0, 0x52, 0x4F)));
    private static readonly Brush WarningBrush = Freeze(new SolidColorBrush(Color.FromRgb(0xF2, 0xD2, 0x4B)));
    private static readonly Brush RuntimeErrorLineBrush = Freeze(new SolidColorBrush(Color.FromArgb(0x40, 0xFF, 0x30, 0x30)));
    private static readonly Brush StoppedLineBrush = Freeze(new SolidColorBrush(Color.FromArgb(0x50, 0xFF, 0xD7, 0x00)));
    private static readonly Brush TvFocusedBrush = Freeze(new SolidColorBrush(Color.FromRgb(0x4F, 0xA3, 0xFF)));
    private static readonly Brush TvIdleBrush = Freeze(new SolidColorBrush(Color.FromRgb(0x33, 0x33, 0x3A)));

    private readonly EmulatorHost _emulator;
    private readonly AudioOutput _audio = new();
    private readonly WriteableBitmap _tvBitmap;
    private readonly int[] _pixels = new int[ScreenRenderer.Width * ScreenRenderer.Height];
    private readonly DispatcherTimer _analysisTimer;
    private readonly DispatcherTimer _statusTimer;
    private readonly SquiggleRenderer _squiggles = new();
    private readonly LineHighlightRenderer _lineHighlight = new();
    private readonly HashSet<Key> _pressedKeys = [];
    private readonly ToolTip _editorToolTip = new() { Placement = System.Windows.Controls.Primitives.PlacementMode.Mouse };

    private int _frameQueued;
    private BasicCompilation? _analysis;
    private BasicCompilation? _runningProgram;
    private ProblemItem? _runtimeProblem;
    private bool _isRunning;
    private bool _runningExample; // an example from the help is running, not the user's program
    private double? _speedBeforeDirective; // slider position to go back to when a program with REM @zxdev speed=n ends
    private bool _applyingDirective; // the slider is being moved by a REM @zxdev, not by the user
    private string? _filePath;
    private string? _suggestedName; // file name proposed when saving an imported program
    private bool _isDirty;
    private SnapshotFile? _snapshot;
    private string _snapshotName = "";
    private TapeFile? _tape; // tape in the cassette player (.tap / .tzx)
    private EmulatorOptions _options = new(); // joystick, sound and cassette (File → Settings)
    private string _tapeName = "";
    private int _tapeStart; // block the tape head was put at
    private bool _tapeLoading;

    private readonly SpectrumGlyphs _glyphs = new();
    private readonly BasicColorizer _colorizer = new();
    private FindReplaceWindow? _findWindow;
    private readonly GraphicCharGenerator _graphicGenerator;
    private enum GlyphSource { Memory, Snapshot, Source }
    // Where the UDGs drawn in the editor come from: the Spectrum's memory, the imported snapshot,
    // or (until the program runs) the DATA/POKE USR lines of the source itself.
    private GlyphSource _glyphSource = GlyphSource.Source;
    private UdgEditorWindow? _udgWindow;
    private readonly RecentFiles _recent = RecentFiles.Load();

    public MainWindow()
    {
        InitializeComponent();

        Editor.TextArea.TextView.LineTransformers.Add(_colorizer);
        BuildColorLegend();
        Editor.Options.ConvertTabsToSpaces = true;
        Editor.Options.HighlightCurrentLine = true;
        Editor.Options.EnableHyperlinks = false;
        ApplyEditorDarkColors();
        Editor.TextArea.TextView.BackgroundRenderers.Add(_lineHighlight);
        Editor.TextArea.TextView.BackgroundRenderers.Add(_squiggles);
        Editor.TextChanged += Editor_TextChanged;
        Editor.TextArea.Caret.PositionChanged += (_, _) =>
        {
            UpdateCaretText();
            ShowCaretLineAsText();
        };
        Editor.TextArea.SelectionChanged += (_, _) => { if (_assistantVisible) Chat.RefreshContext(); };
        Chat.Attach(this);
        _graphicGenerator = new GraphicCharGenerator(_glyphs);
        Editor.TextArea.TextView.ElementGenerators.Add(_graphicGenerator);
        _glyphs.Changed += () => Editor.TextArea.TextView.Redraw();
        Editor.MouseHover += Editor_MouseHover;
        Editor.MouseHoverStopped += (_, _) => _editorToolTip.IsOpen = false;

        _tvBitmap = new WriteableBitmap(ScreenRenderer.Width, ScreenRenderer.Height, 96, 96, PixelFormats.Bgra32, null);
        TvImage.Source = _tvBitmap;
        TvImage.Width = ScreenRenderer.Width * 2;
        TvImage.Height = ScreenRenderer.Height * 2;

        _analysisTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) };
        _analysisTimer.Tick += (_, _) => { _analysisTimer.Stop(); Analyze(); };
        _statusTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(100) };
        _statusTimer.Tick += (_, _) => PollEmulator();
        _statusTimer.Start();

        _emulator = new EmulatorHost();
        _emulator.FrameReady += OnFrameReady;
        _emulator.AudioFrame = _audio.Push;
        _options = EmulatorSettings.Load();
        _emulator.Joystick = _options.Joystick;
        _emulator.RealTapeLoading = _options.RealTapeLoading;
        _audio.Muted = !_options.Sound;
        UpdateSoundItem();
        _glyphs.SetUdgs(_emulator.DefaultUdgs());

        SetDocument(Samples.Demo, null);
        string[] args = Environment.GetCommandLineArgs();
        if (args.Length > 1 && File.Exists(args[1]))
            Loaded += (_, _) => OpenPath(Path.GetFullPath(args[1]));
        else if (RecentFiles.LoadSessionFile() is { } lastFile)
            Loaded += (_, _) => OpenPath(lastFile);
        Loaded += (_, _) => Editor.Focus();
        ContentRendered += (_, _) => App.CloseSplash();
        Closing += Window_Closing;
        Closed += (_, _) =>
        {
            _emulator.Dispose();
            _audio.Dispose();
        };
    }

    private static Brush Freeze(Brush brush)
    {
        brush.Freeze();
        return brush;
    }

    private void ApplyEditorDarkColors()
    {
        var area = Editor.TextArea;
        area.TextView.CurrentLineBackground = Freeze(new SolidColorBrush(Color.FromRgb(0x2A, 0x2A, 0x32)));
        area.TextView.CurrentLineBorder = new Pen(Brushes.Transparent, 0);
        area.SelectionBrush = Freeze(new SolidColorBrush(Color.FromArgb(0xB0, 0x26, 0x4F, 0x78)));
        area.SelectionForeground = null;
        area.SelectionBorder = null;
        area.Caret.CaretBrush = Brushes.White;
        Editor.LineNumbersForeground = new SolidColorBrush(Color.FromRgb(0x85, 0x85, 0x85));
        _editorToolTip.Background = Freeze(new SolidColorBrush(Color.FromRgb(0x2A, 0x2A, 0x30)));
        _editorToolTip.Foreground = Brushes.White;
    }


    // ----- TV --------------------------------------------------------------------

    private void OnFrameReady()
    {
        // Called on the emulation thread; coalesce so the UI never queues more than one frame.
        if (Interlocked.Exchange(ref _frameQueued, 1) == 1) return;
        Dispatcher.BeginInvoke(DispatcherPriority.Render, () =>
        {
            _emulator.CopyFrame(_pixels);
            _tvBitmap.WritePixels(new Int32Rect(0, 0, ScreenRenderer.Width, ScreenRenderer.Height),
                _pixels, ScreenRenderer.Width * 4, 0);
            Interlocked.Exchange(ref _frameQueued, 0);
        });
    }

    private void Tv_MouseDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ChangedButton == MouseButton.Left && e.ClickCount == 2) SetFullScreen(!_isFullScreen);
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
        e.Handled = true;
    }

    private void Tv_GotFocus(object sender, KeyboardFocusChangedEventArgs e)
    {
        TvFrame.BorderBrush = TvFocusedBrush;
        TvHint.Text = _emulator.Joystick switch
        {
            JoystickType.None => Loc.T("Teclado conectado al Spectrum. Mayús = CAPS SHIFT, Ctrl = SYMBOL SHIFT, flechas = cursores, Esc = BREAK. Mayús+F6 vuelve al editor.", "Keyboard connected to the Spectrum. Shift = CAPS SHIFT, Ctrl = SYMBOL SHIFT, arrows = cursors, Esc = BREAK. Shift+F6 goes back to the editor."),
            var j => Loc.T($"Teclado conectado al Spectrum. Flechas + Ctrl izq. = joystick {JoystickName(j)}. Mayús = CAPS SHIFT, Ctrl dcha. = SYMBOL SHIFT, Esc = BREAK. Mayús+F6 vuelve al editor.", $"Keyboard connected to the Spectrum. Arrows + left Ctrl = {JoystickName(j)} joystick. Shift = CAPS SHIFT, right Ctrl = SYMBOL SHIFT, Esc = BREAK. Shift+F6 goes back to the editor."),
        };
    }

    private void Tv_LostFocus(object sender, KeyboardFocusChangedEventArgs e)
    {
        TvFrame.BorderBrush = TvIdleBrush;
        TvHint.Text = Loc.T("Haz clic en la pantalla para usar el teclado del Spectrum (F6). Esc = BREAK.", "Click on the screen to use the Spectrum keyboard (F6). Esc = BREAK.");
        _pressedKeys.Clear();
        UpdateSpectrumKeys();
        _joystickHeld = JoystickInput.None;
        _emulator.SetJoystickState(_joystickHeld);
    }

    private void Tv_KeyDown(object sender, KeyEventArgs e)
    {
        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        if (_isFullScreen && key == Key.Escape)
        {
            SetFullScreen(false);
            e.Handled = true;
            return;
        }
        if (key == Key.Enter && Keyboard.Modifiers.HasFlag(ModifierKeys.Alt)) return; // Alt+Enter: full screen
        if (_emulator.Joystick != JoystickType.None && KeyboardMapper.JoystickInputFor(key) is var input and not JoystickInput.None)
        {
            _joystickHeld |= input;
            _emulator.SetJoystickState(_joystickHeld);
            e.Handled = true;
            return;
        }
        if (KeyboardMapper.MapKey(key, Keyboard.Modifiers) is null) return;
        if (_pressedKeys.Add(key)) UpdateSpectrumKeys();
        e.Handled = true;
    }

    private void Tv_KeyUp(object sender, KeyEventArgs e)
    {
        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        if (KeyboardMapper.JoystickInputFor(key) is var input and not JoystickInput.None && (_joystickHeld & input) != 0)
        {
            _joystickHeld &= ~input;
            _emulator.SetJoystickState(_joystickHeld);
            e.Handled = true;
            return;
        }
        if (_pressedKeys.Remove(key))
        {
            UpdateSpectrumKeys();
            e.Handled = true;
        }
    }

    private void Tv_TextInput(object sender, TextCompositionEventArgs e)
    {
        foreach (char c in e.Text)
        {
            if (char.IsAsciiLetterOrDigit(c) || c == ' ') continue; // already sent as key presses
            if (KeyboardMapper.MapSymbol(c) is { } chord) _emulator.TypeChord(chord);
        }
        e.Handled = true;
    }

    private void UpdateSpectrumKeys() =>
        _emulator.SetKeys(_pressedKeys.SelectMany(k => KeyboardMapper.MapKey(k, ModifierKeys.None) ?? []).ToList());

    // ----- Run / stop ------------------------------------------------------------

    private void Run_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        _analysisTimer.Stop();
        var compilation = Analyze();
        if (SnapshotHasNoBasic(compilation))
        {
            // A machine-code snapshot (most commercial games): F5 starts it, as Ctrl+F5 does.
            ResumeImportedSnapshot();
            StatusText.Text = Loc.T("El snapshot no tiene BASIC: se ha vuelto a poner en marcha tal y como se guardó.", "The snapshot has no BASIC: it has been restarted just as it was saved.");
            return;
        }
        if (_tape != null && compilation.Lines.All(l => l.Tokens.Count == 0))
        {
            // A tape without a BASIC loader in the editor: F5 loads it again, as Ctrl+F5 does.
            LoadMountedTape();
            StatusText.Text = Loc.T("No hay BASIC en el editor: se ha vuelto a cargar la cinta desde el principio.", "There is no BASIC in the editor: the tape has been loaded again from the beginning.");
            return;
        }
        int errors = compilation.Diagnostics.Count(d => d.IsError);
        if (errors > 0)
        {
            StatusText.Text = errors == 1
                ? Loc.T("No se puede ejecutar: hay 1 error de sintaxis.", "Cannot run: there is 1 syntax error.")
                : Loc.T($"No se puede ejecutar: hay {errors} errores de sintaxis.", $"Cannot run: there are {errors} syntax errors.");
            var first = compilation.Diagnostics.First(d => d.IsError);
            GoToSource(first.Line, first.Column, first.Length);
            return;
        }
        if (compilation.Lines.Count == 0)
        {
            StatusText.Text = Loc.T("No hay ninguna línea que ejecutar.", "There are no lines to run.");
            return;
        }

        try
        {
            _emulator.RunProgram(compilation.ToProgramBytes(), UseSnapshotMemoryItem.IsChecked);
        }
        catch (InvalidOperationException ex)
        {
            StatusText.Text = ex.Message;
            return;
        }
        ApplyRunDirectives(compilation.Directives);

        _runningProgram = compilation;
        _isRunning = true;
        _glyphSource = GlyphSource.Memory;
        SetRuntimeProblem(null);
        SetLineHighlight(null, null);
        StatusText.Text = compilation.Directives.Speed is { } directiveSpeed
            ? Loc.T($"Ejecutando con la CPU a {SpeedName(directiveSpeed)} (REM @zxdev)…", $"Running with the CPU at {SpeedName(directiveSpeed)} (REM @zxdev)…")
            : Loc.T("Ejecutando…", "Running…");
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
    }

    private void Break_Executed(object sender, ExecutedRoutedEventArgs e) => _emulator.Break();

    private void Reset_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        _emulator.ResetMachine();
        _isRunning = false;
        RestoreSpeed();
        SetRuntimeProblem(null);
        SetLineHighlight(null, null);
        StatusText.Text = Loc.T("Spectrum reiniciado.", "Spectrum reset.");
        _glyphSource = GlyphSource.Source;
        RefreshSourceGlyphs();
    }

    private void FocusTv_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
    }

    private void FocusEditor_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_isFullScreen) SetFullScreen(false);
        Editor.Focus();
    }

    // ----- Edit menu ---------------------------------------------------------------

    private void Find_Executed(object sender, ExecutedRoutedEventArgs e) => OpenFindWindow(replace: false);

    private void Replace_Executed(object sender, ExecutedRoutedEventArgs e) => OpenFindWindow(replace: true);

    private void OpenFindWindow(bool replace)
    {
        if (_isFullScreen) SetFullScreen(false);
        if (_findWindow is not { IsLoaded: true })
        {
            _findWindow = new FindReplaceWindow(Editor) { Owner = this };
            _findWindow.Closed += (_, _) => _findWindow = null;
        }
        _findWindow.Open(replace);
    }

    private void FindNext_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_findWindow is { IsLoaded: true, HasSearch: true }) _findWindow.FindNext();
        else OpenFindWindow(replace: false);
    }

    private void FindPrevious_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_findWindow is { IsLoaded: true, HasSearch: true }) _findWindow.FindNext(backwards: true);
        else OpenFindWindow(replace: false);
    }

    private void GoToStart_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        Editor.CaretOffset = 0;
        Editor.ScrollToHome();
        Editor.Focus();
    }

    private void GoToEnd_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        Editor.CaretOffset = Editor.Document.TextLength;
        Editor.ScrollToEnd();
        Editor.Focus();
    }

    private void Renumber_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        int lineCount = BasicCompiler.Analyze(Editor.Text).Lines.Select(l => l.Number).Distinct().Count();
        if (lineCount == 0)
        {
            StatusText.Text = Loc.T("No hay líneas que renumerar.", "There are no lines to renumber.");
            return;
        }
        var dialog = new RenumberDialog(lineCount) { Owner = this };
        if (dialog.ShowDialog() != true) return;

        RenumberResult result;
        try
        {
            result = BasicRenumberer.Renumber(Editor.Text, dialog.Start, dialog.Step);
        }
        catch (Exception ex) when (ex is InvalidOperationException or ArgumentOutOfRangeException)
        {
            DarkMessageBox.Show(this, ex.Message.Split(" (Parameter")[0], Loc.T("Renumerar líneas", "Renumber lines"), MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        // One replacement = one undo step (Ctrl+Z restores the old numbers).
        int caretLine = Editor.TextArea.Caret.Line;
        Editor.Document.Replace(0, Editor.Document.TextLength, result.Source);
        Editor.TextArea.Caret.Line = Math.Min(caretLine, Editor.Document.LineCount);
        Analyze();
        StatusText.Text = Loc.T($"Renumeradas {result.LineCount} líneas: desde la {dialog.Start}, de {dialog.Step} en {dialog.Step}. Ctrl+Z para deshacer.", $"Renumbered {result.LineCount} lines: from {dialog.Start}, in steps of {dialog.Step}. Ctrl+Z to undo.");

        if (result.Notes.Count > 0)
            DarkMessageBox.Show(this, Loc.T("Renumerado. Revisa estos puntos:\n\n• ", "Renumbered. Check these points:\n\n• ") + string.Join("\n• ", result.Notes),
                Loc.T("Renumerar líneas", "Renumber lines"), MessageBoxButton.OK, MessageBoxImage.Information);
    }

    private void ColorSyntaxItem_Click(object sender, RoutedEventArgs e)
    {
        var transformers = Editor.TextArea.TextView.LineTransformers;
        if (ColorSyntaxItem.IsChecked && !transformers.Contains(_colorizer)) transformers.Add(_colorizer);
        else if (!ColorSyntaxItem.IsChecked) transformers.Remove(_colorizer);
        Editor.TextArea.TextView.Redraw();
    }

    /// <summary>Tooltip of the "colour syntax" menu item: what each colour means.</summary>
    private void BuildColorLegend()
    {
        var panel = new StackPanel { Margin = new Thickness(2) };
        panel.Children.Add(new TextBlock { Text = Loc.T("Colores de la sintaxis", "Syntax colours"), FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 0, 0, 6) });
        foreach (var (name, brush) in BasicColorizer.Legend)
        {
            panel.Children.Add(new TextBlock
            {
                Margin = new Thickness(0, 1, 0, 1),
                Inlines =
                {
                    new System.Windows.Documents.Run("■ ") { Foreground = brush },
                    new System.Windows.Documents.Run(name) { Foreground = brush },
                },
            });
        }
        ColorSyntaxItem.ToolTip = panel;
    }

    // ----- Joystick ----------------------------------------------------------------

    private JoystickInput _joystickHeld;

    private static string JoystickName(JoystickType type) => type switch
    {
        JoystickType.Kempston => "Kempston",
        JoystickType.Sinclair1 => "Sinclair 1",
        JoystickType.Sinclair2 => "Sinclair 2",
        JoystickType.Cursor => "Cursor (5 6 7 8 0)",
        _ => Loc.T("ninguno", "none"),
    };

    /// <summary>Applies the options chosen in the Settings window (Joystick, Sound and Cassette tabs).</summary>
    private void ApplyOptions(EmulatorOptions options)
    {
        var old = _options;
        _options = options;
        _audio.Muted = !options.Sound;
        UpdateSoundItem();
        _emulator.RealTapeLoading = options.RealTapeLoading;
        if (options.Joystick != old.Joystick) SetJoystick(options.Joystick);
        else if (options.RealTapeLoading != old.RealTapeLoading)
            StatusText.Text = options.RealTapeLoading
                ? Loc.T("Carga real de cinta: velocidad original, sonido y franjas en el borde.",
                    "Real tape loading: original speed, sound and border stripes.")
                : Loc.T("Carga rápida de cinta.", "Fast tape loading.");
    }

    /// <summary>Sound menu: the tick shows whether the Spectrum sound is on.</summary>
    private void UpdateSoundItem() => SoundItem.IsChecked = _options.Sound && _audio.IsAvailable;

    private void ToggleSound_CanExecute(object sender, CanExecuteRoutedEventArgs e) => e.CanExecute = _audio.IsAvailable;

    /// <summary>Sound → Sound on (F12): turns the sound on or off and saves it, like the Sound tab of the Settings window.</summary>
    private void ToggleSound_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        _options = _options with { Sound = !_options.Sound };
        _audio.Muted = !_options.Sound;
        UpdateSoundItem();
        StatusText.Text = _options.Sound ? Loc.T("Sonido activado.", "Sound on.") : Loc.T("Sonido desactivado.", "Sound off.");
        try
        {
            EmulatorSettings.Save(_options);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            StatusText.Text += Loc.T($" No se pudo guardar: {ex.Message}", $" It could not be saved: {ex.Message}");
        }
    }

    private void SetJoystick(JoystickType type)
    {
        _emulator.Joystick = type;
        _joystickHeld = JoystickInput.None;
        StatusText.Text = type switch
        {
            JoystickType.None => Loc.T("Sin joystick: las flechas mueven el cursor del editor del Spectrum (CAPS SHIFT + 5 6 7 8) y Ctrl izq. es SYMBOL SHIFT.", "No joystick: the arrows move the Spectrum editor cursor (CAPS SHIFT + 5 6 7 8) and left Ctrl is SYMBOL SHIFT."),
            JoystickType.Cursor => Loc.T("Joystick Cursor: flechas pulsan 5 6 7 8 y Ctrl izq. pulsa 0.", "Cursor joystick: arrows press 5 6 7 8 and left Ctrl presses 0."),
            JoystickType.Kempston => Loc.T("Joystick Kempston: flechas para moverse y Ctrl izq. para disparar.", "Kempston joystick: arrows to move and left Ctrl to fire."),
            JoystickType.Sinclair1 => Loc.T("Joystick Sinclair 1: flechas y Ctrl izq. pulsan 6 7 8 9 y 0.", "Sinclair 1 joystick: arrows and left Ctrl press 6 7 8 9 and 0."),
            _ => Loc.T("Joystick Sinclair 2: flechas y Ctrl izq. pulsan 1 2 3 4 y 5.", "Sinclair 2 joystick: arrows and left Ctrl press 1 2 3 4 and 5."),
        };
    }

    // ----- CPU speed ---------------------------------------------------------------

    /// <summary>Slider 0-100 on a logarithmic scale: 0 = x0.1, 50 = x1 (real Spectrum), 100 = x10.</summary>
    private void SpeedSlider_ValueChanged(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (_emulator == null) return; // raised while the window is being built

        double position = SpeedSlider.Value;
        if (Math.Abs(position - 50) < 2 && position != 50)
        {
            SpeedSlider.Value = 50; // snap to real speed near the centre
            return;
        }

        double speed = Math.Pow(10, (position - 50) / 50);
        _emulator.Speed = speed;
        if (!_applyingDirective) _speedBeforeDirective = null; // the user takes over: keep their choice

        var culture = NumberCulture;
        string multiplier = SpeedName(speed);
        string mhz = (3.5 * speed).ToString(speed < 1 ? "0.##" : "0.#", culture) + " MHz";
        SpeedText.Text = $"{position:0} %  ·  {multiplier}  ·  {mhz}";

        bool normal = position == 50;
        SpeedStatus.Visibility = normal ? Visibility.Collapsed : Visibility.Visible;
        SpeedStatusText.Text = $"CPU {multiplier} ({mhz}){(normal ? "" : Loc.T(" · sin sonido", " · no sound"))}" +
                               (_speedBeforeDirective != null ? " · REM @zxdev" : "");
    }

    private static string SpeedName(double speed) =>
        "x" + speed.ToString(speed < 1 ? "0.##" : "0.#", NumberCulture);

    /// <summary>Decimal comma in Spanish, decimal point in English.</summary>
    private static System.Globalization.CultureInfo NumberCulture =>
        Loc.IsEnglish ? System.Globalization.CultureInfo.InvariantCulture : System.Globalization.CultureInfo.GetCultureInfo("es-ES");

    /// <summary>
    /// Sets the CPU speed asked for by a <c>REM @zxdev speed=n</c> of the program being started; the slider
    /// goes back where it was when the program ends, unless the user moves it in the meantime.
    /// </summary>
    private void ApplyRunDirectives(RunDirectives directives)
    {
        RestoreSpeed(); // the previous program's speed doesn't carry over
        if (directives.Speed is not { } speed) return;
        _speedBeforeDirective = SpeedSlider.Value;
        MoveSpeedSlider(50 + 50 * Math.Log10(speed));
    }

    private void RestoreSpeed()
    {
        if (_speedBeforeDirective is not { } position) return;
        _speedBeforeDirective = null;
        MoveSpeedSlider(position);
    }

    private void MoveSpeedSlider(double position)
    {
        _applyingDirective = true;
        try { SpeedSlider.Value = position; }
        finally { _applyingDirective = false; }
    }

    private void NormalSpeed_Click(object sender, RoutedEventArgs e) => SpeedSlider.Value = 50;

    // ----- Graphics (UDG) ----------------------------------------------------------

    /// <summary>The caret line shows the escapes as text so they can be edited; other lines show the graphics.</summary>
    private void ShowCaretLineAsText()
    {
        int line = Editor.TextArea.Caret.Line;
        if (_graphicGenerator.PlainLine == line) return;
        int? previous = _graphicGenerator.PlainLine;
        _graphicGenerator.PlainLine = line;
        var document = Editor.Document;
        var view = Editor.TextArea.TextView;
        if (previous is { } p && p <= document.LineCount) view.Redraw(document.GetLineByNumber(p));
        view.Redraw(document.GetLineByNumber(line));
    }

    private void ShowGraphicsItem_Click(object sender, RoutedEventArgs e)
    {
        _graphicGenerator.Enabled = ShowGraphicsItem.IsChecked;
        Editor.TextArea.TextView.Redraw();
    }

    private void UdgEditor_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_udgWindow is { IsLoaded: true })
        {
            _udgWindow.Activate();
            return;
        }
        _udgWindow = new UdgEditorWindow(this, _glyphs.Udgs.ToArray()) { Owner = this };
        _udgWindow.Closed += (_, _) => _udgWindow = null;
        _udgWindow.Show();
    }

    byte[] IUdgHost.ReadUdgsFromSpectrum() => _emulator.ReadUdgs();

    byte[] IUdgHost.DefaultUdgs() => _emulator.DefaultUdgs();

    void IUdgHost.ApplyUdgs(byte[] data, int firstIndex)
    {
        _emulator.WriteUdgs(data, firstIndex);
        _glyphSource = GlyphSource.Memory;
        _glyphs.SetUdgs(_emulator.ReadUdgs());
    }

    private const string UdgMarker = "Graficos UDG";

    /// <summary>Is this the REM line that starts a block generated by the IDE (UDG or machine code)?</summary>
    private static bool IsGeneratedMarker(SourceLine line, string marker) =>
        line.Tokens is [{ Kind: BasicTokenKind.Keyword, Code: BasicKeywords.Rem }, { Kind: BasicTokenKind.RemText } rem]
        && System.Text.Encoding.ASCII.GetString(rem.Bytes).StartsWith(marker, StringComparison.Ordinal);

    /// <summary>Line of a block generated before (so inserting again replaces it), or a free line after the program.</summary>
    private int SuggestGeneratedLine(string marker, int preferred)
    {
        var analysis = BasicCompiler.Analyze(Editor.Text);
        var previous = analysis.Lines.FirstOrDefault(l => IsGeneratedMarker(l, marker));
        if (previous != null) return previous.Number;
        var used = analysis.Lines.Select(l => l.Number).ToHashSet();
        int max = used.Count == 0 ? 0 : used.Max();
        if (max < preferred) return preferred;
        return Math.Min(9990, (max / 10 + 1) * 10);
    }

    int IUdgHost.SuggestStartLine() => SuggestGeneratedLine(UdgMarker, 9000);

    string? IUdgHost.InsertCode(IReadOnlyList<GeneratedLine> lines, GeneratedLine? goSub) =>
        InsertGeneratedCode(lines, goSub, _udgWindow ?? (Window)this, UdgMarker, Loc.T("Insertar gráficos UDG", "Insert UDG graphics"));

    /// <summary>
    /// Adds generated BASIC to the program. Lines in the same range (or a whole block generated
    /// before with the same marker) are replaced after asking. The GO SUB call goes on line 1.
    /// </summary>
    private string? InsertGeneratedCode(IReadOnlyList<GeneratedLine> lines, GeneratedLine? goSub,
        Window dialogOwner, string marker, string title)
    {
        var analysis = BasicCompiler.Analyze(Editor.Text);
        int from = lines[0].Number, to = lines[^1].Number;

        // A block generated before (REM marker, loader and DATA lines) is replaced as a whole,
        // so no DATA lines of a longer earlier version are left behind.
        var ordered = analysis.Lines.OrderBy(l => l.Number).ToList();
        int blockStart = ordered.FindIndex(l => l.Number == from && IsGeneratedMarker(l, marker));
        if (blockStart >= 0)
        {
            for (int i = blockStart + 1; i < ordered.Count; i++)
            {
                var first = ordered[i].Tokens.FirstOrDefault();
                bool belongs = first is { Kind: BasicTokenKind.Keyword, Code: BasicKeywords.Data or BasicKeywords.Restore };
                if (!belongs) break;
                to = Math.Max(to, ordered[i].Number);
            }
        }
        var clashing = analysis.Lines.Where(l => l.Number >= from && l.Number <= to).ToList();
        if (clashing.Count > 0)
        {
            var answer = DarkMessageBox.Show(dialogOwner,
                Loc.T($"El programa ya tiene {clashing.Count} {(clashing.Count == 1 ? "línea" : "líneas")} entre la {from} y la {to}.\n\n", $"The program already has {clashing.Count} {(clashing.Count == 1 ? "line" : "lines")} between {from} and {to}.\n\n") +
                Loc.T("¿Quieres reemplazarlas por el código nuevo?", "Do you want to replace them with the new code?"), title,
                MessageBoxButton.YesNo, MessageBoxImage.Question);
            if (answer != MessageBoxResult.Yes) return null;
        }

        var document = Editor.Document;
        string? note = null;
        document.BeginUpdate();
        try
        {
            foreach (var line in clashing.OrderByDescending(l => l.SourceIndex))
            {
                var docLine = document.GetLineByNumber(line.SourceIndex + 1);
                document.Remove(docLine.Offset, docLine.TotalLength);
            }

            string text = UdgCode.ToText(lines);
            if (document.TextLength > 0 && !document.Text.EndsWith('\n')) text = "\n" + text;
            document.Insert(document.TextLength, text);

            if (goSub != null)
            {
                // Look for the line again: lines above it may have been removed.
                var existing = BasicCompiler.Analyze(document.Text).Lines.FirstOrDefault(l => l.Number == goSub.Number);
                if (existing == null)
                {
                    document.Insert(0, goSub + "\n");
                }
                else
                {
                    var docLine = document.GetLineByNumber(existing.SourceIndex + 1);
                    if (!document.GetText(docLine).Contains($"GO SUB {from}", StringComparison.OrdinalIgnoreCase))
                    {
                        // Put the call first on the existing line: "1 GO SUB 8000: <what was there>".
                        int afterNumber = docLine.Offset + existing.NumberColumn + existing.NumberLength;
                        document.Insert(afterNumber, " " + goSub.Text + ":");
                        note = Loc.T($" Se ha añadido «{goSub.Text}» al principio de la línea {goSub.Number}.", $" «{goSub.Text}» has been added at the start of line {goSub.Number}.");
                    }
                }
            }
        }
        finally
        {
            document.EndUpdate();
        }

        Analyze();
        StatusText.Text = Loc.T($"Código insertado en las líneas {from}-{lines[^1].Number}.", $"Code inserted in lines {from}-{lines[^1].Number}.");
        return Loc.T($"Código insertado en las líneas {from}-{lines[^1].Number}.{note}", $"Code inserted in lines {from}-{lines[^1].Number}.{note}");
    }

    // ----- Z80 assembler -------------------------------------------------------------

    private AssemblerWindow? _asmWindow;

    private void Assembler_Executed(object sender, ExecutedRoutedEventArgs e) => OpenAssembler("editor");

    private void Disassembler_Click(object sender, RoutedEventArgs e) => OpenAssembler("disassembler");

    private void CpuRegisters_Click(object sender, RoutedEventArgs e) => OpenAssembler("cpu");

    private void DisassembleSnapshot_CanExecute(object sender, CanExecuteRoutedEventArgs e) => e.CanExecute = true;

    /// <summary>
    /// Source code of the machine code program: the imported snapshot's, following its flow from PC, IM 2, the stack
    /// and USR; without a snapshot (a tape, a loader run from the editor), the Spectrum's memory from the USR calls.
    /// </summary>
    private void DisassembleSnapshot_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_snapshot == null) { DisassembleMemoryProgram(); return; }
        var entries = ProgramDisassembler.FindEntryPoints(_snapshot);
        var disassembly = ProgramDisassembler.Disassemble(_snapshot.Memory, entries,
            $"{_snapshotName} ({_snapshot.Format}, {_snapshot.Hardware})");
        if (disassembly.IsEmpty)
        {
            int pc = _snapshot.State.PC;
            DarkMessageBox.Show(this,
                Loc.T($"No se ha encontrado código máquina en la RAM de {_snapshotName}: el snapshot se guardó con el PC en la ROM ", $"No machine code was found in the RAM of {_snapshotName}: the snapshot was saved with the PC in the ROM ") +
                Loc.T($"({Z80Disassembler.Hex(pc, 4)}) y su BASIC no llama a ninguna rutina con USR.\n\n", $"({Z80Disassembler.Hex(pc, 4)}) and its BASIC does not call any routine with USR.\n\n") +
                Loc.T("Puedes explorar la memoria a mano con Z80 > Desensamblar la memoria del Spectrum.", "You can explore the memory by hand with Z80 > Disassemble the Spectrum memory."),
                AppName, MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        OpenAssembler("editor");
        _asmWindow?.ShowSource(disassembly.Source,
            Loc.T($"{_snapshotName}: {disassembly.Instructions} instrucciones ({disassembly.CodeBytes} bytes) y {disassembly.DataBytes} bytes de datos, ", $"{_snapshotName}: {disassembly.Instructions} instructions ({disassembly.CodeBytes} bytes) and {disassembly.DataBytes} bytes of data, ") +
            Loc.T($"de {Z80Disassembler.Hex(disassembly.Start, 4)} a {Z80Disassembler.Hex(disassembly.End - 1, 4)}.", $"from {Z80Disassembler.Hex(disassembly.Start, 4)} to {Z80Disassembler.Hex(disassembly.End - 1, 4)}."));
    }

    /// <summary>The program in the Spectrum's memory, traced from the USR calls of its BASIC and of the editor's.</summary>
    private void DisassembleMemoryProgram()
    {
        byte[] memory = _emulator.CopyMemory();
        var entries = ProgramDisassembler.FindUsrEntryPoints(memory, Editor.Text);
        string name = _tape != null ? _tapeName : Loc.T("Memoria del Spectrum", "Spectrum memory");
        var disassembly = entries.Count == 0
            ? null
            : ProgramDisassembler.Disassemble(memory, entries, Loc.T($"{name} (memoria del Spectrum)", $"{name} (Spectrum memory)"));
        if (disassembly is not { IsEmpty: false })
        {
            DarkMessageBox.Show(this,
                entries.Count == 0
                    ? Loc.T("No se sabe dónde empieza el código máquina: ni el BASIC del Spectrum ni el del editor llaman a una rutina con USR ", "It is not known where the machine code starts: neither the Spectrum's BASIC nor the editor's calls a routine with USR ") +
                      Loc.T("(por ejemplo RANDOMIZE USR 30700).\n\nPuedes explorar la memoria a mano desde una dirección en el desensamblador.", "(for example RANDOMIZE USR 30700).\n\nYou can explore the memory by hand from an address in the disassembler.")
                    : Loc.T($"En {string.Join(", ", entries.Select(en => en.Address))} no hay código máquina: ¿se ha cargado ya el bloque de código de la cinta?", $"There is no machine code at {string.Join(", ", entries.Select(en => en.Address))}: has the code block of the tape been loaded yet?"),
                AppName, MessageBoxButton.OK, MessageBoxImage.Information);
            if (entries.Count == 0) OpenAssembler("disassembler");
            return;
        }

        OpenAssembler("editor");
        _asmWindow?.ShowSource(disassembly.Source,
            Loc.T($"{name}: {disassembly.Instructions} instrucciones ({disassembly.CodeBytes} bytes) y {disassembly.DataBytes} bytes de datos, ", $"{name}: {disassembly.Instructions} instructions ({disassembly.CodeBytes} bytes) and {disassembly.DataBytes} bytes of data, ") +
            Loc.T($"de {Z80Disassembler.Hex(disassembly.Start, 4)} a {Z80Disassembler.Hex(disassembly.End - 1, 4)}, ", $"from {Z80Disassembler.Hex(disassembly.Start, 4)} to {Z80Disassembler.Hex(disassembly.End - 1, 4)}, ") +
            Loc.T($"desde {string.Join(", ", entries.Select(en => "USR " + en.Address))}.", $"from {string.Join(", ", entries.Select(en => "USR " + en.Address))}."));
    }

    private void OpenAssembler(string tab)
    {
        if (_isFullScreen) SetFullScreen(false);
        if (_asmWindow is not { IsLoaded: true })
        {
            _asmWindow = new AssemblerWindow(this) { Owner = this };
            _asmWindow.Closed += (_, _) => _asmWindow = null;
            _asmWindow.Show();
        }
        _asmWindow.Activate();
        _asmWindow.ShowTab(tab);
    }

    EmulatorHost IAsmHost.Emulator => _emulator;

    int IAsmHost.SuggestLoaderLine() => SuggestGeneratedLine(MachineCodeLoader.Marker, 8000);

    string? IAsmHost.InsertBasicCode(IReadOnlyList<GeneratedLine> lines, GeneratedLine? goSub) =>
        InsertGeneratedCode(lines, goSub, _asmWindow ?? (Window)this, MachineCodeLoader.Marker, Loc.T("Insertar cargador de código máquina", "Insert machine code loader"));

    void IAsmHost.ShowTv()
    {
        Activate();
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
    }

    // ----- Full screen -------------------------------------------------------------

    private bool _isFullScreen;
    private WindowState _savedWindowState;
    private GridLength _savedTvWidth;
    private DispatcherTimer? _fullScreenHintTimer;

    private void FullScreen_Executed(object sender, ExecutedRoutedEventArgs e) => SetFullScreen(!_isFullScreen);

    /// <summary>Shows only the TV, borderless and covering the whole monitor (taskbar included).</summary>
    private void SetFullScreen(bool on)
    {
        if (on == _isFullScreen) return;
        _isFullScreen = on;
        var chrome = on ? Visibility.Collapsed : Visibility.Visible;

        if (on)
        {
            _savedWindowState = WindowState;
            _savedTvWidth = TvColumn.Width;
            // Borderless + maximized only covers the taskbar if the window is maximized after the style change.
            if (WindowState == WindowState.Maximized) WindowState = WindowState.Normal;
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.NoResize;
            WindowState = WindowState.Maximized;

            EditorColumn.MinWidth = 0;
            EditorColumn.Width = new GridLength(0);
            SplitterColumn.Width = new GridLength(0);
            TvColumn.MinWidth = 0;
            TvColumn.Width = new GridLength(1, GridUnitType.Star);
        }
        else
        {
            WindowStyle = WindowStyle.SingleBorderWindow;
            ResizeMode = ResizeMode.CanResize;
            WindowState = _savedWindowState;

            EditorColumn.MinWidth = 320;
            EditorColumn.Width = new GridLength(1, GridUnitType.Star);
            SplitterColumn.Width = new GridLength(5);
            TvColumn.MinWidth = 340;
            TvColumn.Width = _savedTvWidth;
        }
        LayoutAssistant(_assistantVisible && !on);

        MainMenu.Visibility = chrome;
        MainToolBar.Visibility = chrome;
        MainStatusBar.Visibility = chrome;
        EditorPanel.Visibility = chrome;
        MainSplitter.Visibility = chrome;
        TvHint.Visibility = chrome;
        TvPanel.Background = on ? Brushes.Black : Freeze(new SolidColorBrush(Color.FromRgb(0x14, 0x14, 0x18)));
        TvDock.Margin = new Thickness(on ? 0 : 12);
        TvFrame.BorderThickness = new Thickness(on ? 0 : 2);
        TvFrame.CornerRadius = new CornerRadius(on ? 0 : 4);
        TvFrame.Cursor = on ? Cursors.None : null;

        ShowFullScreenHint(on);
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
    }

    private void ShowFullScreenHint(bool show)
    {
        _fullScreenHintTimer?.Stop();
        FullScreenHint.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
        if (!show) return;
        _fullScreenHintTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
        _fullScreenHintTimer.Tick += (_, _) =>
        {
            _fullScreenHintTimer.Stop();
            FullScreenHint.Visibility = Visibility.Collapsed;
        };
        _fullScreenHintTimer.Start();
    }

    private int _pollCount;

    private void PollEmulator()
    {
        // Keep the UDGs drawn in the editor in step with the Spectrum's memory (twice a second).
        if (_glyphSource == GlyphSource.Memory && ++_pollCount % 5 == 0) _glyphs.SetUdgs(_emulator.ReadUdgs());

        if (_tape != null)
        {
            bool loading = _emulator.IsTapeLoading;
            if (loading)
                StatusText.Text = _emulator.RealTapeLoading
                    ? Loc.T($"Cargando de la cinta… (bloque {_emulator.TapeBlock + 1} de {_tape.Blocks.Count})",
                        $"Loading from the tape… (block {_emulator.TapeBlock + 1} of {_tape.Blocks.Count})")
                    : Loc.T("Cargando de la cinta a toda velocidad…", "Loading from the tape at full speed…");
            else if (_tapeLoading) StatusText.Text = Loc.T("La cinta se ha parado.", "The tape has stopped.");
            _tapeLoading = loading;
            if (loading) return;
        }

        if (!_isRunning) return;
        var status = _emulator.GetStatus();
        if (status.Typing) return;

        if (!status.WaitingForCommand)
        {
            StatusText.Text = Loc.T($"Ejecutando… (línea {status.Line})", $"Running… (line {status.Line})");
            return;
        }

        _isRunning = false;
        int code = status.ReportCode;
        RestoreSpeed();
        string report = $"{Reports.RomMessage(code)}, {status.Line}:{status.Statement}";

        if (_runningExample)
        {
            // An example from the help: report it, but don't mark lines of the user's program.
            _runningExample = false;
            StatusText.Text = Loc.T($"Ejemplo de la ayuda terminado: {report}", $"Help example finished: {report}") +
                              (Reports.IsError(code) && code is not (13 or 21) ? $" — {Reports.Explanation(code)}" : "");
            return;
        }

        int? sourceLine = _runningProgram?.SourceIndexOf(status.Line);

        if (code is 13 or 21) // BREAK
        {
            StatusText.Text = Loc.T($"Detenido con BREAK en la línea {status.Line}.   [{report}]", $"Stopped with BREAK at line {status.Line}.   [{report}]");
            SetLineHighlight(sourceLine, StoppedLineBrush);
        }
        else if (Reports.IsError(code))
        {
            StatusText.Text = Loc.T($"Error en ejecución: {report} — {Reports.Explanation(code)}", $"Runtime error: {report} — {Reports.Explanation(code)}");
            SetLineHighlight(sourceLine, RuntimeErrorLineBrush);
            SetRuntimeProblem(new ProblemItem("", ErrorBrush, status.Line.ToString(),
                Loc.T($"Error en ejecución: {report}. {Reports.Explanation(code)}", $"Runtime error: {report}. {Reports.Explanation(code)}"), sourceLine ?? -1, 0, 0,
                BasicHelp.Instance.FindError(code)?.Id));
        }
        else
        {
            StatusText.Text = Loc.T($"Programa terminado: {report}", $"Program finished: {report}");
            SetLineHighlight(null, null);
        }
    }

    private void SetLineHighlight(int? sourceLine, Brush? brush)
    {
        _lineHighlight.Line = sourceLine is { } l ? l + 1 : null;
        if (brush != null) _lineHighlight.Brush = brush;
        Editor.TextArea.TextView.InvalidateLayer(KnownLayer.Background);
    }

    private void SetRuntimeProblem(ProblemItem? problem)
    {
        _runtimeProblem = problem;
        RefreshProblemList();
    }

    // ----- Analysis & problems ---------------------------------------------------

    private void Editor_TextChanged(object? sender, EventArgs e)
    {
        if (!_isDirty)
        {
            _isDirty = true;
            UpdateTitle();
        }
        _analysisTimer.Stop();
        _analysisTimer.Start();
    }

    private BasicCompilation Analyze()
    {
        var compilation = BasicCompiler.Analyze(Editor.Text);
        _analysis = compilation;

        var document = Editor.Document;
        var squiggles = new List<Squiggle>();
        foreach (var d in compilation.Diagnostics)
        {
            if (d.Line + 1 > document.LineCount) continue;
            var line = document.GetLineByNumber(d.Line + 1);
            int column = Math.Min(d.Column, Math.Max(0, line.Length - 1));
            int offset = line.Offset + column;
            int length = Math.Max(1, Math.Min(d.Length, line.EndOffset - offset));
            squiggles.Add(new Squiggle(offset, length, d.IsError, d.Message));
        }
        _squiggles.Squiggles = squiggles;
        Editor.TextArea.TextView.InvalidateLayer(KnownLayer.Selection);

        RefreshProblemList();
        RefreshSourceGlyphs();
        return compilation;
    }

    /// <summary>Until the program runs, draws the UDGs that its DATA / POKE USR lines will define.</summary>
    private void RefreshSourceGlyphs()
    {
        if (_glyphSource != GlyphSource.Source || _analysis == null) return;
        var defaults = _emulator.DefaultUdgs();
        _glyphs.SetUdgs(UdgPreview.FromSource(_analysis, defaults) ?? defaults); // instant guess

        // Then run the program on a hidden Spectrum to get exactly what it defines.
        _udgPreviewCancel?.Cancel();
        if (_analysis.HasErrors || _analysis.Lines.Count == 0) return;
        var cancel = new CancellationTokenSource();
        _udgPreviewCancel = cancel;
        byte[] program = _analysis.ToProgramBytes();
        var boot = _emulator.BootState;
        Task.Run(() => UdgPreview.ByRunning(program, boot, cancel.Token), cancel.Token).ContinueWith(t =>
        {
            if (cancel.IsCancellationRequested || _glyphSource != GlyphSource.Source) return;
            if (t.Status == TaskStatus.RanToCompletion && t.Result is { } udgs) _glyphs.SetUdgs(udgs);
        }, TaskScheduler.FromCurrentSynchronizationContext());
    }

    private CancellationTokenSource? _udgPreviewCancel;

    private void RefreshProblemList()
    {
        var items = new List<ProblemItem>();
        if (_runtimeProblem != null) items.Add(_runtimeProblem);

        if (_analysis != null)
        {
            foreach (var d in _analysis.Diagnostics)
            {
                var line = _analysis.Lines.FirstOrDefault(l => l.SourceIndex == d.Line);
                items.Add(new ProblemItem(d.IsError ? "" : "", d.IsError ? ErrorBrush : WarningBrush,
                    line?.Number.ToString() ?? Loc.T($"(fila {d.Line + 1})", $"(row {d.Line + 1})"), d.Message, d.Line, d.Column, d.Length,
                    HelpForDiagnostic(d)));
            }
        }
        ProblemList.ItemsSource = items;

        int errors = _analysis?.Diagnostics.Count(d => d.IsError) ?? 0;
        int warnings = _analysis?.Diagnostics.Count(d => !d.IsError) ?? 0;
        string header = errors == 0 && warnings == 0
            ? Loc.T("Problemas de sintaxis: ninguno ✓", "Syntax problems: none ✓")
            : Loc.T($"Problemas: {errors} {(errors == 1 ? "error" : "errores")}, {warnings} {(warnings == 1 ? "aviso" : "avisos")}", $"Problems: {errors} {(errors == 1 ? "error" : "errors")}, {warnings} {(warnings == 1 ? "warning" : "warnings")}");
        if (_runtimeProblem != null) header += Loc.T("   ·   error en la última ejecución", "   ·   error in the last run");
        ProblemsHeader.Text = header;
    }

    private void ProblemList_MouseDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (ProblemList.SelectedItem is ProblemItem { SourceLine: >= 0 } p)
            GoToSource(p.SourceLine, p.Column, p.Length);
    }

    private void GoToSource(int sourceLine, int column, int length)
    {
        var document = Editor.Document;
        if (sourceLine + 1 > document.LineCount) return;
        var line = document.GetLineByNumber(sourceLine + 1);
        int offset = line.Offset + Math.Min(column, line.Length);
        Editor.Select(offset, Math.Min(length, line.EndOffset - offset));
        Editor.ScrollTo(sourceLine + 1, column + 1);
        Editor.Focus();
    }

    private void Editor_MouseHover(object sender, MouseEventArgs e)
    {
        var position = Editor.GetPositionFromPoint(e.GetPosition(Editor));
        if (position is null) return;
        int offset = Editor.Document.GetOffset(position.Value.Location);
        var hit = _squiggles.Squiggles.FirstOrDefault(s => offset >= s.Offset && offset <= s.Offset + s.Length);
        if (hit.Message is null) return;

        _editorToolTip.PlacementTarget = Editor;
        var tip = new StackPanel { MaxWidth = 560 };
        tip.Children.Add(new TextBlock { Text = (hit.IsError ? Loc.T("Error: ", "Error: ") : Loc.T("Aviso: ", "Warning: ")) + hit.Message, TextWrapping = TextWrapping.Wrap });
        int hitLine = Editor.Document.GetLocation(hit.Offset).Line - 1;
        var diagnostic = _analysis?.Diagnostics.FirstOrDefault(d => d.Line == hitLine && d.Message == hit.Message);
        if (diagnostic != null && HelpForDiagnostic(diagnostic) is { } helpId && BasicHelp.Instance.Find(helpId) is { } page)
        {
            tip.Children.Add(new TextBlock
            {
                Text = Loc.T($"Ayuda: {page.Title}  ·  F1 con el cursor en la palabra, o el botón ? de la lista de problemas", $"Help: {page.Title}  ·  F1 with the cursor on the word, or the ? button in the problem list"),
                Foreground = (Brush)FindResource("IconCyan"), Margin = new Thickness(0, 6, 0, 0), TextWrapping = TextWrapping.Wrap,
            });
        }
        _editorToolTip.Content = tip;
        _editorToolTip.IsOpen = true;
        e.Handled = true;
    }

    private void UpdateCaretText()
    {
        var caret = Editor.TextArea.Caret;
        CaretText.Text = Loc.T($"Fila {caret.Line}, Col {caret.Column}", $"Row {caret.Line}, Col {caret.Column}");
    }

    // ----- Files -------------------------------------------------------------------

    private void SetDocument(string text, string? path, string? suggestedName = null)
    {
        Editor.Text = text;
        Editor.ScrollToHome();
        Editor.CaretOffset = 0;
        _filePath = path;
        _suggestedName = suggestedName;
        _isDirty = suggestedName != null; // an imported program has not been saved yet
        _runtimeProblem = null;
        SetLineHighlight(null, null);
        ForgetSnapshot();
        _glyphSource = GlyphSource.Source;
        UpdateTitle();
        Analyze();
    }

    private void UpdateTitle()
    {
        string name = _filePath is not null ? Path.GetFileName(_filePath) : _suggestedName ?? Loc.T("Sin título.bas", "Untitled.bas");
        Title = $"{name}{(_isDirty ? " •" : "")} — {AppName}";
    }

    private void OpenPath(string path)
    {
        string extension = Path.GetExtension(path).ToLowerInvariant();
        if (extension is ".z80" or ".sna" or ".szx")
        {
            ImportSnapshot(path);
            return;
        }
        if (TapeFile.IsTapeExtension(extension))
        {
            OpenTape(path);
            return;
        }
        if (SpectrumArchive.IsArchiveExtension(extension))
        {
            OpenArchive(path);
            return;
        }
        try
        {
            SetDocument(File.ReadAllText(path), path);
            StatusText.Text = Loc.T($"Abierto {Path.GetFileName(path)}.", $"Opened {Path.GetFileName(path)}.");
            _recent.Add(path);
            RecentFiles.SaveSessionFile(path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo abrir el archivo:\n{ex.Message}", $"The file could not be opened:\n{ex.Message}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    // ----- Snapshots -------------------------------------------------------------

    private void ImportSnapshot_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (!ConfirmDiscardChanges()) return;
        var dialog = new OpenFileDialog { Filter = SnapshotFilter, Title = Loc.T("Importar snapshot o cinta de Spectrum", "Import a Spectrum snapshot or tape") };
        if (dialog.ShowDialog(this) != true) return;
        OpenPath(dialog.FileName);
    }

    // ----- Zip archives ------------------------------------------------------------

    /// <summary>
    /// Opens the snapshot or tape inside a .zip (game collections keep them that way). With several,
    /// a dialog shows them with the archive's screenshot and notes and asks which one.
    /// </summary>
    private void OpenArchive(string path)
    {
        SpectrumArchive archive;
        try
        {
            archive = SpectrumArchive.Load(path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or InvalidDataException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo abrir el .zip:\n{ex.Message}", $"The .zip could not be opened:\n{ex.Message}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
            return;
        }

        ArchiveProgram program;
        switch (archive.Programs.Count)
        {
            case 0:
                DarkMessageBox.Show(this, Loc.T($"{Path.GetFileName(path)} no contiene ningún snapshot (.z80, .sna, .szx) ni cinta (.tap, .tzx).", $"{Path.GetFileName(path)} does not contain any snapshot (.z80, .sna, .szx) or tape (.tap, .tzx)."),
                    AppName, MessageBoxButton.OK, MessageBoxImage.Information);
                return;
            case 1:
                program = archive.Programs[0];
                break;
            default:
                var dialog = new ArchiveDialog(archive, Path.GetFileName(path)) { Owner = this };
                if (dialog.ShowDialog() != true || dialog.Program is not { } chosen) return;
                program = chosen;
                break;
        }

        if (program.IsTape) OpenTape(path, program.FileName, () => TapeFile.Load(program.Data, program.Extension));
        else ImportSnapshot(path, program.FileName, () => SnapshotFile.Load(program.Data, program.Extension));
    }

    // ----- Tapes -------------------------------------------------------------------

    /// <summary>
    /// Puts a .tap/.tzx in the cassette player, shows its first BASIC program in the editor and
    /// starts loading it with LOAD "", like on the real machine.
    /// </summary>
    private void OpenTape(string path) => OpenTape(path, Path.GetFileName(path), () => TapeFile.Load(path));

    /// <param name="path">File opened (it goes to the recent list): the tape itself or the .zip that holds it.</param>
    /// <param name="fileName">Name of the tape.</param>
    private void OpenTape(string path, string fileName, Func<TapeFile> load)
    {
        TapeFile tape;
        try
        {
            tape = load();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or InvalidDataException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo leer la cinta:\n{ex.Message}", $"The tape could not be read:\n{ex.Message}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
            return;
        }

        // A tape with several programs (a compilation, a magazine's cassette...): ask which one.
        int start = 0;
        if (tape.Catalog().Count(e => e.Type == TapeEntryType.Program) > 1)
        {
            var dialog = new TapeBrowserDialog(tape, fileName, 0) { Owner = this };
            if (dialog.ShowDialog() != true) return;
            start = dialog.Block;
        }

        _recent.Add(path);
        MountTapeAt(tape, fileName, start);
    }

    /// <summary>Puts the tape head at a block, shows the program found from there in the editor and loads it.</summary>
    private void MountTapeAt(TapeFile tape, string fileName, int start)
    {
        var program = tape.FirstProgram(start);
        var listing = program != null ? TapeFile.Detokenize(program.Program) : null;
        bool hasBasic = listing is { LineCount: > 0 };
        string name = start > 0 && program is { Name.Length: > 0 } && program.Name.IndexOfAny(Path.GetInvalidFileNameChars()) < 0
            ? program.Name
            : Path.GetFileNameWithoutExtension(fileName);
        SetDocument(hasBasic ? listing!.Source : "10 ", null, name + ".bas");
        RecentFiles.SaveSessionFile(null);

        _tape = tape;
        _tapeName = fileName;
        _tapeStart = start;
        // F5 runs the BASIC of the editor in place of the tape's program: the tape goes on after it.
        _emulator.SetTape(tape, start, hasBasic ? program!.NextBlock : start);
        CommandManager.InvalidateRequerySuggested();
        LoadMountedTape();

        int blocks = tape.SignalBlockCount;
        string contents = Loc.T($"{tape.Format}, {blocks} {(blocks == 1 ? "bloque" : "bloques")}", $"{tape.Format}, {blocks} {(blocks == 1 ? "block" : "blocks")}");
        string basic = hasBasic
            ? Loc.T($"{listing!.LineCount} líneas de BASIC en el editor. F5 ejecuta ese BASIC (sus LOAD siguen leyendo de la cinta); Ctrl+F5 vuelve a cargar la cinta.", $"{listing!.LineCount} BASIC lines in the editor. F5 runs that BASIC (its LOADs keep reading from the tape); Ctrl+F5 loads the tape again.")
            : Loc.T("sin cargador BASIC. F5 o Ctrl+F5 la vuelven a cargar.", "no BASIC loader. F5 or Ctrl+F5 load it again.");
        StatusText.Text = Loc.T($"{fileName} cargándose con LOAD \"\" ({contents}): {basic}", $"{fileName} loading with LOAD \"\" ({contents}): {basic}");
    }

    private void BrowseTape_CanExecute(object sender, CanExecuteRoutedEventArgs e) => e.CanExecute = _tape != null;

    /// <summary>Opens the cheats dialog; the POKEs go into the running machine and it carries on.</summary>
    private void Pokes_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_isFullScreen) SetFullScreen(false);
        new PokeDialog(_emulator) { Owner = this }.ShowDialog();
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
    }

    /// <summary>Shows what the tape holds and loads it again from the position chosen.</summary>
    private void BrowseTape_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_tape is not { } tape) return;
        var dialog = new TapeBrowserDialog(tape, _tapeName, _tapeStart) { Owner = this };
        if (dialog.ShowDialog() != true || !ConfirmDiscardChanges()) return;
        MountTapeAt(tape, _tapeName, dialog.Block);
    }

    /// <summary>Restarts the Spectrum and loads the tape from its beginning, with the keyboard on the TV.</summary>
    private bool LoadMountedTape()
    {
        if (_tape == null) return false;
        if (_isFullScreen) SetFullScreen(false);
        _emulator.LoadTape();
        ApplyRunDirectives(BasicCompiler.Analyze(Editor.Text).Directives); // the editor holds the tape's BASIC
        _isRunning = false;
        _runningProgram = null;
        _glyphSource = GlyphSource.Memory;
        SetRuntimeProblem(null);
        SetLineHighlight(null, null);
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
        return true;
    }

    /// <summary>Loads a .z80/.sna/.szx, puts its BASIC program in the editor and prepares its memory.</summary>
    private void ImportSnapshot(string path) => ImportSnapshot(path, Path.GetFileName(path), () => SnapshotFile.Load(path));

    /// <param name="path">File opened (it goes to the recent list): the snapshot itself or the .zip that holds it.</param>
    /// <param name="fileName">Name of the snapshot.</param>
    private void ImportSnapshot(string path, string fileName, Func<SnapshotFile> load)
    {
        SnapshotFile snapshot;
        try
        {
            snapshot = load();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or InvalidDataException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo leer el snapshot:\n{ex.Message}", $"The snapshot could not be read:\n{ex.Message}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
            return;
        }

        _recent.Add(path);
        var listing = BasicDetokenizer.Detokenize(snapshot.Memory);
        string name = Path.GetFileNameWithoutExtension(fileName);
        SetDocument(listing.Source.Length > 0 ? listing.Source : "10 ", null, name + ".bas");
        RecentFiles.SaveSessionFile(null);

        _snapshot = snapshot;
        _snapshotName = fileName;
        // If the snapshot was saved before its program defined the UDGs (they are still the letters A-U),
        // work them out from the program like with a .bas file; otherwise show the snapshot's own.
        var snapshotUdgs = Spectrum48.ReadUdgs(snapshot.Memory);
        if (snapshotUdgs.AsSpan().SequenceEqual(_emulator.DefaultUdgs()))
        {
            _glyphSource = GlyphSource.Source;
            RefreshSourceGlyphs();
        }
        else
        {
            _glyphs.SetUdgs(snapshotUdgs);
            _glyphSource = GlyphSource.Snapshot;
        }
        int ramTop = snapshot.Memory[SystemVariables.RamTop] | snapshot.Memory[SystemVariables.RamTop + 1] << 8;
        bool reservesMemory = ramTop < DefaultRamTop;
        if (!snapshot.Is128K)
        {
            ramTop = _emulator.SetSnapshotMemory(snapshot.Memory) ?? ramTop;
            UseSnapshotMemoryItem.IsEnabled = true;
            UseSnapshotMemoryItem.IsChecked = reservesMemory;
        }
        CommandManager.InvalidateRequerySuggested();

        string basic = listing.LineCount == 0 ? Loc.T("sin BASIC (código máquina)", "no BASIC (machine code)") : Loc.T($"{listing.LineCount} líneas de BASIC en el editor", $"{listing.LineCount} BASIC lines in the editor");
        if (!snapshot.Is128K)
        {
            // Like any emulator: a 48K snapshot starts running straight away (games, machine code...).
            // Its BASIC stays in the editor; F5 runs that source, Ctrl+F5 restarts the snapshot.
            ResumeImportedSnapshot();
            StatusText.Text = Loc.T($"{fileName} en marcha ({snapshot.Format}, {basic}). ", $"{fileName} running ({snapshot.Format}, {basic}). ") +
                              (listing.LineCount == 0 ? Loc.T("F5 o Ctrl+F5 lo vuelven a empezar.", "F5 or Ctrl+F5 start it again.") : Loc.T("F5 ejecuta el BASIC del editor; Ctrl+F5 vuelve a empezar el snapshot.", "F5 runs the editor's BASIC; Ctrl+F5 starts the snapshot again.")) +
                              Loc.T(" Ctrl+F8 lo desensambla.", " Ctrl+F8 disassembles it.");
            return;
        }

        var report = new StringBuilder();
        report.AppendLine($"{fileName} ({snapshot.Format}, {snapshot.Hardware}): {basic}.");
        report.AppendLine(Loc.T("\nEs un snapshot de 128K y este emulador es de 48K: no se puede poner en marcha tal cual. ", "\nIt is a 128K snapshot and this emulator is a 48K: it cannot be started as it is. ") +
                          Loc.T("Puedes ver, editar y ejecutar su BASIC (si lo tiene), pero los juegos en código máquina de 128K no funcionarán.", "You can view, edit and run its BASIC (if it has any), but 128K machine code games will not work."));
        if (reservesMemory)
            report.AppendLine(Loc.T($"\nRAMTOP = {ramTop}: hay {65535 - ramTop} bytes reservados (código máquina, gráficos o datos).", $"\nRAMTOP = {ramTop}: there are {65535 - ramTop} reserved bytes (machine code, graphics or data)."));
        if (listing.Notes.Count > 0)
        {
            report.AppendLine(Loc.T("\nNotas:", "\nNotes:"));
            foreach (var note in listing.Notes) report.AppendLine("• " + note);
        }

        StatusText.Text = Loc.T($"Importado {fileName} (128K): {basic}.", $"Imported {fileName} (128K): {basic}.");
        DarkMessageBox.Show(this, report.ToString(), Loc.T("Snapshot de 128K", "128K snapshot"), MessageBoxButton.OK, MessageBoxImage.Information);
    }

    /// <summary>The imported 48K snapshot has no BASIC to run from the editor (only blank lines like "10 ").</summary>
    private bool SnapshotHasNoBasic(BasicCompilation compilation) =>
        _snapshot is { Is128K: false } && compilation.Lines.All(l => l.Tokens.Count == 0);

    private void ForgetSnapshot()
    {
        if (_tape != null)
        {
            _tape = null;
            _tapeLoading = false;
            _emulator.SetTape(null);
            CommandManager.InvalidateRequerySuggested();
        }
        if (_snapshot == null) return;
        _snapshot = null;
        _emulator.SetSnapshotMemory(null);
        UseSnapshotMemoryItem.IsChecked = false;
        UseSnapshotMemoryItem.IsEnabled = false;
        CommandManager.InvalidateRequerySuggested();
    }

    private void ResumeSnapshot_CanExecute(object sender, CanExecuteRoutedEventArgs e) =>
        e.CanExecute = _snapshot is { Is128K: false } || _tape != null;

    private void ResumeSnapshot_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (LoadMountedTape())
        {
            StatusText.Text = Loc.T("Cinta de vuelta en su posición: cargándola de nuevo con LOAD \"\". Ctrl+T elige otro programa.", "Tape rewound: loading it again with LOAD \"\". Ctrl+T chooses another program.");
            return;
        }
        if (!ResumeImportedSnapshot()) return;
        StatusText.Text = Loc.T("Snapshot reanudado tal y como se guardó.", "Snapshot resumed just as it was saved.");
        _glyphSource = GlyphSource.Memory;
    }

    /// <summary>Starts the imported 48K snapshot exactly as it was saved, with the keyboard on the TV.</summary>
    private bool ResumeImportedSnapshot()
    {
        if (_snapshot is not { Is128K: false } snapshot) return false;
        if (_isFullScreen) SetFullScreen(false);
        _emulator.ResumeSnapshot(snapshot.State with { Memory = (byte[])snapshot.Memory.Clone() });
        ApplyRunDirectives(BasicCompiler.Analyze(Editor.Text).Directives); // the editor holds the snapshot's BASIC
        _isRunning = false;
        _runningProgram = null;
        SetRuntimeProblem(null);
        SetLineHighlight(null, null);
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
        return true;
    }

    private bool ConfirmDiscardChanges()
    {
        if (!_isDirty) return true;
        var answer = DarkMessageBox.Show(this, Loc.T("¿Quieres guardar los cambios del programa actual?", "Do you want to save the changes to the current program?"), AppName,
            MessageBoxButton.YesNoCancel, MessageBoxImage.Question);
        return answer switch
        {
            MessageBoxResult.Yes => Save(_filePath),
            MessageBoxResult.No => true,
            _ => false,
        };
    }

    private void New_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (!ConfirmDiscardChanges()) return;
        SetDocument("10 ", null);
        RecentFiles.SaveSessionFile(null);
        Editor.CaretOffset = Editor.Document.TextLength;
        Editor.Focus();
    }

    private void Open_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (!ConfirmDiscardChanges()) return;
        ShowOpenDialog(null);
    }

    /// <summary>Asks for a file to open, starting in <paramref name="initialDirectory"/> when given.</summary>
    private void ShowOpenDialog(string? initialDirectory)
    {
        var dialog = new OpenFileDialog { Filter = OpenFilter, Title = Loc.T("Abrir programa BASIC, snapshot o cinta", "Open BASIC program, snapshot or tape") };
        if (initialDirectory is not null) dialog.InitialDirectory = initialDirectory;
        if (dialog.ShowDialog(this) == true) OpenPath(dialog.FileName);
    }

    private void CloseFile_CanExecute(object sender, CanExecuteRoutedEventArgs e) =>
        e.CanExecute = _filePath is not null || _suggestedName is not null || _isDirty || Editor.Document.TextLength > 0;

    private void CloseFile_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (!ConfirmDiscardChanges()) return;
        SetDocument(string.Empty, null);
        RecentFiles.SaveSessionFile(null);
        Editor.Focus();
    }

    private void Save_Executed(object sender, ExecutedRoutedEventArgs e) => Save(_filePath);

    private void SaveAs_Executed(object sender, ExecutedRoutedEventArgs e) => Save(null);

    private bool Save(string? path)
    {
        if (path is null)
        {
            var dialog = new SaveFileDialog
            {
                Filter = FileFilter,
                Title = Loc.T("Guardar programa BASIC", "Save BASIC program"),
                FileName = _filePath is not null ? Path.GetFileName(_filePath) : _suggestedName ?? Loc.T("programa.bas", "program.bas"),
                DefaultExt = ".bas",
            };
            if (dialog.ShowDialog(this) != true) return false;
            path = dialog.FileName;
        }

        try
        {
            File.WriteAllText(path, Editor.Text, new UTF8Encoding(false));
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo guardar el archivo:\n{ex.Message}", $"The file could not be saved:\n{ex.Message}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
            return false;
        }

        _filePath = path;
        _isDirty = false;
        UpdateTitle();
        StatusText.Text = Loc.T($"Guardado {Path.GetFileName(path)}.", $"Saved {Path.GetFileName(path)}.");
        _recent.Add(path);
        RecentFiles.SaveSessionFile(path);
        return true;
    }

    private void Window_Closing(object? sender, CancelEventArgs e)
    {
        if (!ConfirmDiscardChanges()) e.Cancel = true;
        else RecentFiles.SaveSessionFile(_filePath);
    }

    private void Exit_Click(object sender, RoutedEventArgs e) => Close();

    // ----- Settings and LLM assistant --------------------------------------------------

    private bool _assistantVisible;
    private const double AssistantWidth = 420;

    private void Settings_Click(object sender, RoutedEventArgs e) => OpenSettings(showLlm: false);

    private void Assistant_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        if (_isFullScreen) SetFullScreen(false);
        // Ctrl+Shift+A: opens the panel, or goes to its input box; from the input box it closes it.
        if (_assistantVisible && Chat.IsKeyboardFocusWithin) ShowAssistant(false);
        else ShowAssistant(true);
    }

    private void ShowAssistant(bool show)
    {
        _assistantVisible = show;
        LayoutAssistant(show);
        if (show)
        {
            Chat.RefreshConfig();
            Dispatcher.BeginInvoke(Chat.FocusInput, DispatcherPriority.Input);
        }
        else Editor.Focus();
    }

    private void LayoutAssistant(bool show)
    {
        var visibility = show ? Visibility.Visible : Visibility.Collapsed;
        if (show && ChatColumn.Width.Value == 0)
        {
            // Make room: the TV gives up width first, the editor keeps at least its minimum.
            if (TvColumn.Width.IsAbsolute && TvColumn.Width.Value > 460)
                TvColumn.Width = new GridLength(Math.Max(460, TvColumn.Width.Value - AssistantWidth / 2));
            ChatColumn.Width = new GridLength(AssistantWidth);
            ChatColumn.MinWidth = 300;
            ChatSplitterColumn.Width = new GridLength(5);
        }
        else if (!show)
        {
            ChatColumn.MinWidth = 0;
            ChatColumn.Width = new GridLength(0);
            ChatSplitterColumn.Width = new GridLength(0);
        }
        Chat.Visibility = visibility;
        ChatSplitter.Visibility = visibility;
    }

    string IAssistantHost.Source => Editor.Text;

    string? IAssistantHost.Selection => Editor.SelectionLength > 0 ? Editor.SelectedText : null;

    string? IAssistantHost.LastRuntimeError =>
        _runtimeProblem is { } p ? Loc.T($"línea {p.BasicLine}: {p.Message}", $"line {p.BasicLine}: {p.Message}") : null;

    void IAssistantHost.ApplySource(string newSource, int changeCount)
    {
        var document = Editor.Document;
        int caret = Editor.CaretOffset;
        double scroll = Editor.VerticalOffset;
        // One replacement = one step of Ctrl+Z.
        document.Replace(0, document.TextLength, newSource);
        Editor.CaretOffset = Math.Min(caret, document.TextLength);
        Editor.ScrollToVerticalOffset(scroll);
        StatusText.Text = changeCount == 1
            ? Loc.T("El asistente ha cambiado 1 línea (Ctrl+Z en el editor lo deshace).", "The assistant has changed 1 line (Ctrl+Z in the editor undoes it).")
            : Loc.T($"El asistente ha cambiado {changeCount} líneas (Ctrl+Z en el editor lo deshace).", $"The assistant has changed {changeCount} lines (Ctrl+Z in the editor undoes it).");
    }

    bool IAssistantHost.OpenSettings() => OpenSettings(showLlm: true);

    private bool OpenSettings(bool showLlm)
    {
        var window = new SettingsWindow(_options, _audio.IsAvailable, showLlm) { Owner = this };
        bool saved = window.ShowDialog() == true;
        if (saved)
        {
            Chat.RefreshConfig();
            StatusText.Text = Loc.T("Configuración guardada.", "Settings saved.");
            ApplyOptions(window.Options);
            if (window.LanguageChanged) OfferRestart();
        }
        return saved;
    }

    /// <summary>The language is applied at start-up: offers to restart now (closing asks to save the program first).</summary>
    private void OfferRestart()
    {
        // Asked in the new language, which is the one the user has just chosen.
        bool english = !Loc.IsEnglish;
        var answer = DarkMessageBox.Show(this,
            english ? "The language will change when ZX Developer restarts. Restart now?"
                    : "El idioma cambiará al reiniciar ZX Developer. ¿Reiniciar ahora?",
            AppName, MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (answer != MessageBoxResult.Yes || Environment.ProcessPath is not { } exe) return;

        EventHandler restart = (_, _) => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(exe) { UseShellExecute = false });
        Closed += restart;
        Close();
        if (IsLoaded) Closed -= restart; // closing was cancelled
    }

    void IAssistantHost.CloseAssistant() => ShowAssistant(false);

    // ----- Recent files ------------------------------------------------------------

    private void RecentMenu_SubmenuOpened(object sender, RoutedEventArgs e)
    {
        if (e.OriginalSource != RecentMenu) return; // ignore events bubbling from child items
        RecentMenu.Items.Clear();
        if (_recent.Paths.Count == 0)
        {
            RecentMenu.Items.Add(new MenuItem { Header = Loc.T("(ninguno)", "(none)"), IsEnabled = false });
            return;
        }

        for (int i = 0; i < _recent.Paths.Count; i++)
        {
            string path = _recent.Paths[i];
            // "_1" gives each entry an access key; underscores in names are doubled so they show.
            string number = i < 9 ? $"_{i + 1}" : "1_0";
            var item = new MenuItem
            {
                Header = $"{number}  {Path.GetFileName(path).Replace("_", "__")}",
                ToolTip = path,
                InputGestureText = ShortenDirectory(Path.GetDirectoryName(path) ?? ""),
                IsEnabled = File.Exists(path),
            };
            item.Click += (_, _) => OpenRecent(path);
            RecentMenu.Items.Add(item);
        }
        RecentMenu.Items.Add(new Separator());
        var clear = new MenuItem { Header = Loc.T("_Borrar la lista", "_Clear the list") };
        clear.Click += (_, _) => _recent.Clear();
        RecentMenu.Items.Add(clear);
    }

    // ----- Examples (samples folder installed with the program) -------------------------

    /// <summary>The example programs, copied next to the program (see the project file).</summary>
    private static string SamplesFolder => Path.Combine(AppContext.BaseDirectory, "samples");

    /// <summary>True for a file in the samples folder or in one of its subfolders (one per example).</summary>
    private static bool IsSample(string path)
    {
        string root = Path.TrimEndingDirectorySeparator(SamplesFolder) + Path.DirectorySeparatorChar;
        return Path.GetFullPath(path).StartsWith(root, StringComparison.OrdinalIgnoreCase);
    }

    private void OpenSample_Click(object sender, RoutedEventArgs e)
    {
        if (!ConfirmDiscardChanges()) return;
        var dialog = new OpenFileDialog
        {
            Filter = Loc.T("Ejemplos (*.bas;*.asm)|*.bas;*.asm|Programas BASIC (*.bas)|*.bas|Ensamblador Z80 (*.asm)|*.asm|Todos los archivos (*.*)|*.*",
                "Examples (*.bas;*.asm)|*.bas;*.asm|BASIC programs (*.bas)|*.bas|Z80 assembler (*.asm)|*.asm|All files (*.*)|*.*"),
            Title = Loc.T("Abrir un ejemplo", "Open an example"),
            InitialDirectory = Directory.Exists(SamplesFolder) ? SamplesFolder : null,
        };
        if (dialog.ShowDialog(this) != true) return;
        string path = dialog.FileName;
        if (IsSample(path)) OpenSample(path); // an untitled copy: the installed one stays as it was
        else if (Path.GetExtension(path).Equals(".asm", StringComparison.OrdinalIgnoreCase))
        {
            OpenAssembler("editor");
            _asmWindow?.OpenFile(path);
        }
        else OpenPath(path);
    }

    /// <summary>
    /// Opens an example as an untitled copy: the installed one is usually read-only (Program Files) and
    /// stays as it was, so saving asks where, proposing the example's name.
    /// </summary>
    private void OpenSample(string path)
    {
        string text, name = Path.GetFileName(path);
        try
        {
            text = File.ReadAllText(path);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo abrir el ejemplo:\n{ex.Message}", $"The example could not be opened:\n{ex.Message}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
            return;
        }

        if (Path.GetExtension(path).Equals(".asm", StringComparison.OrdinalIgnoreCase))
        {
            OpenAssembler("editor");
            _asmWindow?.ShowSource(text,
                Loc.T($"Ejemplo {name}: F7 lo ensambla y F5 lo ejecuta en el Spectrum. Al guardarlo se pedirá dónde.",
                    $"Example {name}: F7 assembles it and F5 runs it on the Spectrum. Saving it asks where."), name);
            return;
        }

        SetDocument(text, null, name);
        _isDirty = false; // an untouched example has nothing to save
        UpdateTitle();
        StatusText.Text = Loc.T($"Ejemplo {name}: pulsa F5 para ejecutarlo. Al guardarlo se pedirá dónde, para no tocar el original.",
            $"Example {name}: press F5 to run it. Saving it asks where, so the original is left as it is.");
        Editor.Focus();
    }

    private void OpenRecent(string path)
    {
        if (!File.Exists(path))
        {
            _recent.Remove(path);
            DarkMessageBox.Show(this, Loc.T($"El archivo ya no existe:\n{path}", $"The file no longer exists:\n{path}"), AppName, MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }
        if (!ConfirmDiscardChanges()) return;
        OpenPath(path);
    }

    /// <summary>Lists the folders of the recent files (newest first); each one opens the Open dialog there.</summary>
    private void RecentFoldersMenu_SubmenuOpened(object sender, RoutedEventArgs e)
    {
        if (e.OriginalSource != RecentFoldersMenu) return; // ignore events bubbling from child items
        RecentFoldersMenu.Items.Clear();
        var folders = _recent.Paths
            .Select(Path.GetDirectoryName)
            .OfType<string>()
            .Where(d => d.Length > 0)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();
        if (folders.Count == 0)
        {
            RecentFoldersMenu.Items.Add(new MenuItem { Header = Loc.T("(ninguna)", "(none)"), IsEnabled = false });
            return;
        }

        for (int i = 0; i < folders.Count; i++)
        {
            string folder = folders[i];
            string name = Path.GetFileName(folder.TrimEnd(Path.DirectorySeparatorChar));
            if (name.Length == 0) name = folder; // drive root
            string number = i < 9 ? $"_{i + 1}" : "1_0";
            var item = new MenuItem
            {
                Header = $"{number}  {name.Replace("_", "__")}",
                ToolTip = folder,
                InputGestureText = ShortenDirectory(folder),
                IsEnabled = Directory.Exists(folder),
            };
            item.Click += (_, _) => OpenRecentFolder(folder);
            RecentFoldersMenu.Items.Add(item);
        }
    }

    private void OpenRecentFolder(string folder)
    {
        if (!Directory.Exists(folder))
        {
            DarkMessageBox.Show(this, Loc.T($"La carpeta ya no existe:\n{folder}", $"The folder no longer exists:\n{folder}"), AppName, MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }
        if (!ConfirmDiscardChanges()) return;
        ShowOpenDialog(folder);
    }

    private static string ShortenDirectory(string directory) =>
        directory.Length <= 40 ? directory : "…" + directory[^39..];

    // ----- Help --------------------------------------------------------------------

    private void HelpKeyboard_Click(object sender, RoutedEventArgs e) =>
        new KeyboardHelpWindow(EditorHelpText) { Owner = this }.Show();

    private void HelpJoystick_Click(object sender, RoutedEventArgs e) =>
        new JoystickHelpWindow(_emulator.Joystick) { Owner = this }.Show();

    private static string EditorHelpText => Loc.IsEnglish ? EditorHelpEnglish : EditorHelpSpanish;

    private const string EditorHelpEnglish = """
        EDITOR
        • Every line starts with its number (1-9999). Keywords can be typed in small letters.
        • GOTO / GO TO and GOSUB / GO SUB are the same.
        • F5 runs, Shift+F5 stops (BREAK), Ctrl+Shift+F5 resets the Spectrum.
        • Errors are underlined as you type; hover the mouse over them to see the details.

        SPECIAL CHARACTERS IN STRINGS AND REM
        • \a … \u   user defined graphics (UDG)
        • \:: \'' \.. \': …   block graphics (left and right half)
        • \*   ©      £   pound      \{n}   code n (0-255)      \\   backslash
        """;

    private const string EditorHelpSpanish = """
        EDITOR
        • Cada línea empieza por su número (1-9999). Las palabras clave pueden ir en minúsculas.
        • GOTO / GO TO y GOSUB / GO SUB son equivalentes.
        • F5 ejecuta, Mayús+F5 detiene (BREAK), Ctrl+Mayús+F5 reinicia el Spectrum.
        • Los errores se subrayan mientras escribes; pasa el ratón por encima para ver el detalle.

        CARACTERES ESPECIALES EN CADENAS Y REM
        • \a … \u   gráficos definidos por el usuario (UDG)
        • \:: \'' \.. \': …   gráficos de bloque (mitad izquierda y derecha)
        • \*   ©      £   libra      \{n}   código n (0-255)      \\   barra invertida
        """;

    // ----- BASIC reference (F1) ---------------------------------------------------------

    private HelpBrowserWindow? _helpWindow;

    /// <summary>F1: help for the word under the caret, or the reference's home page.</summary>
    private void Help_Executed(object sender, ExecutedRoutedEventArgs e)
    {
        string? target = null;
        if (Editor.TextArea.IsKeyboardFocusWithin)
        {
            var caret = Editor.TextArea.Caret;
            target = HelpTargetAt(caret.Line - 1, caret.Column - 1);
        }
        OpenHelp(target);
    }

    private void ProblemHelp_Click(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement { DataContext: ProblemItem { HelpId: { } id } }) OpenHelp(id);
    }

    private void OpenHelp(string? id)
    {
        if (_isFullScreen) SetFullScreen(false);
        if (_helpWindow is not { IsLoaded: true })
        {
            _helpWindow = new HelpBrowserWindow(this) { Owner = this };
            _helpWindow.Closed += (_, _) => _helpWindow = null;
            _helpWindow.Show();
        }
        _helpWindow.Activate();
        _helpWindow.ShowPage(id ?? HelpBrowserWindow.HomeId);
    }

    /// <summary>
    /// The help page for a position of the source: the keyword there, the statement it belongs to,
    /// or a concept (line numbers, variables, strings, graphics).
    /// </summary>
    /// <param name="statementFirst">Prefer the command of the statement (for problems) over the exact word.</param>
    private string? HelpTargetAt(int sourceLine, int column, bool statementFirst = false)
    {
        if (sourceLine < 0 || sourceLine + 1 > Editor.Document.LineCount) return null;
        string text = Editor.Document.GetText(Editor.Document.GetLineByNumber(sourceLine + 1));
        var help = BasicHelp.Instance;

        int i = 0;
        while (i < text.Length && text[i] is ' ' or '\t') i++;
        int numberStart = i;
        while (i < text.Length && char.IsAsciiDigit(text[i])) i++;
        if (i == numberStart || column < i) return "lineas";

        var tokens = BasicLexer.Lex(text, i, 0, []);
        if (statementFirst && StatementCommandAt(tokens, column) is { } statementHelp) return statementHelp;

        var token = tokens.FirstOrDefault(t => column >= t.Start && column < t.End)
                    ?? tokens.LastOrDefault(t => t.End == column && t.Kind != BasicTokenKind.Symbol);
        switch (token?.Kind)
        {
            case BasicTokenKind.Keyword:
                return help.ForKeyword(BasicKeywords.NameOf(token.Code))?.Id;
            case BasicTokenKind.Identifier:
                return token.IsStringIdentifier ? "cadenas" : "variables";
            case BasicTokenKind.String:
                return text.IndexOf('\\', token.Start, token.Length) >= 0 ? "graficos" : "cadenas";
            case BasicTokenKind.RemText:
                return "rem";
        }

        // Numbers and symbols: the command of the statement they belong to.
        return StatementCommandAt(tokens, column);
    }

    /// <summary>Help page of the command that starts the statement containing <paramref name="column"/>.</summary>
    private static string? StatementCommandAt(List<BasicToken> tokens, int column)
    {
        string? command = null;
        bool statementStart = true;
        foreach (var t in tokens)
        {
            if (t.Start > column) break;
            if (t.IsSymbol(':')) { statementStart = true; command = null; continue; }
            if (statementStart && t.Kind == BasicTokenKind.Keyword) command = BasicKeywords.NameOf(t.Code);
            statementStart = t.IsKeyword(BasicKeywords.Then);
        }
        return command != null ? BasicHelp.Instance.ForKeyword(command)?.Id : null;
    }

    /// <summary>Help page for a syntax problem: a few messages point to a concept, the rest to the statement.</summary>
    private string? HelpForDiagnostic(Diagnostic d) => d.Message switch
    {
        var m when m.Contains("Falta LET", StringComparison.Ordinal) || m.Contains("LET is missing", StringComparison.Ordinal) => "let",
        var m when m.Contains("THEN GO TO", StringComparison.Ordinal) => "if",
        var m when m.Contains("número de línea", StringComparison.OrdinalIgnoreCase) || m.Contains("line number", StringComparison.OrdinalIgnoreCase) => "lineas",
        var m when m.Contains("Cadena sin cerrar", StringComparison.Ordinal) || m.Contains("Unterminated string", StringComparison.Ordinal) => "cadenas",
        var m when m.Contains("escape", StringComparison.OrdinalIgnoreCase) => "graficos",
        var m when m.Contains(RunDirectives.Prefix, StringComparison.Ordinal) => "velocidad",
        _ => HelpTargetAt(d.Line, d.Column, statementFirst: true),
    };

    void IHelpHost.RunExample(string code)
    {
        var compilation = BasicCompiler.Analyze(code);
        if (compilation.HasErrors)
        {
            StatusText.Text = Loc.T("El ejemplo tiene errores y no se puede ejecutar.", "The example has errors and cannot be run.");
            return;
        }
        if (_isFullScreen) SetFullScreen(false);
        _emulator.RunProgram(compilation.ToProgramBytes());
        _runningProgram = null;
        ApplyRunDirectives(compilation.Directives);
        _runningExample = true;
        _isRunning = true;
        _glyphSource = GlyphSource.Memory;
        StatusText.Text = Loc.T("Ejecutando un ejemplo de la ayuda (tu programa no se ha tocado)…", "Running an example from the help (your program has not been touched)…");
        Activate();
        TvFrame.Focus();
        Keyboard.Focus(TvFrame);
    }

    void IHelpHost.OpenBasicManual() => OpenManualFile("spectrum-48k-basic.pdf");

    /// <summary>Opens a manual from the Manuales folder with the system's PDF viewer.</summary>
    private void OpenManual_Click(object sender, RoutedEventArgs e)
    {
        if (sender is FrameworkElement { Tag: string fileName }) OpenManualFile(fileName);
    }

    private void OpenManualFile(string fileName)
    {
        string path = Path.Combine(AppContext.BaseDirectory, "Manuales", fileName);
        if (!File.Exists(path))
        {
            DarkMessageBox.Show(this, Loc.T($"No se encuentra el manual:\n{path}", $"The manual cannot be found:\n{path}"), AppName, MessageBoxButton.OK, MessageBoxImage.Error);
            return;
        }
        try
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(path) { UseShellExecute = true });
        }
        catch (Exception ex)
        {
            DarkMessageBox.Show(this, Loc.T($"No se pudo abrir el manual (¿hay un lector de PDF instalado?):\n{ex.Message}", $"The manual could not be opened (is a PDF reader installed?):\n{ex.Message}"),
                AppName, MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private void About_Click(object sender, RoutedEventArgs e) =>
        new AboutWindow($"{AppName} {AppVersion}") { Owner = this }.ShowDialog();
}

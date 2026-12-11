using System.Windows.Input;

namespace ZxSpectrum.Ide;

public static class IdeCommands
{
    public static readonly RoutedUICommand Run = new(Loc.T("Ejecutar", "Run"), nameof(Run), typeof(IdeCommands),
        [new KeyGesture(Key.F5)]);

    public static readonly RoutedUICommand Break = new(Loc.T("Detener (BREAK)", "Stop (BREAK)"), nameof(Break), typeof(IdeCommands),
        [new KeyGesture(Key.F5, ModifierKeys.Shift)]);

    public static readonly RoutedUICommand Reset = new(Loc.T("Reiniciar", "Reset"), nameof(Reset), typeof(IdeCommands),
        [new KeyGesture(Key.F5, ModifierKeys.Control | ModifierKeys.Shift)]);

    public static readonly RoutedUICommand ImportSnapshot = new(Loc.T("Importar snapshot", "Import snapshot"), nameof(ImportSnapshot), typeof(IdeCommands),
        [new KeyGesture(Key.I, ModifierKeys.Control)]);

    public static readonly RoutedUICommand ResumeSnapshot = new(Loc.T("Reanudar snapshot", "Resume snapshot"), nameof(ResumeSnapshot), typeof(IdeCommands),
        [new KeyGesture(Key.F5, ModifierKeys.Control)]);

    public static readonly RoutedUICommand DisassembleSnapshot = new(Loc.T("Desensamblar el snapshot", "Disassemble the snapshot"), nameof(DisassembleSnapshot), typeof(IdeCommands),
        [new KeyGesture(Key.F8, ModifierKeys.Control)]);

    public static readonly RoutedUICommand BrowseTape = new(Loc.T("Contenido de la cinta", "Tape contents"), nameof(BrowseTape), typeof(IdeCommands),
        [new KeyGesture(Key.T, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Pokes = new(Loc.T("Introducir POKEs", "Enter POKEs"), nameof(Pokes), typeof(IdeCommands),
        [new KeyGesture(Key.F9)]); // not Ctrl+key: on the TV Ctrl is SYMBOL SHIFT

    public static readonly RoutedUICommand ToggleSound = new(Loc.T("Activar o desactivar el sonido", "Turn the sound on or off"), nameof(ToggleSound), typeof(IdeCommands),
        [new KeyGesture(Key.F12)]); // not Ctrl+key: on the TV Ctrl is SYMBOL SHIFT

    public static readonly RoutedUICommand FullScreen = new(Loc.T("Pantalla completa", "Full screen"), nameof(FullScreen), typeof(IdeCommands),
        [new KeyGesture(Key.F11), new KeyGesture(Key.Enter, ModifierKeys.Alt)]);

    public static readonly RoutedUICommand UdgEditor = new(Loc.T("Editor de gráficos UDG", "UDG Editor"), nameof(UdgEditor), typeof(IdeCommands),
        [new KeyGesture(Key.F7)]);

    public static readonly RoutedUICommand Find = new(Loc.T("Buscar", "Find"), nameof(Find), typeof(IdeCommands),
        [new KeyGesture(Key.F, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Replace = new(Loc.T("Reemplazar", "Replace"), nameof(Replace), typeof(IdeCommands),
        [new KeyGesture(Key.H, ModifierKeys.Control)]);

    public static readonly RoutedUICommand FindNext = new(Loc.T("Buscar siguiente", "Find next"), nameof(FindNext), typeof(IdeCommands),
        [new KeyGesture(Key.F3)]);

    public static readonly RoutedUICommand FindPrevious = new(Loc.T("Buscar anterior", "Find previous"), nameof(FindPrevious), typeof(IdeCommands),
        [new KeyGesture(Key.F3, ModifierKeys.Shift)]);

    public static readonly RoutedUICommand GoToStart = new(Loc.T("Ir al principio", "Go to start"), nameof(GoToStart), typeof(IdeCommands),
        [new KeyGesture(Key.Home, ModifierKeys.Control)]);

    public static readonly RoutedUICommand GoToEnd = new(Loc.T("Ir al final", "Go to end"), nameof(GoToEnd), typeof(IdeCommands),
        [new KeyGesture(Key.End, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Renumber = new(Loc.T("Renumerar líneas", "Renumber lines"), nameof(Renumber), typeof(IdeCommands),
        [new KeyGesture(Key.R, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Assembler = new(Loc.T("Ensamblador Z80", "Z80 Assembler"), nameof(Assembler), typeof(IdeCommands),
        [new KeyGesture(Key.F8)]);

    public static readonly RoutedUICommand Assistant = new(Loc.T("Asistente LLM", "LLM Assistant"), nameof(Assistant), typeof(IdeCommands),
        [new KeyGesture(Key.A, ModifierKeys.Control | ModifierKeys.Shift)]);

    public static readonly RoutedUICommand FocusTv = new(Loc.T("Pantalla", "Screen"), nameof(FocusTv), typeof(IdeCommands),
        [new KeyGesture(Key.F6)]);

    public static readonly RoutedUICommand FocusEditor = new("Editor", nameof(FocusEditor), typeof(IdeCommands),
        [new KeyGesture(Key.F6, ModifierKeys.Shift)]);
}

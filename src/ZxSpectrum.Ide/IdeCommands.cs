using System.Windows.Input;

namespace ZxSpectrum.Ide;

public static class IdeCommands
{
    public static readonly RoutedUICommand Run = new("Ejecutar", nameof(Run), typeof(IdeCommands),
        [new KeyGesture(Key.F5)]);

    public static readonly RoutedUICommand Break = new("Detener (BREAK)", nameof(Break), typeof(IdeCommands),
        [new KeyGesture(Key.F5, ModifierKeys.Shift)]);

    public static readonly RoutedUICommand Reset = new("Reiniciar", nameof(Reset), typeof(IdeCommands),
        [new KeyGesture(Key.F5, ModifierKeys.Control | ModifierKeys.Shift)]);

    public static readonly RoutedUICommand ImportSnapshot = new("Importar snapshot", nameof(ImportSnapshot), typeof(IdeCommands),
        [new KeyGesture(Key.I, ModifierKeys.Control)]);

    public static readonly RoutedUICommand ResumeSnapshot = new("Reanudar snapshot", nameof(ResumeSnapshot), typeof(IdeCommands),
        [new KeyGesture(Key.F5, ModifierKeys.Control)]);

    public static readonly RoutedUICommand DisassembleSnapshot = new("Desensamblar el snapshot", nameof(DisassembleSnapshot), typeof(IdeCommands),
        [new KeyGesture(Key.F8, ModifierKeys.Control)]);

    public static readonly RoutedUICommand BrowseTape = new("Contenido de la cinta", nameof(BrowseTape), typeof(IdeCommands),
        [new KeyGesture(Key.T, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Pokes = new("Introducir POKEs", nameof(Pokes), typeof(IdeCommands),
        [new KeyGesture(Key.F9)]); // not Ctrl+key: on the TV Ctrl is SYMBOL SHIFT

    public static readonly RoutedUICommand FullScreen = new("Pantalla completa", nameof(FullScreen), typeof(IdeCommands),
        [new KeyGesture(Key.F11), new KeyGesture(Key.Enter, ModifierKeys.Alt)]);

    public static readonly RoutedUICommand UdgEditor = new("Editor de gráficos UDG", nameof(UdgEditor), typeof(IdeCommands),
        [new KeyGesture(Key.F7)]);

    public static readonly RoutedUICommand Find = new("Buscar", nameof(Find), typeof(IdeCommands),
        [new KeyGesture(Key.F, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Replace = new("Reemplazar", nameof(Replace), typeof(IdeCommands),
        [new KeyGesture(Key.H, ModifierKeys.Control)]);

    public static readonly RoutedUICommand FindNext = new("Buscar siguiente", nameof(FindNext), typeof(IdeCommands),
        [new KeyGesture(Key.F3)]);

    public static readonly RoutedUICommand FindPrevious = new("Buscar anterior", nameof(FindPrevious), typeof(IdeCommands),
        [new KeyGesture(Key.F3, ModifierKeys.Shift)]);

    public static readonly RoutedUICommand GoToStart = new("Ir al principio", nameof(GoToStart), typeof(IdeCommands),
        [new KeyGesture(Key.Home, ModifierKeys.Control)]);

    public static readonly RoutedUICommand GoToEnd = new("Ir al final", nameof(GoToEnd), typeof(IdeCommands),
        [new KeyGesture(Key.End, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Renumber = new("Renumerar líneas", nameof(Renumber), typeof(IdeCommands),
        [new KeyGesture(Key.R, ModifierKeys.Control)]);

    public static readonly RoutedUICommand Assembler = new("Ensamblador Z80", nameof(Assembler), typeof(IdeCommands),
        [new KeyGesture(Key.F8)]);

    public static readonly RoutedUICommand Assistant = new("Asistente LLM", nameof(Assistant), typeof(IdeCommands),
        [new KeyGesture(Key.A, ModifierKeys.Control | ModifierKeys.Shift)]);

    public static readonly RoutedUICommand FocusTv = new("Pantalla", nameof(FocusTv), typeof(IdeCommands),
        [new KeyGesture(Key.F6)]);

    public static readonly RoutedUICommand FocusEditor = new("Editor", nameof(FocusEditor), typeof(IdeCommands),
        [new KeyGesture(Key.F6, ModifierKeys.Shift)]);
}

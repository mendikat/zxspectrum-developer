using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Ide.Emulation;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>
/// Explains the joystick emulation with a drawing of a joystick plugged into a Kempston interface.
/// Yellow labels show the PC key for each direction; pressing them moves the drawn stick.
/// </summary>
public partial class JoystickHelpWindow : Window
{
    private const double StickPivotX = 330, StickPivotY = 345;

    private static readonly Brush StickerBrush = Frozen(Color.FromRgb(0xF7, 0xDF, 0x6E));
    private static readonly Brush StickerEdge = Frozen(Color.FromRgb(0xC9, 0xA8, 0x2C));
    private static readonly Brush StickerText = Frozen(Color.FromRgb(0x3A, 0x2E, 0x00));
    private static readonly Brush ArrowIdle = Frozen(Color.FromRgb(0x6A, 0x6A, 0x74));
    private static readonly Brush ArrowActive = Frozen(Color.FromRgb(0x3D, 0xD6, 0x6B));
    private static readonly FontFamily StickerFont = new("Segoe Print, Comic Sans MS, Segoe UI");

    private readonly Dictionary<JoystickInput, TextBlock> _arrows = [];
    private readonly RotateTransform _stickTilt = new(0, StickPivotX, StickPivotY);
    private readonly ScaleTransform _stickDepth = new(1, 1, StickPivotX, StickPivotY);
    private readonly TranslateTransform _firePress = new();
    private Ellipse _fireTop = null!;
    private Brush _fireIdle = null!;
    private JoystickInput _held;

    public JoystickHelpWindow(JoystickType current)
    {
        InitializeComponent();
        CurrentMode.Text = current switch
        {
            JoystickType.None => Loc.T("Ahora mismo no hay joystick conectado (Archivo → Configuración → Joystick → Ninguno): las flechas son los cursores del Spectrum.", "No joystick is connected right now (File → Settings → Joystick → None): the arrows are the Spectrum cursors."),
            JoystickType.Kempston => Loc.T("Joystick conectado ahora: Kempston.", "Joystick connected now: Kempston."),
            JoystickType.Sinclair1 => Loc.T("Joystick conectado ahora: Sinclair 1 (teclas 6 7 8 9 0).", "Joystick connected now: Sinclair 1 (keys 6 7 8 9 0)."),
            JoystickType.Cursor => Loc.T("Joystick conectado ahora: Cursor (teclas 5 6 7 8 0).", "Joystick connected now: Cursor (keys 5 6 7 8 0)."),
            _ => Loc.T("Joystick conectado ahora: Sinclair 2 (teclas 1 2 3 4 5).", "Joystick connected now: Sinclair 2 (keys 1 2 3 4 5)."),
        };
        DrawInterface();
        DrawJoystick();
        Deactivated += (_, _) => SetHeld(JoystickInput.None);
    }

    // ----- Live preview ----------------------------------------------------------

    private void Window_KeyDown(object sender, KeyEventArgs e)
    {
        var input = KeyboardMapper.JoystickInputFor(e.Key == Key.System ? e.SystemKey : e.Key);
        if (input == JoystickInput.None) return;
        SetHeld(_held | input);
        e.Handled = true;
    }

    private void Window_KeyUp(object sender, KeyEventArgs e)
    {
        var input = KeyboardMapper.JoystickInputFor(e.Key == Key.System ? e.SystemKey : e.Key);
        if (input == JoystickInput.None) return;
        SetHeld(_held & ~input);
        e.Handled = true;
    }

    private void SetHeld(JoystickInput held)
    {
        _held = held;
        foreach (var (input, arrow) in _arrows)
            arrow.Foreground = (held & input) != 0 ? ArrowActive : ArrowIdle;

        _stickTilt.Angle = ((held & JoystickInput.Right) != 0 ? 14 : 0) - ((held & JoystickInput.Left) != 0 ? 14 : 0);
        // Pushing away from you makes the stick look shorter, pulling it makes it look longer.
        _stickDepth.ScaleY = (held & JoystickInput.Up) != 0 ? 0.88 : (held & JoystickInput.Down) != 0 ? 1.07 : 1;

        bool fire = (held & JoystickInput.Fire) != 0;
        _fireTop.Fill = fire ? Frozen(Color.FromRgb(0xFF, 0x9A, 0x8A)) : _fireIdle;
        _firePress.Y = fire ? 4 : 0;
    }

    // ----- Drawing -----------------------------------------------------------------

    private void DrawJoystick()
    {
        // Shadow and base.
        Place(new Ellipse { Width = 420, Height = 50, Fill = new SolidColorBrush(Color.FromArgb(0x90, 0, 0, 0)) }, 120, 425);
        Place(new Border
        {
            Width = 360, Height = 110, CornerRadius = new CornerRadius(34),
            Background = Frozen(Color.FromRgb(0x14, 0x14, 0x18)),
        }, 150, 330);
        Place(new Border
        {
            Width = 360, Height = 110, CornerRadius = new CornerRadius(34),
            Background = new LinearGradientBrush(Color.FromRgb(0x4A, 0x4A, 0x54), Color.FromRgb(0x26, 0x26, 0x2C), 90),
            BorderBrush = Frozen(Color.FromRgb(0x5A, 0x5A, 0x64)), BorderThickness = new Thickness(1.5),
        }, 150, 300);

        // Fire button on the base.
        var fire = new Canvas { RenderTransform = _firePress };
        var fireSide = new Ellipse { Width = 66, Height = 30, Fill = Frozen(Color.FromRgb(0x7A, 0x0E, 0x0E)) };
        Canvas.SetTop(fireSide, 9);
        fire.Children.Add(fireSide);
        _fireIdle = new RadialGradientBrush(Color.FromRgb(0xFF, 0x6A, 0x5A), Color.FromRgb(0xC0, 0x18, 0x18))
        {
            GradientOrigin = new Point(0.35, 0.3),
        };
        _fireTop = new Ellipse { Width = 66, Height = 30, Fill = _fireIdle, Stroke = Frozen(Color.FromRgb(0x5A, 0x08, 0x08)) };
        fire.Children.Add(_fireTop);
        Place(fire, 182, 318);

        // Socket and stick (shaft + ball), tilted when a direction is held.
        Place(new Ellipse { Width = 96, Height = 34, Fill = Frozen(Color.FromRgb(0x0C, 0x0C, 0x0E)) }, 282, 328);
        var stick = new Canvas { RenderTransform = new TransformGroup { Children = { _stickDepth, _stickTilt } } };
        var shaft = new Rectangle
        {
            Width = 20, Height = 200, RadiusX = 6, RadiusY = 6,
            Fill = new LinearGradientBrush(
                [new GradientStop(Color.FromRgb(0x2C, 0x2C, 0x32), 0), new GradientStop(Color.FromRgb(0x9A, 0x9A, 0xA4), 0.35),
                 new GradientStop(Color.FromRgb(0x3A, 0x3A, 0x42), 1)], 0),
        };
        Canvas.SetLeft(shaft, 320);
        Canvas.SetTop(shaft, 150);
        stick.Children.Add(shaft);
        var ball = new Ellipse
        {
            Width = 84, Height = 84,
            Fill = new RadialGradientBrush(Color.FromRgb(0xFF, 0x70, 0x60), Color.FromRgb(0xA8, 0x10, 0x10))
            {
                GradientOrigin = new Point(0.35, 0.3), Center = new Point(0.45, 0.4),
            },
            Effect = new DropShadowEffect { BlurRadius = 10, ShadowDepth = 4, Opacity = 0.6 },
        };
        Canvas.SetLeft(ball, 288);
        Canvas.SetTop(ball, 92);
        stick.Children.Add(ball);
        Drawing.Children.Add(stick);

        // Direction arrows with the PC key that emulates each one.
        AddArrow(JoystickInput.Up, "▲", 307, 18, Loc.T("Flecha ↑", "Arrow ↑"), 372, 30);
        AddArrow(JoystickInput.Down, "▼", 307, 452, Loc.T("Flecha ↓", "Arrow ↓"), 372, 466);
        AddArrow(JoystickInput.Left, "◀", 215, 108, Loc.T("Flecha ←", "Arrow ←"), 92, 120);
        AddArrow(JoystickInput.Right, "▶", 405, 108, Loc.T("Flecha →", "Arrow →"), 470, 120);
        AddSticker(Loc.T("Ctrl izq. = DISPARO", "Left Ctrl = FIRE"), 150, 382, -3);
    }

    private void DrawInterface()
    {
        // Cable from the joystick to the interface.
        Place(new Path
        {
            Data = Geometry.Parse("M 505,385 C 600,395 560,300 650,305"),
            Stroke = Frozen(Color.FromRgb(0x1E, 0x1E, 0x22)), StrokeThickness = 9,
            StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round,
        }, 0, 0);

        // Kempston interface plugged in the back of the Spectrum.
        var box = new Border
        {
            Width = 280, Height = 112, CornerRadius = new CornerRadius(6),
            Background = new LinearGradientBrush(Color.FromRgb(0x34, 0x34, 0x3C), Color.FromRgb(0x1A, 0x1A, 0x1E), 90),
            BorderBrush = Frozen(Color.FromRgb(0x4E, 0x4E, 0x58)), BorderThickness = new Thickness(1.5),
            Effect = new DropShadowEffect { BlurRadius = 12, ShadowDepth = 4, Opacity = 0.6 },
            Child = new StackPanel
            {
                VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center,
                Children =
                {
                    new TextBlock { Text = "KEMPSTON", FontSize = 34, FontWeight = FontWeights.Black, Foreground = Brushes.White,
                                    HorizontalAlignment = HorizontalAlignment.Center },
                    new TextBlock { Text = Loc.T("interfaz de joystick", "joystick interface"), FontSize = 15, Foreground = Frozen(Color.FromRgb(0xB8, 0xB8, 0xC0)),
                                    HorizontalAlignment = HorizontalAlignment.Center },
                },
            },
        };
        Place(box, 650, 250);

        // Joystick socket (D-9) where the cable enters, and the edge connector for the Spectrum.
        Place(new Polygon
        {
            Points = [new Point(0, 0), new Point(16, 4), new Point(16, 34), new Point(0, 38)],
            Fill = Frozen(Color.FromRgb(0x9A, 0x9A, 0xA4)),
        }, 636, 287);
        for (int i = 0; i < 9; i++)
            Place(new Rectangle { Width = 14, Height = 6, Fill = Frozen(Color.FromRgb(0xD4, 0xA8, 0x3A)) }, 930, 262 + i * 10);

        Place(new TextBlock
        {
            Text = Loc.T("Se enchufa detrás del Spectrum.\nEl programa lo lee con IN 31.", "It plugs into the back of the Spectrum.\nThe program reads it with IN 31."), FontSize = 15, TextAlignment = TextAlignment.Center,
            Width = 280, Foreground = Frozen(Color.FromRgb(0x9A, 0x9A, 0xA5)),
        }, 650, 375);
        AddSticker(Loc.T("Emulado: flechas + Ctrl izq.", "Emulated: arrows + left Ctrl"), 680, 205, 2);
    }

    private void AddArrow(JoystickInput input, string glyph, double x, double y, string label, double labelX, double labelY)
    {
        var arrow = new TextBlock { Text = glyph, FontSize = 40, Foreground = ArrowIdle };
        _arrows[input] = arrow;
        Place(arrow, x, y);
        AddSticker(label, labelX, labelY, ((int)input * 37 % 7) - 3);
    }

    /// <summary>Yellow hand-placed label, like the ones on the keyboard help.</summary>
    private void AddSticker(string text, double x, double y, double angle) => Place(new Border
    {
        Background = StickerBrush, BorderBrush = StickerEdge, BorderThickness = new Thickness(1),
        CornerRadius = new CornerRadius(2), Padding = new Thickness(8, 2, 8, 3),
        RenderTransformOrigin = new Point(0.5, 0.5), RenderTransform = new RotateTransform(angle),
        Effect = new DropShadowEffect { BlurRadius = 4, ShadowDepth = 2, Opacity = 0.5 },
        Child = new TextBlock { Text = text, FontFamily = StickerFont, FontSize = 17, FontWeight = FontWeights.Bold, Foreground = StickerText },
    }, x, y);

    private void Place(UIElement element, double x, double y)
    {
        Canvas.SetLeft(element, x);
        Canvas.SetTop(element, y);
        Drawing.Children.Add(element);
    }

    private static Brush Frozen(Color color)
    {
        var brush = new SolidColorBrush(color);
        brush.Freeze();
        return brush;
    }
}

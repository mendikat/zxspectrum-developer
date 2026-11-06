using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Shapes;
using ZxSpectrum.Ide.Emulation;
using K = ZxSpectrum.Core.Machine.SpectrumKey;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>
/// Draws the ZX Spectrum 48K keyboard with all its legends and, stuck on each key,
/// a yellow label with the PC key that presses it (taken from <see cref="KeyboardMapper"/>).
/// </summary>
public partial class KeyboardHelpWindow : Window
{
    /// <summary>One rubber key: big character, white keyword, red symbol, green legend above, red legend below.</summary>
    private sealed record KeyCap(K Key, string Main, string Keyword = "", string Symbol = "",
        string Above = "", string Below = "", double Width = KeyWidth);

    private const double KeyWidth = 74;
    private const double KeyHeight = 66;
    private const double Pitch = 100;
    private static readonly double[] RowTop = [112, 252, 392, 532];

    private static readonly Brush BodyBrush = new SolidColorBrush(Color.FromRgb(0x16, 0x16, 0x19));
    private static readonly Brush KeyText = Brushes.White;
    private static readonly Brush RedText = new SolidColorBrush(Color.FromRgb(0xFF, 0x5A, 0x5A));
    private static readonly Brush GreenText = new SolidColorBrush(Color.FromRgb(0x4C, 0xD9, 0x64));
    private static readonly Brush StickerBrush = new SolidColorBrush(Color.FromRgb(0xF7, 0xDF, 0x6E));
    private static readonly Brush StickerEdge = new SolidColorBrush(Color.FromRgb(0xC9, 0xA8, 0x2C));
    private static readonly Brush StickerText = new SolidColorBrush(Color.FromRgb(0x3A, 0x2E, 0x00));
    private static readonly FontFamily LegendFont = new("Arial Narrow, Arial");
    private static readonly FontFamily StickerFont = new("Segoe Print, Comic Sans MS, Segoe UI");

    private static readonly KeyCap[][] Rows =
    [
        [
            new(K.D1, "1", "EDIT", "!", "BLUE", "DEF FN"),
            new(K.D2, "2", "CAPS LOCK", "@", "RED", "FN"),
            new(K.D3, "3", "TRUE VIDEO", "#", "MAGENTA", "LINE"),
            new(K.D4, "4", "INV. VIDEO", "$", "GREEN", "OPEN #"),
            new(K.D5, "5", "←", "%", "CYAN", "CLOSE #"),
            new(K.D6, "6", "↓", "&", "YELLOW", "MOVE"),
            new(K.D7, "7", "↑", "'", "WHITE", "ERASE"),
            new(K.D8, "8", "→", "(", "", "POINT"),
            new(K.D9, "9", "GRAPHICS", ")", "", "CAT"),
            new(K.D0, "0", "DELETE", "_", "BLACK", "FORMAT"),
        ],
        [
            new(K.Q, "Q", "PLOT", "<=", "SIN", "ASN"),
            new(K.W, "W", "DRAW", "<>", "COS", "ACS"),
            new(K.E, "E", "REM", ">=", "TAN", "ATN"),
            new(K.R, "R", "RUN", "<", "INT", "VERIFY"),
            new(K.T, "T", "RAND", ">", "RND", "MERGE"),
            new(K.Y, "Y", "RETURN", "AND", "STR$", "["),
            new(K.U, "U", "IF", "OR", "CHR$", "]"),
            new(K.I, "I", "INPUT", "AT", "CODE", "IN"),
            new(K.O, "O", "POKE", ";", "PEEK", "OUT"),
            new(K.P, "P", "PRINT", "\"", "TAB", "©"),
        ],
        [
            new(K.A, "A", "NEW", "STOP", "READ", "~"),
            new(K.S, "S", "SAVE", "NOT", "RESTORE", "|"),
            new(K.D, "D", "DIM", "STEP", "DATA", "\\"),
            new(K.F, "F", "FOR", "TO", "SGN", "{"),
            new(K.G, "G", "GO TO", "THEN", "ABS", "}"),
            new(K.H, "H", "GO SUB", "↑", "SQR", "CIRCLE"),
            new(K.J, "J", "LOAD", "-", "VAL", "VAL$"),
            new(K.K, "K", "LIST", "+", "LEN", "SCREEN$"),
            new(K.L, "L", "LET", "=", "USR", "ATTR"),
            new(K.Enter, "ENTER"),
        ],
        [
            new(K.CapsShift, "CAPS\nSHIFT", Width: 114),
            new(K.Z, "Z", "COPY", ":", "LN", "BEEP"),
            new(K.X, "X", "CLEAR", "£", "EXP", "INK"),
            new(K.C, "C", "CONT", "?", "LPRINT", "PAPER"),
            new(K.V, "V", "CLS", "/", "LLIST", "FLASH"),
            new(K.B, "B", "BORDER", "*", "BIN", "BRIGHT"),
            new(K.N, "N", "NEXT", ",", "INKEY$", "INVERSE"),
            new(K.M, "M", "PAUSE", ".", "PI", "OVER"),
            new(K.SymbolShift, "SYMBOL\nSHIFT"),
            new(K.Space, "BREAK\nSPACE", Width: 114),
        ],
    ];

    private static readonly double[] RowLeft = [40, 75, 100, 40];

    private readonly List<UIElement> _stickers = [];

    public KeyboardHelpWindow(string editorHelp)
    {
        InitializeComponent();
        EditorHelp.Text = editorHelp;
        DrawBody();
        for (int row = 0; row < Rows.Length; row++)
        {
            double x = RowLeft[row];
            foreach (var cap in Rows[row])
            {
                // The bottom row has wider keys; the others keep the regular pitch.
                DrawKey(cap, x, RowTop[row]);
                x += cap.Width + (Pitch - KeyWidth);
            }
        }
        // Stickers go on top of every key and legend.
        foreach (var sticker in _stickers) KeyboardCanvas.Children.Add(sticker);
    }

    private void ShowStickers_Changed(object sender, RoutedEventArgs e)
    {
        var visibility = ShowStickers.IsChecked == true ? Visibility.Visible : Visibility.Hidden;
        foreach (var sticker in _stickers) sticker.Visibility = visibility;
    }

    // ----- Drawing -------------------------------------------------------------

    private void DrawBody()
    {
        var body = new Rectangle
        {
            Width = KeyboardCanvas.Width, Height = KeyboardCanvas.Height, RadiusX = 18, RadiusY = 18,
            Fill = BodyBrush, Stroke = new SolidColorBrush(Color.FromRgb(0x44, 0x44, 0x4A)), StrokeThickness = 2,
        };
        KeyboardCanvas.Children.Add(body);

        Place(new TextBlock
        {
            Text = "sinclair", FontSize = 30, FontWeight = FontWeights.Bold, FontStyle = FontStyles.Italic,
            Foreground = KeyText,
        }, 40, 22);

        Place(new TextBlock
        {
            Text = "ZX Spectrum", FontSize = 26, FontWeight = FontWeights.SemiBold, Foreground = KeyText,
        }, 800, 28);

        // The four colour stripes of the Spectrum logo.
        Color[] stripes = [Color.FromRgb(0xE8, 0x2A, 0x2A), Color.FromRgb(0xF5, 0xD0, 0x2A),
                           Color.FromRgb(0x3C, 0xB9, 0x4A), Color.FromRgb(0x2A, 0xA8, 0xE0)];
        for (int i = 0; i < stripes.Length; i++)
        {
            var stripe = new Polygon
            {
                Fill = new SolidColorBrush(stripes[i]),
                Points = [new Point(0, 40), new Point(26, 0), new Point(40, 0), new Point(14, 40)],
            };
            Place(stripe, 960 + i * 16, 22);
        }
    }

    private void DrawKey(KeyCap cap, double x, double y)
    {
        bool isLetterKey = cap.Main.Length == 1;

        // Legends printed on the case, above (green) and below (red) the key.
        if (cap.Above != "") Place(CaseLegend(cap.Above, GreenText, cap.Width), x - 13, y - 22);
        if (cap.Below != "") Place(CaseLegend(cap.Below, RedText, cap.Width), x - 13, y + KeyHeight + 26);

        // The rubber key itself.
        var key = new Border
        {
            Width = cap.Width, Height = KeyHeight, CornerRadius = new CornerRadius(7),
            BorderBrush = new SolidColorBrush(Color.FromRgb(0x2A, 0x2A, 0x2E)), BorderThickness = new Thickness(1.5),
            Background = new LinearGradientBrush(Color.FromRgb(0x78, 0x78, 0x7E), Color.FromRgb(0x4A, 0x4A, 0x50), 90),
            Effect = new DropShadowEffect { BlurRadius = 6, ShadowDepth = 3, Opacity = 0.6 },
        };
        var face = new Grid();
        key.Child = face;

        if (isLetterKey)
        {
            face.Children.Add(new TextBlock
            {
                Text = cap.Main, FontSize = 24, FontWeight = FontWeights.Bold, Foreground = KeyText,
                Margin = new Thickness(6, 1, 0, 0), HorizontalAlignment = HorizontalAlignment.Left,
                VerticalAlignment = VerticalAlignment.Top,
            });
            face.Children.Add(new TextBlock
            {
                Text = cap.Symbol, FontSize = cap.Symbol.Length > 2 ? 11 : 15, FontWeight = FontWeights.Bold,
                Foreground = RedText, FontFamily = LegendFont, Margin = new Thickness(0, 4, 6, 0),
                HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top,
            });
            face.Children.Add(new TextBlock
            {
                Text = cap.Keyword, FontWeight = FontWeights.Bold,
                FontSize = cap.Keyword.Length == 1 ? 18 : cap.Keyword.Length > 7 ? 10.5 : 12.5,
                Foreground = KeyText, FontFamily = cap.Keyword.Length == 1 ? new FontFamily("Segoe UI Symbol") : LegendFont,
                Margin = new Thickness(0, cap.Keyword.Length == 1 ? 22 : 28, 0, 0),
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top,
            });
        }
        else
        {
            // ENTER, CAPS SHIFT, SYMBOL SHIFT and BREAK/SPACE.
            face.Children.Add(new TextBlock
            {
                Text = cap.Main, FontSize = 12, FontWeight = FontWeights.Bold, TextAlignment = TextAlignment.Center,
                Foreground = cap.Key == K.SymbolShift ? RedText : KeyText, FontFamily = LegendFont,
                Margin = new Thickness(0, 6, 0, 0),
                HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Top,
            });
        }
        Place(key, x, y);

        AddSticker(cap, x, y);
    }

    /// <summary>Yellow label stuck on the lower half of the key, slightly crooked as if put by hand.</summary>
    private void AddSticker(KeyCap cap, double x, double y)
    {
        // Letters, digits and symbols are typed as on the PC: only special keys get a label.
        var pcKeys = KeyboardMapper.SpecialPcKeysFor(cap.Key);
        if (pcKeys.Count == 0) return;

        var text = new TextBlock
        {
            Text = string.Join(" · ", pcKeys), TextAlignment = TextAlignment.Center, FontFamily = StickerFont,
            FontSize = 13, FontWeight = FontWeights.Bold, Foreground = StickerText,
        };

        // A fixed "random" angle per key, so the labels look hand-placed but never move.
        double angle = ((int)cap.Key * 37 % 9) - 4;
        var sticker = new Border
        {
            Background = StickerBrush, BorderBrush = StickerEdge, BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(2), Padding = new Thickness(5, 1, 5, 2), MinWidth = 34,
            Child = text, RenderTransformOrigin = new Point(0.5, 0.5),
            RenderTransform = new RotateTransform(angle),
            Effect = new DropShadowEffect { BlurRadius = 4, ShadowDepth = 2, Opacity = 0.5 },
            IsHitTestVisible = false,
        };
        sticker.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        Canvas.SetLeft(sticker, x + (cap.Width - sticker.DesiredSize.Width) / 2);
        Canvas.SetTop(sticker, y + 46);
        _stickers.Add(sticker);
    }

    private static TextBlock CaseLegend(string text, Brush colour, double keyWidth) => new()
    {
        Text = text, Width = keyWidth + 26, TextAlignment = TextAlignment.Center,
        FontSize = text.Length > 6 ? 10.5 : 12, FontWeight = FontWeights.Bold, FontFamily = LegendFont,
        Foreground = colour,
    };

    private void Place(UIElement element, double x, double y)
    {
        Canvas.SetLeft(element, x);
        Canvas.SetTop(element, y);
        KeyboardCanvas.Children.Add(element);
    }
}

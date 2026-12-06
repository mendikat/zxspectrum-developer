using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Replacement for MessageBox that follows the application's dark theme and icon.</summary>
public partial class DarkMessageBox : Window
{
    private MessageBoxResult _result = MessageBoxResult.None;

    private DarkMessageBox() => InitializeComponent();

    public static MessageBoxResult Show(Window? owner, string message, string title,
        MessageBoxButton buttons = MessageBoxButton.OK, MessageBoxImage image = MessageBoxImage.None)
    {
        App.CloseSplash(now: true); // a message at start-up must not be hidden behind the splash screen
        var dialog = new DarkMessageBox { Title = title };
        if (owner is { IsLoaded: true }) dialog.Owner = owner;
        else dialog.WindowStartupLocation = WindowStartupLocation.CenterScreen;

        dialog.MessageText.Text = message.TrimEnd();
        (string glyph, string brushKey) = image switch
        {
            MessageBoxImage.Error => ("", "IconRed"),        // ErrorBadge
            MessageBoxImage.Warning => ("", "IconYellow"),   // Warning
            MessageBoxImage.Question => ("", "IconBlue"),    // Unknown (question)
            MessageBoxImage.Information => ("", "IconCyan"), // Info
            _ => ("", "IconGray"),
        };
        dialog.GlyphText.Text = glyph;
        dialog.GlyphText.Foreground = (Brush)Application.Current.FindResource(brushKey);
        if (glyph.Length == 0) dialog.GlyphText.Visibility = Visibility.Collapsed;

        switch (buttons)
        {
            case MessageBoxButton.OK:
                dialog.AddButton(Loc.T("Aceptar", "OK"), MessageBoxResult.OK, isDefault: true, isCancel: true);
                break;
            case MessageBoxButton.OKCancel:
                dialog.AddButton(Loc.T("Aceptar", "OK"), MessageBoxResult.OK, isDefault: true);
                dialog.AddButton(Loc.T("Cancelar", "Cancel"), MessageBoxResult.Cancel, isCancel: true);
                break;
            case MessageBoxButton.YesNo:
                dialog.AddButton(Loc.T("Sí", "Yes"), MessageBoxResult.Yes, isDefault: true);
                dialog.AddButton("No", MessageBoxResult.No, isCancel: true);
                break;
            case MessageBoxButton.YesNoCancel:
                dialog.AddButton(Loc.T("Sí", "Yes"), MessageBoxResult.Yes, isDefault: true);
                dialog.AddButton("No", MessageBoxResult.No);
                dialog.AddButton(Loc.T("Cancelar", "Cancel"), MessageBoxResult.Cancel, isCancel: true);
                break;
        }

        dialog.ShowDialog();
        if (dialog._result != MessageBoxResult.None) return dialog._result;
        return buttons switch // closed with the window's X
        {
            MessageBoxButton.OK => MessageBoxResult.OK,
            MessageBoxButton.YesNo => MessageBoxResult.No,
            _ => MessageBoxResult.Cancel,
        };
    }

    private void AddButton(string text, MessageBoxResult result, bool isDefault = false, bool isCancel = false)
    {
        var button = new Button
        {
            Content = text,
            MinWidth = 96,
            Margin = new Thickness(8, 0, 0, 0),
            Padding = new Thickness(14, 5, 14, 5),
            IsDefault = isDefault,
            IsCancel = isCancel,
        };
        if (isDefault && TryFindResource("AccentButtonStyle") is Style accent) button.Style = accent;
        button.Click += (_, _) =>
        {
            _result = result;
            DialogResult = true;
        };
        ButtonPanel.Children.Add(button);
        if (isDefault) Loaded += (_, _) => button.Focus();
    }
}

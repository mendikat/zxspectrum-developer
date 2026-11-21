using System.Diagnostics;
using System.Windows;
using System.Windows.Navigation;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>About box: program name and version, the developer with photo and e-mail, and the ROM notice.</summary>
public partial class AboutWindow : Window
{
    public AboutWindow(string appNameAndVersion)
    {
        InitializeComponent();
        AppNameText.Text = appNameAndVersion;
        OkButton.Click += (_, _) => DialogResult = true;
        Loaded += (_, _) => OkButton.Focus();
    }

    private void Mail_RequestNavigate(object sender, RequestNavigateEventArgs e)
    {
        try
        {
            Process.Start(new ProcessStartInfo(e.Uri.AbsoluteUri) { UseShellExecute = true });
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            // No mail client registered: the address is still on screen to copy.
        }
        e.Handled = true;
    }
}

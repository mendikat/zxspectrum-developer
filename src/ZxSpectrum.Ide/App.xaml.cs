using System.Windows;
using ZxSpectrum.Ide.Localization;

namespace ZxSpectrum.Ide;

/// <summary>
/// Interaction logic for App.xaml
/// </summary>
public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        // Before StartupUri creates the main window: every text is resolved in this language.
        Loc.Current = LanguageSettings.Load();
        base.OnStartup(e);
    }
}

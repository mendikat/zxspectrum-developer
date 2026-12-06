using System.Diagnostics;
using System.Windows;
using System.Windows.Threading;
using ZxSpectrum.Ide.Localization;

namespace ZxSpectrum.Ide;

/// <summary>
/// Interaction logic for App.xaml
/// </summary>
public partial class App : Application
{
    private const int MinimumSplashMilliseconds = 1500; // so a quick start-up still shows it, not just a flash
    private static readonly TimeSpan SplashFade = TimeSpan.FromMilliseconds(400);

    private static SplashScreen? _splash;
    private static readonly Stopwatch SplashClock = new();

    protected override void OnStartup(StartupEventArgs e)
    {
        // Shown at once, while the emulator boots and the main window is built.
        _splash = new SplashScreen("Assets/splash.jpg");
        _splash.Show(autoClose: false, topMost: true);
        SplashClock.Start();

        // Before StartupUri creates the main window: every text is resolved in this language.
        Loc.Current = LanguageSettings.Load();
        base.OnStartup(e);
    }

    /// <summary>
    /// Fades the splash screen out once the main window is on screen, after the minimum time.
    /// With <paramref name="now"/> it goes away at once (a message must not be hidden behind it).
    /// </summary>
    public static void CloseSplash(bool now = false)
    {
        if (_splash is not { } splash) return;
        _splash = null;

        long remaining = MinimumSplashMilliseconds - SplashClock.ElapsedMilliseconds;
        if (now || remaining <= 0)
        {
            splash.Close(now ? TimeSpan.Zero : SplashFade);
            return;
        }
        var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(remaining) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            splash.Close(SplashFade);
        };
        timer.Start();
    }
}

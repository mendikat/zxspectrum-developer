using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using ZxSpectrum.Core.Assistant;
using ZxSpectrum.Core.Machine;
using ZxSpectrum.Ide.Assistant;
using ZxSpectrum.Ide.Emulation;
using ZxSpectrum.Ide.Localization;
using UiLanguage = ZxSpectrum.Core.Localization.Language;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>
/// Application settings: the interface language (General), the joystick, the sound, how tapes load (Cassette)
/// and the LLM endpoint, model and API key.
/// </summary>
public partial class SettingsWindow : Window
{
    private CancellationTokenSource? _test;
    private readonly UiLanguage _savedLanguage = LanguageSettings.Load(); // may differ from Loc.Current until restarting
    private readonly LlmConfig _savedLlm = LlmSettings.Load();

    /// <param name="options">The emulator options in use.</param>
    /// <param name="audioAvailable">False when there is no audio device: the sound cannot be turned on.</param>
    /// <param name="showLlm">Opens on the LLM tab (when the assistant asks for its configuration).</param>
    public SettingsWindow(EmulatorOptions options, bool audioAvailable, bool showLlm = false)
    {
        InitializeComponent();
        LanguageBox.SelectedItem = LanguageBox.Items.OfType<ComboBoxItem>().First(i => (string)i.Tag == Loc.Code(_savedLanguage));

        foreach (var radio in JoystickChoices.Children.OfType<RadioButton>())
            radio.IsChecked = (string)radio.Tag == options.Joystick.ToString();
        SoundBox.IsChecked = options.Sound && audioAvailable;
        if (!audioAvailable)
        {
            SoundBox.IsEnabled = false;
            SoundHint.Text = Loc.T("No hay ningún dispositivo de audio: el Spectrum no puede sonar.", "There is no audio device: the Spectrum cannot play sound.");
        }
        (options.RealTapeLoading ? RealTapeBox : FastTapeBox).IsChecked = true;
        Options = options;

        var config = _savedLlm;
        UrlBox.Text = config.Url;
        ModelBox.Text = config.Model;
        KeyBox.Password = config.ApiKey;
        SelectProvider(config.Provider);
        if (showLlm) Tabs.SelectedItem = LlmTab;
        Loaded += (_, _) =>
        {
            if (showLlm) (config.ApiKey.Length == 0 ? (UIElement)KeyBox : ModelBox).Focus();
            else LanguageBox.Focus();
        };
        Closed += (_, _) => _test?.Cancel();
    }

    /// <summary>The saved configuration (after OK).</summary>
    public LlmConfig? Result { get; private set; }

    /// <summary>The emulator options (saved after OK).</summary>
    public EmulatorOptions Options { get; private set; }

    private EmulatorOptions ChosenOptions => new(
        JoystickChoices.Children.OfType<RadioButton>().FirstOrDefault(r => r.IsChecked == true) is { Tag: string tag }
            ? Enum.Parse<JoystickType>(tag) : Options.Joystick,
        SoundBox.IsEnabled ? SoundBox.IsChecked == true : Options.Sound,
        RealTapeBox.IsChecked == true);

    /// <summary>The language was changed: it takes effect when the program restarts.</summary>
    public bool LanguageChanged { get; private set; }

    private UiLanguage SelectedLanguage =>
        LanguageBox.SelectedItem is ComboBoxItem { Tag: string code } ? Loc.FromCode(code) : Loc.Current;

    private string Key => ShowKeyButton.IsChecked == true ? KeyText.Text : KeyBox.Password;

    private LlmProvider Provider =>
        ProviderBox.SelectedItem is ComboBoxItem { Tag: string tag } ? Enum.Parse<LlmProvider>(tag) : LlmProvider.Anthropic;

    private LlmConfig Current => new(UrlBox.Text.Trim(), ModelBox.Text.Trim(), Key.Trim(), Provider);

    private void SelectProvider(LlmProvider provider) =>
        ProviderBox.SelectedItem = ProviderBox.Items.OfType<ComboBoxItem>().First(i => (string)i.Tag == provider.ToString());

    private void Language_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (LanguageHint == null) return; // during InitializeComponent
        // Written in the chosen language, so whoever picks it can read it.
        LanguageHint.Text = SelectedLanguage == Loc.Current
            ? Loc.T("El idioma de los menús, los mensajes, la ayuda de BASIC y el asistente. Se aplica al reiniciar ZX Developer.",
                "The language of the menus, the messages, the BASIC help and the assistant. It takes effect when ZX Developer restarts.")
            : SelectedLanguage == UiLanguage.English
                ? "ZX Developer will be shown in English after restarting it."
                : "ZX Developer se mostrará en español al reiniciarlo.";
    }

    private void Provider_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (ProviderHint == null) return; // during InitializeComponent
        bool claude = Provider == LlmProvider.Anthropic;
        UrlBox.IsEnabled = !claude;
        UrlLabel.Opacity = claude ? 0.5 : 1;
        ProviderHint.Text = claude
            ? Loc.T("Claude usa el SDK oficial de Anthropic (no hace falta URL). La API key empieza por «sk-ant-». " +
                    "claude-haiku-5-5 es el modelo pequeño y barato; el asistente le pide un esfuerzo bajo para gastar pocos tokens.",
                    "Claude uses the official Anthropic SDK (no URL needed). The API key starts with «sk-ant-». " +
                    "claude-haiku-5-5 is the small, cheap model; the assistant asks it for low effort to spend few tokens.")
            : Loc.T("La URL completa del endpoint, p. ej. https://integrate.api.nvidia.com/v1/chat/completions. " +
                    "Para Ollama en local: http://localhost:11434/v1/chat/completions (sin API key).",
                    "The full endpoint URL, e.g. https://integrate.api.nvidia.com/v1/chat/completions. " +
                    "For a local Ollama: http://localhost:11434/v1/chat/completions (no API key).");
        ProviderHint.Text += Loc.T("\nLa API key se guarda cifrada para tu usuario de Windows en %AppData%\\ZxDeveloper; nunca en la carpeta del proyecto.",
            "\nThe API key is stored encrypted for your Windows user in %AppData%\\ZxDeveloper; never in the project folder.");
    }

    private void ShowKey_Changed(object sender, RoutedEventArgs e)
    {
        bool show = ShowKeyButton.IsChecked == true;
        if (show) KeyText.Text = KeyBox.Password;
        else KeyBox.Password = KeyText.Text;
        KeyText.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
        KeyBox.Visibility = show ? Visibility.Collapsed : Visibility.Visible;
    }

    private void ClaudeDefaults_Click(object sender, RoutedEventArgs e)
    {
        SelectProvider(LlmProvider.Anthropic);
        ModelBox.Text = LlmSettings.ClaudeModel;
    }

    private void NvidiaDefaults_Click(object sender, RoutedEventArgs e)
    {
        SelectProvider(LlmProvider.OpenAiCompatible);
        UrlBox.Text = LlmSettings.NvidiaUrl;
        ModelBox.Text = LlmSettings.NvidiaModel;
    }

    private string IncompleteMessage => Provider == LlmProvider.Anthropic
        ? Loc.T("Escribe el nombre del modelo.", "Type the model name.")
        : Loc.T("Escribe una URL (http o https) y el nombre del modelo.", "Type a URL (http or https) and the model name.");

    private async void Test_Click(object sender, RoutedEventArgs e)
    {
        var config = Current;
        if (!config.IsComplete)
        {
            ShowResult(IncompleteMessage, ok: false);
            return;
        }

        _test?.Cancel();
        _test = new CancellationTokenSource(TimeSpan.FromSeconds(60));
        TestButton.IsEnabled = false;
        ShowResult(Loc.T("Conectando…", "Connecting…"), ok: null);
        try
        {
            var client = new LlmClient { MaxTokens = 200 };
            string reply = await client.CompleteAsync(config,
                [ChatMessage.User(Loc.T("Responde solo con la palabra: OK", "Answer with just the word: OK"))], _test.Token);
            reply = reply.Trim();
            string shown = reply.Length > 80 ? reply[..80] + "…" : reply;
            ShowResult(reply.Length == 0
                ? Loc.T("Conexión correcta (el modelo respondió sin texto).", "Connection OK (the model answered with no text).")
                : Loc.T($"Conexión correcta. El modelo respondió: «{shown}»", $"Connection OK. The model answered: «{shown}»"), ok: true);
        }
        catch (LlmException ex)
        {
            ShowResult(ex.Message, ok: false);
        }
        catch (OperationCanceledException)
        {
            if (IsLoaded) ShowResult(Loc.T("El servidor no ha respondido en 60 segundos.", "The server has not answered in 60 seconds."), ok: false);
        }
        finally
        {
            TestButton.IsEnabled = true;
        }
    }

    private void ShowResult(string text, bool? ok)
    {
        TestResult.Text = text;
        TestResult.Foreground = ok switch
        {
            true => (Brush)FindResource("IconGreen"),
            false => (Brush)FindResource("IconRed"),
            null => (Brush)FindResource("MutedText"),
        };
    }

    private void Save_Click(object sender, RoutedEventArgs e)
    {
        var config = Current;
        // The assistant is optional: its data are only checked when they have been touched.
        bool llmChanged = config != _savedLlm;
        if (llmChanged && !config.IsComplete)
        {
            Tabs.SelectedItem = LlmTab;
            ShowResult(IncompleteMessage, ok: false);
            return;
        }
        var options = ChosenOptions;
        try
        {
            if (llmChanged) LlmSettings.Save(config);
            if (options != Options) EmulatorSettings.Save(options);
            if (SelectedLanguage != _savedLanguage) LanguageSettings.Save(SelectedLanguage);
            LanguageChanged = SelectedLanguage != Loc.Current;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            ShowResult(Loc.T($"No se pudo guardar la configuración: {ex.Message}", $"The settings could not be saved: {ex.Message}"), ok: false);
            return;
        }
        Result = config;
        Options = options;
        DialogResult = true;
    }
}

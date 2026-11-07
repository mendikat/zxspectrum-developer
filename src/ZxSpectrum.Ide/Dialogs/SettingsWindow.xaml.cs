using System.IO;
using System.Windows;
using System.Windows.Media;
using ZxSpectrum.Core.Assistant;
using ZxSpectrum.Ide.Assistant;

namespace ZxSpectrum.Ide.Dialogs;

/// <summary>Application settings. For now a single tab with the LLM endpoint, model and API key.</summary>
public partial class SettingsWindow : Window
{
    private CancellationTokenSource? _test;

    public SettingsWindow()
    {
        InitializeComponent();
        var config = LlmSettings.Load();
        UrlBox.Text = config.Url;
        ModelBox.Text = config.Model;
        KeyBox.Password = config.ApiKey;
        SelectProvider(config.Provider);
        Loaded += (_, _) => (config.ApiKey.Length == 0 ? (UIElement)KeyBox : ModelBox).Focus();
        Closed += (_, _) => _test?.Cancel();
    }

    /// <summary>The saved configuration (after OK).</summary>
    public LlmConfig? Result { get; private set; }

    private string Key => ShowKeyButton.IsChecked == true ? KeyText.Text : KeyBox.Password;

    private LlmProvider Provider =>
        ProviderBox.SelectedItem is System.Windows.Controls.ComboBoxItem { Tag: string tag } ? Enum.Parse<LlmProvider>(tag) : LlmProvider.Anthropic;

    private LlmConfig Current => new(UrlBox.Text.Trim(), ModelBox.Text.Trim(), Key.Trim(), Provider);

    private void SelectProvider(LlmProvider provider) =>
        ProviderBox.SelectedItem = ProviderBox.Items.OfType<System.Windows.Controls.ComboBoxItem>()
            .First(i => (string)i.Tag == provider.ToString());

    private void Provider_Changed(object sender, System.Windows.Controls.SelectionChangedEventArgs e)
    {
        if (ProviderHint == null) return; // during InitializeComponent
        bool claude = Provider == LlmProvider.Anthropic;
        UrlBox.IsEnabled = !claude;
        UrlLabel.Opacity = claude ? 0.5 : 1;
        ProviderHint.Text = claude
            ? "Claude usa el SDK oficial de Anthropic (no hace falta URL). La API key empieza por «sk-ant-». " +
              "claude-haiku-5-5 es el modelo pequeño y barato; el asistente le pide un esfuerzo bajo para gastar pocos tokens."
            : "La URL completa del endpoint, p. ej. https://integrate.api.nvidia.com/v1/chat/completions. " +
              "Para Ollama en local: http://localhost:11434/v1/chat/completions (sin API key).";
        ProviderHint.Text += "\nLa API key se guarda cifrada para tu usuario de Windows en %AppData%\\ZxDeveloper; nunca en la carpeta del proyecto.";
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

    private async void Test_Click(object sender, RoutedEventArgs e)
    {
        var config = Current;
        if (!config.IsComplete)
        {
            ShowResult(Provider == LlmProvider.Anthropic ? "Escribe el nombre del modelo." : "Escribe una URL (http o https) y el nombre del modelo.", ok: false);
            return;
        }

        _test?.Cancel();
        _test = new CancellationTokenSource(TimeSpan.FromSeconds(60));
        TestButton.IsEnabled = false;
        ShowResult("Conectando…", ok: null);
        try
        {
            var client = new LlmClient { MaxTokens = 200 };
            string reply = await client.CompleteAsync(config,
                [ChatMessage.User("Responde solo con la palabra: OK")], _test.Token);
            reply = reply.Trim();
            ShowResult(reply.Length == 0
                ? "Conexión correcta (el modelo respondió sin texto)."
                : $"Conexión correcta. El modelo respondió: «{(reply.Length > 80 ? reply[..80] + "…" : reply)}»", ok: true);
        }
        catch (LlmException ex)
        {
            ShowResult(ex.Message, ok: false);
        }
        catch (OperationCanceledException)
        {
            if (IsLoaded) ShowResult("El servidor no ha respondido en 60 segundos.", ok: false);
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
        if (!config.IsComplete)
        {
            ShowResult(Provider == LlmProvider.Anthropic ? "Escribe el nombre del modelo." : "Escribe una URL (http o https) y el nombre del modelo.", ok: false);
            return;
        }
        try
        {
            LlmSettings.Save(config);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            ShowResult($"No se pudo guardar la configuración: {ex.Message}", ok: false);
            return;
        }
        Result = config;
        DialogResult = true;
    }
}

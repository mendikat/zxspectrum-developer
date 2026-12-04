using System.Text;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using ZxSpectrum.Core.Assistant;
using ZxSpectrum.Core.Basic;

namespace ZxSpectrum.Ide.Assistant;

/// <summary>What the assistant panel needs from the IDE.</summary>
public interface IAssistantHost
{
    /// <summary>Current text of the editor.</summary>
    string Source { get; }

    /// <summary>Selected text in the editor, if any.</summary>
    string? Selection { get; }

    /// <summary>Error of the last run (e.g. "línea 40: 2 Variable not found"), if any.</summary>
    string? LastRuntimeError { get; }

    /// <summary>Replaces the program as a single undoable edit.</summary>
    void ApplySource(string newSource, int changeCount);

    /// <summary>Opens the settings window; true if the user saved.</summary>
    bool OpenSettings();

    void CloseAssistant();
}

/// <summary>Chat with an LLM that can propose changes to the BASIC program.</summary>
public partial class ChatPanel : UserControl
{
    private const int MaxFixAttempts = 2;

    /// <summary>A finished exchange. The program is only attached to the latest question to save tokens.</summary>
    private sealed record Turn(string Question, string Reply);

    private readonly List<Turn> _turns = [];
    private readonly LlmClient _client = new();
    private CancellationTokenSource? _cancel;
    private IAssistantHost? _host;

    public ChatPanel()
    {
        InitializeComponent();
        ShowWelcome();
    }

    public void Attach(IAssistantHost host)
    {
        _host = host;
        RefreshConfig();
    }

    public bool IsBusy => _cancel != null;

    /// <summary>Shows the model in use and the context that will be sent.</summary>
    public void RefreshConfig()
    {
        var config = LlmSettings.Load();
        ModelText.Text = config.IsComplete ? config.Model : Loc.T("sin configurar", "not configured");
        ModelText.ToolTip = config.Url;
        RefreshContext();
    }

    public void RefreshContext()
    {
        if (_host == null) return;
        int lines = _host.Source.Split('\n').Count(l => l.Trim().Length > 0);
        var parts = new List<string> { Loc.T($"Se envía el programa ({lines} líneas)", $"The program is sent ({lines} lines)") };
        if (!string.IsNullOrEmpty(_host.Selection)) parts.Add(Loc.T("la selección", "the selection"));
        if (_host.LastRuntimeError != null) parts.Add(Loc.T("el último error al ejecutar", "the last runtime error"));
        ContextText.Text = string.Join(", ", parts) + Loc.T(". Intro envía, Mayús+Intro nueva línea.", ". Enter sends, Shift+Enter new line.");
    }

    public void FocusInput() => InputBox.Focus();

    /// <summary>Puts a question in the input box and sends it.</summary>
    public void Ask(string question)
    {
        InputBox.Text = question;
        Send();
    }

    // ----- Sending ------------------------------------------------------------------

    private void InputBox_PreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter && !Keyboard.Modifiers.HasFlag(ModifierKeys.Shift))
        {
            e.Handled = true;
            Send();
        }
    }

    private void Send_Click(object sender, RoutedEventArgs e)
    {
        if (IsBusy) _cancel!.Cancel();
        else Send();
    }

    private async void Send()
    {
        if (_host == null || IsBusy) return;
        string question = InputBox.Text.Trim();
        if (question.Length == 0) return;

        var config = LlmSettings.Load();
        if (!config.IsComplete)
        {
            AddNote(Loc.T("Configura primero la URL, el modelo y la API key.", "Set up the URL, the model and the API key first."), NoteKind.Error, (Loc.T("Abrir configuración", "Open settings"), OpenSettings));
            return;
        }

        if (Messages.Children.Count > 0 && Messages.Children[0] is FrameworkElement { Tag: "welcome" }) Messages.Children.Clear();
        InputBox.Clear();
        string? selection = _host.Selection;
        string? runtimeError = _host.LastRuntimeError;
        AddUserBubble(question, selection != null);

        string firstMessage = AssistantPrompt.UserMessage(question, _host.Source, selection, runtimeError);
        await RunExchange(config, question, firstMessage);
        RefreshContext();
    }

    /// <summary>Sends a question, and if its change has syntax errors, asks the model to fix them.</summary>
    private async Task RunExchange(LlmConfig config, string question, string fullMessage)
    {
        var pending = new List<ChatMessage> { ChatMessage.User(fullMessage) };
        string sourceAtStart = _host!.Source;
        SetBusy(true);
        try
        {
            for (int attempt = 0; ; attempt++)
            {
                var reply = await StreamReply(config, pending);
                if (reply == null) return; // cancelled or failed
                pending.Add(ChatMessage.Assistant(reply));

                var patch = BasicPatch.Extract(reply);
                if (patch.Count == 0) break;

                var result = BasicPatch.Apply(sourceAtStart, patch);
                if (result.Changes.Count == 0)
                {
                    AddNote(Loc.T("Las líneas que propone ya están así en el programa.", "The lines it proposes are already like that in the program."), NoteKind.Info);
                    break;
                }

                var newErrors = NewErrors(sourceAtStart, result.NewSource);
                if (newErrors.Count > 0 && attempt < MaxFixAttempts)
                {
                    AddNote(Loc.T($"El cambio tiene {Plural(newErrors.Count, "error", "errores")} de sintaxis: le pido que lo corrija…", $"The change has {Plural(newErrors.Count, "syntax error", "syntax errors")}: asking it to fix them…"), NoteKind.Info);
                    pending.Add(ChatMessage.User(AssistantPrompt.FixErrorsMessage(newErrors)));
                    continue;
                }
                AddChangeCard(patch, result, newErrors);
                break;
            }
            // Keep the exchange in the history: the question without the program, and the final reply.
            _turns.Add(new Turn(question, pending.Last(m => m.Role == "assistant").Content));
        }
        finally
        {
            SetBusy(false);
        }
    }

    /// <summary>Builds the messages: instructions, earlier turns (short), then the pending ones.</summary>
    private IReadOnlyList<ChatMessage> BuildMessages(IReadOnlyList<ChatMessage> pending)
    {
        var messages = new List<ChatMessage> { ChatMessage.System(AssistantPrompt.System) };
        foreach (var turn in _turns.TakeLast(8))
        {
            messages.Add(ChatMessage.User(turn.Question));
            messages.Add(ChatMessage.Assistant(turn.Reply));
        }
        messages.AddRange(pending);
        return messages;
    }

    /// <summary>Streams the reply into a new bubble; null if cancelled or failed.</summary>
    private async Task<string?> StreamReply(LlmConfig config, IReadOnlyList<ChatMessage> pending)
    {
        var (bubble, liveText) = AddAssistantBubble();
        var sb = new StringBuilder();
        // Big models can take a while to start: show that we're waiting, with the seconds elapsed.
        var started = DateTime.Now;
        var waiting = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        waiting.Tick += (_, _) =>
        {
            if (sb.Length == 0) liveText.Text = Loc.T($"Esperando al modelo… {(int)(DateTime.Now - started).TotalSeconds} s", $"Waiting for the model… {(int)(DateTime.Now - started).TotalSeconds} s");
        };
        liveText.Text = Loc.T("Esperando al modelo…", "Waiting for the model…");
        liveText.Foreground = Brush("MutedText");
        waiting.Start();
        try
        {
            await foreach (var piece in _client.StreamAsync(config, BuildMessages(pending), _cancel!.Token))
            {
                if (sb.Length == 0) liveText.ClearValue(ForegroundProperty);
                sb.Append(piece);
                liveText.Text = sb.ToString();
                ScrollToEnd();
            }
        }
        catch (OperationCanceledException)
        {
            RenderInto(bubble, sb.ToString());
            AddNote(Loc.T("Respuesta detenida.", "Answer stopped."), NoteKind.Info);
            return null;
        }
        catch (LlmException ex)
        {
            Messages.Children.Remove(bubble);
            AddNote(ex.Message, NoteKind.Error, (Loc.T("Configuración", "Settings"), OpenSettings));
            return null;
        }
        finally
        {
            waiting.Stop();
        }

        string reply = sb.ToString();
        if (reply.Trim().Length == 0)
        {
            Messages.Children.Remove(bubble);
            AddNote(Loc.T("El modelo no ha devuelto texto.", "The model has returned no text."), NoteKind.Error);
            return null;
        }
        RenderInto(bubble, reply);
        return reply;
    }

    /// <summary>Errors in the patched program that the original didn't have.</summary>
    private static List<string> NewErrors(string before, string after)
    {
        static IEnumerable<(string Line, string Message)> Errors(string source)
        {
            var lines = source.Replace("\r\n", "\n").Split('\n');
            return BasicCompiler.Analyze(source).Diagnostics
                .Where(d => d.IsError)
                .Select(d => (d.Line < lines.Length ? lines[d.Line].Trim() : "", d.Message));
        }
        var old = Errors(before).ToHashSet();
        return Errors(after).Where(e => !old.Contains(e))
            .Select(e => $"{(e.Line.Length > 60 ? e.Line[..60] + "…" : e.Line)} → {e.Message}")
            .Distinct().Take(10).ToList();
    }

    private void SetBusy(bool busy)
    {
        if (busy) _cancel = new CancellationTokenSource();
        else
        {
            _cancel?.Dispose();
            _cancel = null;
        }
        SendGlyph.Text = busy ? "" : ""; // stop / send
        SendButton.ToolTip = busy ? Loc.T("Detener la respuesta", "Stop the answer") : Loc.T("Enviar (Intro)", "Send (Enter)");
    }

    // ----- Change card ----------------------------------------------------------------

    private void AddChangeCard(IReadOnlyList<PatchLine> patch, PatchResult preview, IReadOnlyList<string> errors)
    {
        int added = preview.Changes.Count(c => c.Kind == PatchChangeKind.Added);
        int changed = preview.Changes.Count(c => c.Kind == PatchChangeKind.Changed);
        int deleted = preview.Changes.Count(c => c.Kind == PatchChangeKind.Deleted);
        var summary = new List<string>();
        if (added > 0) summary.Add(Loc.IsEnglish ? Plural(added, "new", "new") : Plural(added, "nueva", "nuevas"));
        if (changed > 0) summary.Add(Loc.IsEnglish ? Plural(changed, "changed", "changed") : Plural(changed, "modificada", "modificadas"));
        if (deleted > 0) summary.Add(Loc.IsEnglish ? Plural(deleted, "deleted", "deleted") : Plural(deleted, "borrada", "borradas"));

        var panel = new StackPanel();
        panel.Children.Add(new TextBlock
        {
            Text = Loc.T("Cambios propuestos: ", "Proposed changes: ") + string.Join(", ", summary),
            FontWeight = FontWeights.SemiBold,
            Margin = new Thickness(0, 0, 0, 6),
        });

        var lines = new StackPanel();
        foreach (var c in preview.Changes)
        {
            if (c.Kind == PatchChangeKind.Changed) lines.Children.Add(DiffLine("−", c.OldText!, Brush("IconRed"), strike: true));
            lines.Children.Add(c.Kind switch
            {
                PatchChangeKind.Added => DiffLine("+", c.NewText!, Brush("IconGreen")),
                PatchChangeKind.Changed => DiffLine("~", c.NewText!, Brush("IconYellow")),
                _ => DiffLine("−", c.OldText!, Brush("IconRed"), strike: true),
            });
        }
        panel.Children.Add(new ScrollViewer
        {
            Content = lines,
            MaxHeight = 260,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            HorizontalScrollBarVisibility = ScrollBarVisibility.Auto,
        });

        if (errors.Count > 0)
            panel.Children.Add(new TextBlock
            {
                Text = Loc.T("Aún tiene errores de sintaxis:\n", "It still has syntax errors:\n") + string.Join("\n", errors.Select(e => "• " + e)),
                Foreground = Brush("IconRed"),
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(0, 6, 0, 0),
            });

        var status = new TextBlock { Foreground = Brush("MutedText"), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(10, 0, 0, 0) };
        var apply = new Button { Content = Loc.T("Aplicar", "Apply"), MinWidth = 90, Style = (Style)FindResource("AccentButtonStyle") };
        var discard = new Button { Content = Loc.T("Descartar", "Discard"), MinWidth = 90, Margin = new Thickness(6, 0, 0, 0) };
        apply.Click += (_, _) =>
        {
            // Apply to the program as it is now, in case it was edited since the proposal.
            var result = BasicPatch.Apply(_host!.Source, patch);
            if (result.Changes.Count == 0)
            {
                status.Text = Loc.T("No hay nada que cambiar.", "There is nothing to change.");
                return;
            }
            _host.ApplySource(result.NewSource, result.Changes.Count);
            apply.IsEnabled = discard.IsEnabled = false;
            status.Text = Loc.T("Aplicado. Ctrl+Z lo deshace.", "Applied. Ctrl+Z undoes it.");
        };
        discard.Click += (_, _) =>
        {
            apply.IsEnabled = discard.IsEnabled = false;
            status.Text = Loc.T("Descartado.", "Discarded.");
        };
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 8, 0, 0) };
        buttons.Children.Add(apply);
        buttons.Children.Add(discard);
        buttons.Children.Add(status);
        panel.Children.Add(buttons);

        Messages.Children.Add(new Border
        {
            Child = panel,
            Background = Brush("PanelHeader"),
            BorderBrush = errors.Count > 0 ? Brush("IconRed") : Brush("IconGreen"),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(6),
            Padding = new Thickness(10, 8, 10, 8),
            Margin = new Thickness(0, 4, 0, 10),
        });
        ScrollToEnd();
    }

    private static FrameworkElement DiffLine(string sign, string text, Brush color, bool strike = false)
    {
        var line = new TextBlock { FontFamily = new FontFamily("Consolas"), FontSize = 13, TextWrapping = TextWrapping.NoWrap };
        line.Inlines.Add(new System.Windows.Documents.Run(sign + " ") { Foreground = color, FontWeight = FontWeights.Bold });
        var run = new System.Windows.Documents.Run(text) { Foreground = strike ? Brushes.Gray : Brushes.Gainsboro };
        if (strike) run.TextDecorations = TextDecorations.Strikethrough;
        line.Inlines.Add(run);
        return line;
    }

    // ----- Bubbles ----------------------------------------------------------------------

    private void ShowWelcome()
    {
        var panel = new StackPanel { Tag = "welcome", Margin = new Thickness(0, 6, 0, 0) };
        panel.Children.Add(new TextBlock
        {
            Text = Loc.T("Pregunta lo que quieras sobre tu programa o pide cambios. El asistente verá el programa del editor ", "Ask anything about your program or ask for changes. The assistant will see the program in the editor ") +
                   Loc.T("(y lo que tengas seleccionado), y antes de tocar nada te enseñará las líneas que cambia.", "(and whatever you have selected), and before touching anything it will show you the lines it changes."),
            TextWrapping = TextWrapping.Wrap,
            Foreground = Brush("MutedText"),
            Margin = new Thickness(0, 0, 0, 10),
        });
        foreach (var q in new[]
                 {
                     Loc.T("Explícame qué hace este programa", "Explain what this program does"),
                     Loc.T("¿Por qué falla al ejecutarlo?", "Why does it fail when I run it?"),
                     Loc.T("Busca errores y cosas que se puedan mejorar", "Look for bugs and things that could be improved"),
                     Loc.T("Añade un marcador de puntos en la parte superior", "Add a score display at the top"),
                 })
        {
            var button = new Button
            {
                Content = q,
                HorizontalAlignment = HorizontalAlignment.Left,
                Margin = new Thickness(0, 0, 0, 6),
                Padding = new Thickness(10, 4, 10, 4),
            };
            button.Click += (_, _) => Ask(q);
            panel.Children.Add(button);
        }
        Messages.Children.Add(panel);
    }

    private void AddUserBubble(string text, bool withSelection)
    {
        var panel = new StackPanel();
        panel.Children.Add(SelectableText(text));
        if (withSelection)
            panel.Children.Add(new TextBlock { Text = Loc.T("(con la selección del editor)", "(with the editor selection)"), FontSize = 11, Foreground = Brush("MutedText") });
        Messages.Children.Add(new Border
        {
            Child = panel,
            Background = new SolidColorBrush(Color.FromRgb(0x2B, 0x3A, 0x55)),
            CornerRadius = new CornerRadius(6),
            Padding = new Thickness(10, 6, 10, 6),
            Margin = new Thickness(40, 4, 0, 6),
            HorizontalAlignment = HorizontalAlignment.Right,
        });
        ScrollToEnd();
    }

    private (Border Bubble, TextBox Live) AddAssistantBubble()
    {
        var live = SelectableText("");
        var bubble = new Border
        {
            Child = live,
            Padding = new Thickness(2, 4, 2, 4),
            Margin = new Thickness(0, 2, 0, 6),
        };
        Messages.Children.Add(bubble);
        ScrollToEnd();
        return (bubble, live);
    }

    /// <summary>Shows a finished reply: text paragraphs and code blocks in a monospaced box.</summary>
    private void RenderInto(Border bubble, string reply)
    {
        var panel = new StackPanel();
        int last = 0;
        foreach (Match m in Regex.Matches(reply, @"```[^\n]*\n(.*?)(```|$)", RegexOptions.Singleline))
        {
            AddProse(panel, reply[last..m.Index]);
            panel.Children.Add(new Border
            {
                Background = new SolidColorBrush(Color.FromRgb(0x16, 0x16, 0x1A)),
                BorderBrush = Brush("PanelBorder"),
                BorderThickness = new Thickness(1),
                CornerRadius = new CornerRadius(4),
                Margin = new Thickness(0, 4, 0, 6),
                Child = new TextBox
                {
                    Text = m.Groups[1].Value.TrimEnd(),
                    IsReadOnly = true,
                    FontFamily = new FontFamily("Consolas"),
                    FontSize = 13,
                    Background = Brushes.Transparent,
                    BorderThickness = new Thickness(0),
                    Padding = new Thickness(6, 4, 6, 4),
                    HorizontalScrollBarVisibility = ScrollBarVisibility.Auto,
                    VerticalScrollBarVisibility = ScrollBarVisibility.Disabled,
                },
            });
            last = m.Index + m.Length;
        }
        AddProse(panel, reply[last..]);
        bubble.Child = panel;
    }

    private static void AddProse(Panel panel, string text)
    {
        text = text.Trim();
        if (text.Length == 0) return;
        // Light Markdown clean-up: the text is shown as plain text.
        text = Regex.Replace(text, @"\*\*(.+?)\*\*", "$1");
        text = Regex.Replace(text, @"^#{1,6}\s*", "", RegexOptions.Multiline);
        text = Regex.Replace(text, @"`([^`\n]+)`", "«$1»");
        panel.Children.Add(SelectableText(text));
    }

    private enum NoteKind { Info, Error }

    private void AddNote(string text, NoteKind kind, (string Label, Action Action)? button = null)
    {
        var panel = new StackPanel { Margin = new Thickness(0, 2, 0, 8) };
        panel.Children.Add(new TextBlock
        {
            Text = text,
            TextWrapping = TextWrapping.Wrap,
            FontSize = 12,
            Foreground = kind == NoteKind.Error ? Brush("IconRed") : Brush("MutedText"),
        });
        if (button is { } b)
        {
            var action = new Button { Content = b.Label, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 4, 0, 0), Padding = new Thickness(10, 3, 10, 3) };
            action.Click += (_, _) => b.Action();
            panel.Children.Add(action);
        }
        Messages.Children.Add(panel);
        ScrollToEnd();
    }

    private static TextBox SelectableText(string text) => new()
    {
        Text = text,
        IsReadOnly = true,
        TextWrapping = TextWrapping.Wrap,
        Background = Brushes.Transparent,
        BorderThickness = new Thickness(0),
        Padding = new Thickness(0),
        FontSize = 13.5,
    };

    private void ScrollToEnd() => Scroller.ScrollToEnd();

    private Brush Brush(string key) => (Brush)FindResource(key);

    private static string Plural(int n, string one, string many) => $"{n} {(n == 1 ? one : many)}";

    // ----- Header buttons ------------------------------------------------------------------

    private void NewChat_Click(object sender, RoutedEventArgs e)
    {
        _cancel?.Cancel();
        _turns.Clear();
        Messages.Children.Clear();
        ShowWelcome();
        InputBox.Focus();
    }

    private void Settings_Click(object sender, RoutedEventArgs e) => OpenSettings();

    private void OpenSettings()
    {
        if (_host?.OpenSettings() == true) RefreshConfig();
    }

    private void Close_Click(object sender, RoutedEventArgs e) => _host?.CloseAssistant();
}

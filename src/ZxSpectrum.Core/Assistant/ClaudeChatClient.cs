using System.Runtime.CompilerServices;
using Anthropic;
using Anthropic.Exceptions;
using Anthropic.Models.Messages;

namespace ZxSpectrum.Core.Assistant;

/// <summary>Claude through the official Anthropic SDK (Messages API), with streaming.</summary>
public sealed class ClaudeChatClient
{
    /// <summary>Low effort: short thinking and few tokens, enough for chat about small BASIC programs.</summary>
    public Effort Effort { get; set; } = Effort.Low;

    public int MaxTokens { get; set; } = 16000;

    public async IAsyncEnumerable<string> StreamAsync(LlmConfig config, IReadOnlyList<ChatMessage> messages,
        [EnumeratorCancellation] CancellationToken cancel = default)
    {
        if (config.ApiKey.Trim().Length == 0)
            throw new LlmException(Loc.T("Falta la API key de Anthropic (Archivo → Configuración).", "The Anthropic API key is missing (File → Settings)."));

        var client = new AnthropicClient { ApiKey = config.ApiKey.Trim() };
        string system = string.Join("\n\n", messages.Where(m => m.Role == "system").Select(m => m.Content));
        var parameters = new MessageCreateParams
        {
            Model = config.Model.Trim(),
            MaxTokens = MaxTokens,
            OutputConfig = new OutputConfig { Effort = Effort },
            // The instructions never change: cache them (only kicks in once the prefix is long enough).
            System = new List<TextBlockParam> { new() { Text = system, CacheControl = new CacheControlEphemeral() } },
            Messages = messages.Where(m => m.Role != "system")
                .Select(m => m.Role == "assistant"
                    ? (MessageParam)new AssistantMessageParam { Content = m.Content }
                    : new UserMessageParam { Content = m.Content })
                .ToList(),
        };

        // C# can't yield inside a try with catch: step through the stream by hand to translate errors.
        var stream = client.Messages.CreateStreaming(parameters, cancel).GetAsyncEnumerator(cancel);
        try
        {
            while (true)
            {
                RawMessageStreamEvent streamEvent;
                try
                {
                    if (!await stream.MoveNextAsync()) yield break;
                    streamEvent = stream.Current;
                }
                catch (AnthropicUnauthorizedException)
                {
                    throw new LlmException(Loc.T("Anthropic rechaza la API key (401). Revísala en Archivo → Configuración.", "Anthropic rejects the API key (401). Check it in File → Settings."));
                }
                catch (AnthropicNotFoundException)
                {
                    throw new LlmException(Loc.T($"Anthropic no encuentra el modelo «{config.Model}» (404). Prueba con claude-haiku-5-5.", $"Anthropic cannot find the model «{config.Model}» (404). Try claude-haiku-5-5."));
                }
                catch (AnthropicRateLimitException)
                {
                    throw new LlmException(Loc.T("Has superado el límite de peticiones de Anthropic (429); espera un poco.", "You have exceeded the Anthropic request limit (429); wait a little."));
                }
                catch (AnthropicApiException ex)
                {
                    throw new LlmException(Loc.T($"Error de la API de Anthropic: {ex.Message}", $"Anthropic API error: {ex.Message}"));
                }
                catch (AnthropicIOException ex)
                {
                    throw new LlmException(Loc.T($"No se pudo conectar con Anthropic: {ex.Message}", $"Could not connect to Anthropic: {ex.Message}"));
                }

                if (streamEvent.TryPickContentBlockDelta(out var delta) && delta.Delta.TryPickText(out var text))
                    yield return text.Text;
                else if (streamEvent.TryPickDelta(out var messageDelta) && messageDelta.Delta.StopReason == StopReason.Refusal)
                    throw new LlmException(Loc.T("Claude ha rechazado responder a esta petición.", "Claude has declined to answer this request."));
            }
        }
        finally
        {
            await stream.DisposeAsync();
        }
    }
}

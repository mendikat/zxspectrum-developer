using System.Net.Http.Headers;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace ZxSpectrum.Core.Assistant;

public sealed record ChatMessage(string Role, string Content)
{
    public static ChatMessage System(string text) => new("system", text);
    public static ChatMessage User(string text) => new("user", text);
    public static ChatMessage Assistant(string text) => new("assistant", text);
}

public enum LlmProvider
{
    /// <summary>Any /v1/chat/completions endpoint: NVIDIA, Mistral, OpenAI, Ollama, LM Studio...</summary>
    OpenAiCompatible,

    /// <summary>Claude, through the official Anthropic SDK (the URL is not used).</summary>
    Anthropic,
}

/// <summary>Which service, endpoint, model and key the assistant uses.</summary>
public sealed record LlmConfig(string Url, string Model, string ApiKey, LlmProvider Provider = LlmProvider.OpenAiCompatible)
{
    public bool IsComplete => Model.Trim().Length > 0 && (Provider == LlmProvider.Anthropic ||
        (Uri.TryCreate(Url.Trim(), UriKind.Absolute, out var uri) && uri.Scheme is "http" or "https"));
}

public sealed class LlmException(string message) : Exception(message);

/// <summary>
/// Chat client: OpenAI-compatible /chat/completions endpoints (NVIDIA, Mistral, OpenAI, Ollama, LM Studio...)
/// over HTTP, or Claude through <see cref="ClaudeChatClient"/>.
/// </summary>
public sealed class LlmClient(HttpClient http)
{
    public LlmClient() : this(new HttpClient { Timeout = Timeout.InfiniteTimeSpan }) { }

    public double Temperature { get; set; } = 0.2;
    public int MaxTokens { get; set; } = 4096;

    /// <summary>Streams the reply text as it is generated.</summary>
    public async IAsyncEnumerable<string> StreamAsync(LlmConfig config, IReadOnlyList<ChatMessage> messages,
        [EnumeratorCancellation] CancellationToken cancel = default)
    {
        if (!config.IsComplete) throw new LlmException(Loc.T("Falta la URL o el modelo del LLM (Archivo → Configuración).", "The LLM URL or model is missing (File → Settings)."));
        if (config.Provider == LlmProvider.Anthropic)
        {
            await foreach (var piece in new ClaudeChatClient().StreamAsync(config, messages, cancel))
                yield return piece;
            yield break;
        }

        using var request = BuildRequest(config, messages, stream: true);
        using var response = await SendAsync(request, cancel);

        var media = response.Content.Headers.ContentType?.MediaType ?? "";
        if (!media.Contains("event-stream"))
        {
            // Some servers ignore "stream": answer with the whole completion at once.
            string body = await response.Content.ReadAsStringAsync(cancel);
            yield return ContentOf(body);
            yield break;
        }

        await using var stream = await response.Content.ReadAsStreamAsync(cancel);
        using var reader = new StreamReader(stream, Encoding.UTF8);
        while (await reader.ReadLineAsync(cancel) is { } line)
        {
            if (!line.StartsWith("data:", StringComparison.Ordinal)) continue;
            string data = line[5..].Trim();
            if (data == "[DONE]") yield break;
            if (DeltaOf(data) is { Length: > 0 } piece) yield return piece;
        }
    }

    /// <summary>Sends the conversation and returns the whole reply.</summary>
    public async Task<string> CompleteAsync(LlmConfig config, IReadOnlyList<ChatMessage> messages, CancellationToken cancel = default)
    {
        var sb = new StringBuilder();
        await foreach (var piece in StreamAsync(config, messages, cancel)) sb.Append(piece);
        return sb.ToString();
    }

    private HttpRequestMessage BuildRequest(LlmConfig config, IReadOnlyList<ChatMessage> messages, bool stream)
    {
        if (!config.IsComplete) throw new LlmException(Loc.T("Falta la URL o el modelo del LLM (Archivo → Configuración).", "The LLM URL or model is missing (File → Settings)."));
        var body = new JsonObject
        {
            ["model"] = config.Model.Trim(),
            ["messages"] = new JsonArray(messages.Select(m => (JsonNode)new JsonObject
            {
                ["role"] = m.Role,
                ["content"] = m.Content,
            }).ToArray()),
            ["temperature"] = Temperature,
            ["max_tokens"] = MaxTokens,
            ["stream"] = stream,
        };
        var request = new HttpRequestMessage(HttpMethod.Post, config.Url.Trim())
        {
            Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json"),
        };
        if (config.ApiKey.Trim().Length > 0)
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", config.ApiKey.Trim());
        request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("text/event-stream"));
        request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
        return request;
    }

    private async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
    {
        HttpResponseMessage response;
        try
        {
            response = await http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancel);
        }
        catch (HttpRequestException ex)
        {
            throw new LlmException(Loc.T($"No se pudo conectar con {request.RequestUri?.Host}: {ex.Message}", $"Could not connect to {request.RequestUri?.Host}: {ex.Message}"));
        }
        if (response.IsSuccessStatusCode) return response;

        string body = await response.Content.ReadAsStringAsync(cancel);
        int code = (int)response.StatusCode;
        string? reason = response.ReasonPhrase;
        response.Dispose();
        string detail = ErrorMessageOf(body);
        string hint = code switch
        {
            401 or 403 => Loc.T(" Revisa la API key.", " Check the API key."),
            404 => Loc.T(" Revisa la URL y el nombre del modelo.", " Check the URL and the model name."),
            429 => Loc.T(" Has superado el límite de peticiones; espera un poco.", " You have exceeded the request limit; wait a little."),
            _ => "",
        };
        throw new LlmException(Loc.T($"El servidor respondió {code} {reason}: {detail}{hint}", $"The server answered {code} {reason}: {detail}{hint}"));
    }

    /// <summary>Text of a streamed chunk (choices[0].delta.content).</summary>
    internal static string? DeltaOf(string json)
    {
        try
        {
            var node = JsonNode.Parse(json);
            if (node?["error"] is { } error) throw new LlmException(error["message"]?.GetValue<string>() ?? error.ToJsonString());
            // Some servers send chunks with an empty "choices" list (usage statistics, keep-alives).
            return FirstChoice(node)?["delta"]?["content"]?.GetValue<string>();
        }
        catch (JsonException)
        {
            return null;
        }
        catch (InvalidOperationException)
        {
            return null; // content was not a string (null or another type)
        }
    }

    /// <summary>Text of a non-streamed completion (choices[0].message.content).</summary>
    internal static string ContentOf(string json)
    {
        try
        {
            return FirstChoice(JsonNode.Parse(json))?["message"]?["content"]?.GetValue<string>()
                   ?? throw new LlmException(Loc.T("La respuesta del servidor no tiene texto.", "The server's answer has no text."));
        }
        catch (Exception ex) when (ex is JsonException or InvalidOperationException)
        {
            throw new LlmException(Loc.T("La respuesta del servidor no es válida.", "The server's answer is not valid."));
        }
    }

    private static JsonNode? FirstChoice(JsonNode? node) =>
        node?["choices"] is JsonArray { Count: > 0 } choices ? choices[0] : null;

    private static string ErrorMessageOf(string body)
    {
        try
        {
            var node = JsonNode.Parse(body);
            var message = node?["error"]?["message"] ?? node?["error"] ?? node?["detail"] ?? node?["message"];
            if (message is JsonValue v && v.TryGetValue<string>(out var s)) return s;
            if (message != null) return message.ToJsonString();
        }
        catch (JsonException)
        {
        }
        body = body.Trim();
        return body.Length > 300 ? body[..300] + "…" : body.Length > 0 ? body : Loc.T("(sin detalle)", "(no details)");
    }
}

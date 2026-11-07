using System.Net;
using System.Text;
using System.Text.Json.Nodes;
using ZxSpectrum.Core.Assistant;

namespace ZxSpectrum.Core.Tests;

public class LlmClientTests
{
    private sealed class FakeHandler(Func<HttpRequestMessage, HttpResponseMessage> respond) : HttpMessageHandler
    {
        public HttpRequestMessage? Request { get; private set; }
        public string? Body { get; private set; }

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
        {
            Request = request;
            Body = request.Content is null ? null : await request.Content.ReadAsStringAsync(cancel);
            return respond(request);
        }
    }

    private static readonly LlmConfig Config = new("https://llm.example/v1/chat/completions", "modelo-x", "clave-secreta");

    private static HttpResponseMessage Sse(params string[] events) => new(HttpStatusCode.OK)
    {
        Content = new StringContent(string.Concat(events.Select(e => $"data: {e}\n\n")), Encoding.UTF8, "text/event-stream"),
    };

    [Fact]
    public async Task Stream_JoinsDeltasAndSendsTheRequest()
    {
        var handler = new FakeHandler(_ => Sse(
            """{"choices":[{"delta":{"role":"assistant"}}]}""",
            """{"choices":[{"delta":{"content":"10 PRINT "}}]}""",
            """{"choices":[{"delta":{"content":"\"hola\""}}]}""",
            """{"choices":[],"usage":{"completion_tokens":3}}""",
            "[DONE]"));
        var client = new LlmClient(new HttpClient(handler));

        string reply = await client.CompleteAsync(Config, [ChatMessage.System("s"), ChatMessage.User("u")]);

        Assert.Equal("10 PRINT \"hola\"", reply);
        Assert.Equal("Bearer", handler.Request!.Headers.Authorization!.Scheme);
        Assert.Equal("clave-secreta", handler.Request.Headers.Authorization.Parameter);
        var body = JsonNode.Parse(handler.Body!)!;
        Assert.Equal("modelo-x", body["model"]!.GetValue<string>());
        Assert.True(body["stream"]!.GetValue<bool>());
        Assert.Equal("user", body["messages"]![1]!["role"]!.GetValue<string>());
    }

    [Fact]
    public async Task NonStreamedAnswer_IsAccepted()
    {
        var handler = new FakeHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent("""{"choices":[{"message":{"content":"hola"}}]}""", Encoding.UTF8, "application/json"),
        });
        Assert.Equal("hola", await new LlmClient(new HttpClient(handler)).CompleteAsync(Config, [ChatMessage.User("u")]));
    }

    [Fact]
    public async Task HttpError_GivesReadableMessage()
    {
        var handler = new FakeHandler(_ => new HttpResponseMessage(HttpStatusCode.Unauthorized)
        {
            Content = new StringContent("""{"error":{"message":"Invalid API key"}}"""),
        });
        var ex = await Assert.ThrowsAsync<LlmException>(() =>
            new LlmClient(new HttpClient(handler)).CompleteAsync(Config, [ChatMessage.User("u")]));
        Assert.Contains("401", ex.Message);
        Assert.Contains("Invalid API key", ex.Message);
        Assert.Contains("API key", ex.Message);
    }

    [Fact]
    public void ClaudeConfig_NeedsNoUrl()
    {
        Assert.True(new LlmConfig("", "claude-haiku-5-5", "k", LlmProvider.Anthropic).IsComplete);
        Assert.False(new LlmConfig("", "modelo", "k", LlmProvider.OpenAiCompatible).IsComplete);
    }

    [Fact]
    public async Task Claude_WithoutKey_FailsBeforeSending() =>
        await Assert.ThrowsAsync<LlmException>(() => new LlmClient()
            .CompleteAsync(new LlmConfig("", "claude-haiku-5-5", "", LlmProvider.Anthropic), [ChatMessage.User("u")]));

    [Fact]
    public async Task MissingModel_FailsBeforeSending()
    {
        var handler = new FakeHandler(_ => throw new InvalidOperationException("no debería enviar"));
        await Assert.ThrowsAsync<LlmException>(() => new LlmClient(new HttpClient(handler))
            .CompleteAsync(Config with { Model = " " }, [ChatMessage.User("u")]));
    }
}

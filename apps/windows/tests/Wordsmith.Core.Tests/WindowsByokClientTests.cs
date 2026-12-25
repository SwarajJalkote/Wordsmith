using System.Net;
using System.Text;
using Wordsmith.Core;
using Xunit;

namespace Wordsmith.Core.Tests;

public sealed class WindowsByokClientTests
{
    private sealed class StubHandler(string responseBody) : HttpMessageHandler
    {
        public HttpRequestMessage? LastRequest { get; private set; }
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            LastRequest = request;
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(responseBody, Encoding.UTF8, "application/json"),
            });
        }
    }

    [Fact]
    public async Task RefusesWhenDisabledOrPasswordOrBlocked()
    {
        var store = new InMemoryByokSecretStore();
        store.SetKey("openai_mini", "secret");
        var client = new WindowsByokClient(store, new HttpClient(new StubHandler("{}")));

        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            client.SuggestAsync(new ByokSuggestRequest("openai_mini", "hi", Enabled: false)));
        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            client.SuggestAsync(new ByokSuggestRequest("openai_mini", "pw", Enabled: true, IsPasswordField: true)));
        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            client.SuggestAsync(new ByokSuggestRequest("openai_mini", "hi", Enabled: true, PrivacyMode: AppPrivacyMode.HardBlocked)));
    }

    [Fact]
    public void RejectsPlainHttpForNonLoopbackEndpoints()
    {
        Assert.Throws<InvalidOperationException>(() => WindowsByokClient.ValidateEndpoint("http://example.com/v1/chat/completions"));
        Assert.Equal("http://127.0.0.1:11434/v1/chat/completions", WindowsByokClient.ValidateEndpoint("http://127.0.0.1:11434/v1/chat/completions"));
        Assert.Equal("https://api.example.com/v1/chat/completions", WindowsByokClient.ValidateEndpoint("https://api.example.com/v1/chat/completions"));
    }

    [Fact]
    public async Task ParsesOpenAiAndGeminiResponses()
    {
        var store = new InMemoryByokSecretStore();
        store.SetKey("openai_mini", "sk-test");
        var handler = new StubHandler("""{"choices":[{"message":{"content":"We have a solid plan."}}]}""");
        var client = new WindowsByokClient(store, new HttpClient(handler));

        var res = await client.SuggestAsync(new ByokSuggestRequest("openai_mini", "We has a solid plan.", Enabled: true));
        Assert.Equal("We have a solid plan.", res.Text);
        Assert.True(res.BytesSent > 0);
        Assert.Equal("Bearer", handler.LastRequest?.Headers.Authorization?.Scheme);

        var gemini = WindowsByokClient.ParseResponse("gemini_flash_lite", """{"candidates":[{"content":{"parts":[{"text":"Clean text."}]}}]}""");
        Assert.Equal("Clean text.", gemini);
    }
}

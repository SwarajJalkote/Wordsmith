using Wordsmith.Core;
using Xunit;

namespace Wordsmith.Core.Tests;

public sealed class LocalOllamaClientTests
{
    [Fact]
    public void RejectsNonLocalEndpoints()
    {
        Assert.True(LocalOllamaClient.IsLocalEndpoint("http://127.0.0.1:11434"));
        Assert.True(LocalOllamaClient.IsLocalEndpoint("http://localhost:11434"));
        Assert.True(LocalOllamaClient.IsLocalEndpoint("http://[::1]:11434"));

        Assert.False(LocalOllamaClient.IsLocalEndpoint("https://api.example.com"));
        Assert.False(LocalOllamaClient.IsLocalEndpoint("http://192.168.1.50:11434"));
        Assert.Throws<InvalidOperationException>(() => new LocalOllamaClient("http://evil.example.com:11434"));
    }

    [Fact]
    public void ParsesTagsAndDetectsRecommendedModel()
    {
        var json = """{"models":[{"name":"qwen3:1.7b"}]}""";
        var status = LocalOllamaClient.ParseTagsResponse(LocalOllamaClient.DefaultEndpoint, json);

        Assert.True(status.Connected);
        Assert.True(status.HasRecommendedModel);
        Assert.Contains("qwen3:1.7b", status.Models);
    }

    [Fact]
    public void ParsesPullProgressNdjsonLine()
    {
        var update = LocalOllamaClient.ParsePullLine("""{"status":"downloading","completed":700,"total":1400}""");
        Assert.NotNull(update);
        Assert.Equal("downloading", update!.Status);
        Assert.Equal(0.5, update.Percent, precision: 3);
    }
}

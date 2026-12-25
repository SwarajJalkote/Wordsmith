using Wordsmith.Core;
using Xunit;

namespace Wordsmith.Core.Tests;

public sealed class WindowsCredentialStoreTests
{
    [Theory]
    [InlineData("gemini_flash_lite", "Wordsmith/byok/gemini_flash_lite")]
    [InlineData("OpenAI_Mini", "Wordsmith/byok/openai_mini")]
    [InlineData("claude-haiku", "Wordsmith/byok/claude-haiku")]
    public void TargetNameNormalizesValidProviders(string provider, string expected)
    {
        Assert.Equal(expected, ByokSecretKeys.TargetName(provider));
    }

    [Theory]
    [InlineData("")]
    [InlineData("bad/provider")]
    [InlineData("bad provider")]
    public void TargetNameRejectsInvalidIdentifiers(string provider)
    {
        Assert.Throws<ArgumentException>(() => ByokSecretKeys.TargetName(provider));
    }

    [Fact]
    public void InMemoryStoreRoundTripsAndDeletes()
    {
        IByokSecretStore store = new InMemoryByokSecretStore();
        Assert.False(store.HasKey("groq"));
        Assert.Null(store.GetKey("groq"));

        store.SetKey("groq", "test-secret-value");
        Assert.True(store.HasKey("groq"));
        Assert.Equal("test-secret-value", store.GetKey("groq"));

        Assert.True(store.DeleteKey("groq"));
        Assert.False(store.HasKey("groq"));
        Assert.Null(store.GetKey("groq"));
    }

    [Fact]
    public void SettingEmptySecretDeletesExistingEntry()
    {
        IByokSecretStore store = new InMemoryByokSecretStore();
        store.SetKey("openai_mini", "value");
        store.SetKey("openai_mini", "");
        Assert.Null(store.GetKey("openai_mini"));
    }
}

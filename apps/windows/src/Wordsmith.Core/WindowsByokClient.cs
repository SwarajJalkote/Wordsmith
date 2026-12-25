using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;

namespace Wordsmith.Core;

public sealed record ByokSuggestRequest(
    string Provider,
    string Text,
    string Mode = "grammar",
    bool Enabled = false,
    bool IsPasswordField = false,
    AppPrivacyMode PrivacyMode = AppPrivacyMode.Active,
    string? CustomBaseUrl = null,
    string? CustomModel = null);

public sealed record ByokSuggestResponse(
    string Provider,
    string Text,
    int BytesSent);

/// <summary>
/// Opt-in HTTPS BYOK cloud client for Windows.
/// Strictly off by default (`Enabled == false`), refuses password fields and non-active privacy tiers,
/// and reads API keys exclusively from `IByokSecretStore` (Windows Credential Manager).
/// </summary>
public sealed class WindowsByokClient
{
    private readonly IByokSecretStore _secrets;
    private readonly HttpClient _http;

    public WindowsByokClient(IByokSecretStore secrets, HttpClient? httpClient = null)
    {
        _secrets = secrets;
        _http = httpClient ?? new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
    }

    public static (string Endpoint, string Model) ResolveProvider(string provider, string? customBaseUrl = null, string? customModel = null)
    {
        return provider.Trim().ToLowerInvariant() switch
        {
            "gemini_flash_lite" => (
                "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-lite:generateContent",
                "gemini-2.5-flash-lite"),
            "openai_mini" => (
                "https://api.openai.com/v1/chat/completions",
                "gpt-4.1-mini"),
            "claude_haiku" => (
                "https://api.anthropic.com/v1/messages",
                "claude-3-5-haiku-latest"),
            "groq" => (
                "https://api.groq.com/openai/v1/chat/completions",
                "llama-3.1-8b-instant"),
            "openai_compatible" => (
                ValidateEndpoint(customBaseUrl ?? throw new ArgumentException("Custom base URL is required for openai_compatible.")),
                string.IsNullOrWhiteSpace(customModel) ? "default" : customModel.Trim()),
            _ => throw new ArgumentException($"Unsupported BYOK provider: '{provider}'."),
        };
    }

    public static string ValidateEndpoint(string url)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri))
        {
            throw new InvalidOperationException($"Invalid BYOK endpoint URL: '{url}'.");
        }
        var isHttps = string.Equals(uri.Scheme, "https", StringComparison.OrdinalIgnoreCase);
        var isLoopbackHttp = string.Equals(uri.Scheme, "http", StringComparison.OrdinalIgnoreCase)
            && uri.Host.ToLowerInvariant() is "127.0.0.1" or "localhost" or "::1" or "[::1]";
        if (!isHttps && !isLoopbackHttp)
        {
            throw new InvalidOperationException($"Refusing insecure non-HTTPS BYOK endpoint '{url}'.");
        }
        return url.TrimEnd('/');
    }

    public async Task<ByokSuggestResponse> SuggestAsync(ByokSuggestRequest req, CancellationToken ct = default)
    {
        if (!req.Enabled)
        {
            throw new InvalidOperationException("BYOK Cloud AI is disabled (off by default).");
        }
        if (req.IsPasswordField)
        {
            throw new InvalidOperationException("Refusing to send password field content to cloud AI.");
        }
        if (req.PrivacyMode != AppPrivacyMode.Active)
        {
            throw new InvalidOperationException($"Refusing to send text while app privacy mode is {req.PrivacyMode}.");
        }

        var apiKey = _secrets.GetKey(req.Provider);
        if (string.IsNullOrWhiteSpace(apiKey))
        {
            throw new InvalidOperationException($"No API key stored for '{req.Provider}' in Credential Manager.");
        }

        var (endpoint, model) = ResolveProvider(req.Provider, req.CustomBaseUrl, req.CustomModel);
        var instruction = req.Mode switch
        {
            "concise" => "Rewrite shorter and clearer while preserving meaning.",
            "professional" => "Rewrite in a clear, polite, professional tone.",
            "friendly" => "Rewrite in a warm, friendly tone.",
            "clarity" => "Rewrite for maximum clarity using active voice.",
            _ => "Fix spelling, grammar, and punctuation while preserving exact tone and meaning.",
        };
        var prompt = $"{instruction}\nReturn ONLY the revised text.\n\n{req.Text}";

        using var httpReq = BuildRequest(req.Provider, endpoint, model, apiKey, prompt, out var byteCount);
        using var resp = await _http.SendAsync(httpReq, ct).ConfigureAwait(false);
        resp.EnsureSuccessStatusCode();
        var body = await resp.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
        var text = ParseResponse(req.Provider, body);
        return new ByokSuggestResponse(req.Provider, text, byteCount);
    }

    private static HttpRequestMessage BuildRequest(
        string provider,
        string endpoint,
        string model,
        string apiKey,
        string prompt,
        out int bytesSent)
    {
        var key = provider.Trim().ToLowerInvariant();
        string json;
        HttpRequestMessage msg;

        if (key == "gemini_flash_lite")
        {
            json = JsonSerializer.Serialize(new
            {
                contents = new[] { new { parts = new[] { new { text = prompt } } } },
            });
            msg = new HttpRequestMessage(HttpMethod.Post, endpoint);
            msg.Headers.Add("x-goog-api-key", apiKey);
        }
        else if (key == "claude_haiku")
        {
            json = JsonSerializer.Serialize(new
            {
                model,
                max_tokens = 1024,
                messages = new[] { new { role = "user", content = prompt } },
            });
            msg = new HttpRequestMessage(HttpMethod.Post, endpoint);
            msg.Headers.Add("x-api-key", apiKey);
            msg.Headers.Add("anthropic-version", "2023-06-01");
        }
        else
        {
            json = JsonSerializer.Serialize(new
            {
                model,
                messages = new[] { new { role = "user", content = prompt } },
            });
            msg = new HttpRequestMessage(HttpMethod.Post, endpoint);
            msg.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
        }

        bytesSent = Encoding.UTF8.GetByteCount(json);
        msg.Content = new StringContent(json, Encoding.UTF8, "application/json");
        return msg;
    }

    public static string ParseResponse(string provider, string json)
    {
        using var doc = JsonDocument.Parse(json);
        var key = provider.Trim().ToLowerInvariant();
        if (key == "gemini_flash_lite")
        {
            return doc.RootElement
                .GetProperty("candidates")[0]
                .GetProperty("content")
                .GetProperty("parts")[0]
                .GetProperty("text")
                .GetString()?.Trim() ?? string.Empty;
        }
        if (key == "claude_haiku")
        {
            return doc.RootElement
                .GetProperty("content")[0]
                .GetProperty("text")
                .GetString()?.Trim() ?? string.Empty;
        }
        return doc.RootElement
            .GetProperty("choices")[0]
            .GetProperty("message")
            .GetProperty("content")
            .GetString()?.Trim() ?? string.Empty;
    }
}

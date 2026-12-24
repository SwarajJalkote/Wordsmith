using System.Text;
using System.Text.Json;

namespace Wordsmith.Core;

public sealed record OllamaStatus(
    bool Connected,
    string Endpoint,
    IReadOnlyList<string> Models,
    bool HasRecommendedModel,
    string? Error = null);

public sealed record OllamaPullProgress(
    string Status,
    long CompletedBytes,
    long TotalBytes)
{
    public double Percent => TotalBytes > 0 ? Math.Clamp((double)CompletedBytes / TotalBytes, 0d, 1d) : 0d;
}

/// <summary>
/// Zero-Docker client for a local Ollama instance (`http://127.0.0.1:11434`).
/// Hard-locked to loopback hosts only (`127.0.0.1`, `localhost`, `::1`).
/// </summary>
public sealed class LocalOllamaClient
{
    public const string DefaultEndpoint = "http://127.0.0.1:11434";
    public const string RecommendedModel = "qwen3:1.7b";

    private readonly string _endpoint;
    private readonly HttpClient _http;

    public LocalOllamaClient(string endpoint = DefaultEndpoint, HttpClient? httpClient = null)
    {
        if (!IsLocalEndpoint(endpoint))
        {
            throw new InvalidOperationException($"Refusing non-local Ollama endpoint '{endpoint}' (privacy lock).");
        }
        _endpoint = endpoint.TrimEnd('/');
        _http = httpClient ?? new HttpClient { Timeout = TimeSpan.FromMinutes(15) };
    }

    public static bool IsLocalEndpoint(string endpoint)
    {
        if (!Uri.TryCreate(endpoint, UriKind.Absolute, out var uri)) return false;
        if (!string.Equals(uri.Scheme, "http", StringComparison.OrdinalIgnoreCase)) return false;
        var host = uri.Host.ToLowerInvariant();
        return host is "127.0.0.1" or "localhost" or "::1" or "[::1]";
    }

    public static OllamaStatus ParseTagsResponse(string endpoint, string json, string recommendedModel = RecommendedModel)
    {
        using var doc = JsonDocument.Parse(json);
        var models = new List<string>();
        if (doc.RootElement.TryGetProperty("models", out var arr) && arr.ValueKind == JsonValueKind.Array)
        {
            foreach (var item in arr.EnumerateArray())
            {
                if (item.TryGetProperty("name", out var name) && name.ValueKind == JsonValueKind.String)
                {
                    var val = name.GetString();
                    if (!string.IsNullOrWhiteSpace(val)) models.Add(val);
                }
            }
        }
        var hasRec = models.Any(m => m.StartsWith(recommendedModel, StringComparison.OrdinalIgnoreCase));
        return new OllamaStatus(true, endpoint, models, hasRec);
    }

    public static OllamaPullProgress? ParsePullLine(string ndjsonLine)
    {
        if (string.IsNullOrWhiteSpace(ndjsonLine)) return null;
        try
        {
            using var doc = JsonDocument.Parse(ndjsonLine);
            var status = doc.RootElement.TryGetProperty("status", out var s) ? s.GetString() ?? "" : "";
            var completed = doc.RootElement.TryGetProperty("completed", out var c) ? c.GetInt64() : 0L;
            var total = doc.RootElement.TryGetProperty("total", out var t) ? t.GetInt64() : 0L;
            return new OllamaPullProgress(status, completed, total);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    public async Task<OllamaStatus> ProbeAsync(CancellationToken ct = default)
    {
        try
        {
            using var probeCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
            probeCts.CancelAfter(TimeSpan.FromSeconds(2));
            using var resp = await _http.GetAsync($"{_endpoint}/api/tags", probeCts.Token).ConfigureAwait(false);
            if (!resp.IsSuccessStatusCode)
            {
                return new OllamaStatus(false, _endpoint, Array.Empty<string>(), false, $"HTTP {(int)resp.StatusCode}");
            }
            var body = await resp.Content.ReadAsStringAsync(probeCts.Token).ConfigureAwait(false);
            return ParseTagsResponse(_endpoint, body);
        }
        catch (Exception ex)
        {
            return new OllamaStatus(false, _endpoint, Array.Empty<string>(), false, ex.Message);
        }
    }

    public async Task PullModelAsync(
        string model = RecommendedModel,
        IProgress<OllamaPullProgress>? progress = null,
        CancellationToken ct = default)
    {
        var payload = JsonSerializer.Serialize(new { name = model, stream = true });
        using var req = new HttpRequestMessage(HttpMethod.Post, $"{_endpoint}/api/pull")
        {
            Content = new StringContent(payload, Encoding.UTF8, "application/json"),
        };
        using var resp = await _http.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
        resp.EnsureSuccessStatusCode();

        await using var stream = await resp.Content.ReadAsStreamAsync(ct).ConfigureAwait(false);
        using var reader = new StreamReader(stream, Encoding.UTF8);
        while (!reader.EndOfStream && !ct.IsCancellationRequested)
        {
            var line = await reader.ReadLineAsync(ct).ConfigureAwait(false);
            if (line is null) break;
            var update = ParsePullLine(line);
            if (update is not null) progress?.Report(update);
        }
    }

    public async Task<string> RewriteAsync(
        string text,
        string model = RecommendedModel,
        string mode = "grammar",
        CancellationToken ct = default)
    {
        var instruction = mode switch
        {
            "concise" => "Rewrite shorter and clearer while preserving meaning.",
            "professional" => "Rewrite in a clear, polite, professional tone.",
            "friendly" => "Rewrite in a warm, friendly tone.",
            "clarity" => "Rewrite for maximum clarity using active voice.",
            _ => "Fix spelling, grammar, and punctuation while preserving exact tone and meaning.",
        };
        var prompt = $"{instruction}\nReturn ONLY the revised text.\n\n{text}";
        var payload = JsonSerializer.Serialize(new
        {
            model,
            prompt,
            stream = false,
            think = false,
            options = new { temperature = mode == "grammar" ? 0.0 : 0.2 },
        });
        using var content = new StringContent(payload, Encoding.UTF8, "application/json");
        using var resp = await _http.PostAsync($"{_endpoint}/api/generate", content, ct).ConfigureAwait(false);
        resp.EnsureSuccessStatusCode();
        var body = await resp.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
        using var doc = JsonDocument.Parse(body);
        return doc.RootElement.TryGetProperty("response", out var r) ? (r.GetString() ?? "").Trim() : string.Empty;
    }
}

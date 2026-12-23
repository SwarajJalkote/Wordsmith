namespace Wordsmith.Core;

public enum ReplacementStatus
{
    AppliedViaValuePattern,
    AppliedViaClipboardFallback,
    AbortedStaleText,
    AbortedInvalidSpan,
    Failed,
}

public sealed record TextReplacementRequest(
    string ExpectedFullText,
    int Utf16Start,
    int Utf16End,
    string ExpectedMatch,
    string Replacement);

public sealed record TextReplacementResult(
    ReplacementStatus Status,
    string? Message = null);

public interface ITextReplacementBackend
{
    string? ReadCurrentText();
    bool TrySetValuePattern(string fullUpdatedText);
    bool TryReplaceViaClipboardSendInput(string replacement);
    string? SaveClipboardText();
    void RestoreClipboardText(string? previous);
}

/// <summary>
/// Safe text replacement engine mirroring macOS `TextReplacementEngine`.
/// Enforces a stale-text guard, tries UIA `ValuePattern.SetValue` first, and falls back
/// to an atomic clipboard-preserving `SendInput` paste for Electron/Chromium editors.
/// </summary>
public sealed class TextReplacementEngine
{
    private readonly ITextReplacementBackend _backend;

    public TextReplacementEngine(ITextReplacementBackend backend)
    {
        _backend = backend;
    }

    public TextReplacementResult Apply(TextReplacementRequest request)
    {
        var current = _backend.ReadCurrentText();
        if (current is null)
        {
            return new TextReplacementResult(ReplacementStatus.Failed, "Focused control text unavailable.");
        }

        // Stale-text guard: abort if user kept typing after lint snapshot.
        if (!string.Equals(current, request.ExpectedFullText, StringComparison.Ordinal))
        {
            return new TextReplacementResult(ReplacementStatus.AbortedStaleText, "Buffer changed since diagnostic was created.");
        }

        if (request.Utf16Start < 0 ||
            request.Utf16End < request.Utf16Start ||
            request.Utf16End > current.Length)
        {
            return new TextReplacementResult(ReplacementStatus.AbortedInvalidSpan, "UTF-16 span out of bounds.");
        }

        var actualSlice = current.Substring(request.Utf16Start, request.Utf16End - request.Utf16Start);
        if (!string.Equals(actualSlice, request.ExpectedMatch, StringComparison.Ordinal))
        {
            return new TextReplacementResult(ReplacementStatus.AbortedStaleText, "Matched slice no longer equals diagnostic text.");
        }

        var updated = string.Concat(
            current.AsSpan(0, request.Utf16Start),
            request.Replacement,
            current.AsSpan(request.Utf16End));

        // 1. Primary path: UIA ValuePattern.SetValue (does not touch clipboard).
        if (_backend.TrySetValuePattern(updated))
        {
            return new TextReplacementResult(ReplacementStatus.AppliedViaValuePattern);
        }

        // 2. Fallback path: atomic clipboard-preserving SendInput (Ctrl+V).
        var previousClipboard = _backend.SaveClipboardText();
        try
        {
            if (_backend.TryReplaceViaClipboardSendInput(request.Replacement))
            {
                return new TextReplacementResult(ReplacementStatus.AppliedViaClipboardFallback);
            }
            return new TextReplacementResult(ReplacementStatus.Failed, "Both ValuePattern and SendInput fallback failed.");
        }
        finally
        {
            _backend.RestoreClipboardText(previousClipboard);
        }
    }
}

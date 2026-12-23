namespace Wordsmith.Core;

public sealed record FocusMetadata(
    string ProcessName,
    int ProcessId,
    bool IsPasswordField,
    bool IsEditableControl,
    string AutomationElementId,
    double BoundsX,
    double BoundsY,
    double BoundsWidth,
    double BoundsHeight);

public sealed record FocusedTextSnapshot(
    FocusMetadata Metadata,
    AppRoutingDecision Routing,
    string Text,
    DateTimeOffset CapturedAtUtc);

/// <summary>
/// Platform adapter wrapping Windows `IUIAutomation` (or fake test doubles).
/// Implementations MUST check `FocusMetadata.IsPasswordField` before calling `TryReadFocusedText`.
/// </summary>
public interface IUIAutomationAdapter
{
    FocusMetadata? GetFocusedMetadata();
    string? TryReadFocusedText(FocusMetadata metadata);
}

/// <summary>
/// Debounced zero-keylogger monitor mirroring macOS `AccessibilityMonitor`.
/// Evaluates `ProcessPrivacyGuard` BEFORE calling `TryReadFocusedText`.
/// </summary>
public sealed class UIAutomationMonitor : IDisposable
{
    private readonly IUIAutomationAdapter _adapter;
    private readonly ProcessPrivacyGuard _privacyGuard;
    private readonly TimeSpan _debounce;
    private CancellationTokenSource? _pendingDebounce;
    private string? _lastSignature;

    public event Action<FocusedTextSnapshot>? SnapshotReady;
    public event Action<AppRoutingDecision>? RoutingChanged;

    public UIAutomationMonitor(
        IUIAutomationAdapter adapter,
        ProcessPrivacyGuard privacyGuard,
        TimeSpan? debounce = null)
    {
        _adapter = adapter;
        _privacyGuard = privacyGuard;
        _debounce = debounce ?? TimeSpan.FromMilliseconds(250);
    }

    /// <summary>
    /// Evaluates the currently focused control immediately (used by UIA event hooks and unit tests).
    /// Returns the captured snapshot if active and readable, or null when skipped/paused/blocked.
    /// </summary>
    public FocusedTextSnapshot? PollOnce()
    {
        var meta = _adapter.GetFocusedMetadata();
        if (meta is null) return null;

        var routing = _privacyGuard.Evaluate(meta.ProcessName, meta.IsPasswordField);
        RoutingChanged?.Invoke(routing);

        // Hard privacy gate: never read text from password fields, blocked, shielded, or paused apps.
        if (routing.Mode != AppPrivacyMode.Active || !meta.IsEditableControl)
        {
            _lastSignature = null;
            return null;
        }

        var text = _adapter.TryReadFocusedText(meta);
        if (string.IsNullOrEmpty(text)) return null;

        var sig = $"{routing.ProcessName}|{meta.AutomationElementId}|{text.Length}|{text.GetHashCode()}";
        if (sig == _lastSignature) return null;
        _lastSignature = sig;

        var snapshot = new FocusedTextSnapshot(meta, routing, text, DateTimeOffset.UtcNow);
        SnapshotReady?.Invoke(snapshot);
        return snapshot;
    }

    public void ScheduleDebouncedPoll()
    {
        _pendingDebounce?.Cancel();
        _pendingDebounce?.Dispose();
        var cts = new CancellationTokenSource();
        _pendingDebounce = cts;

        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(_debounce, cts.Token).ConfigureAwait(false);
                if (!cts.IsCancellationRequested) PollOnce();
            }
            catch (OperationCanceledException)
            {
                // Replaced by newer typing pause.
            }
        });
    }

    public void Dispose()
    {
        _pendingDebounce?.Cancel();
        _pendingDebounce?.Dispose();
        _pendingDebounce = null;
    }
}

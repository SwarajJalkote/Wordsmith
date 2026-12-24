using System.Text.Json;
using Microsoft.UI.Xaml;
using WinRT.Interop;
using Wordsmith.Core;

namespace Wordsmith.App;

public sealed partial class App : Application
{
    private OverlayWindow? _overlayWindow;
    private SettingsWindow? _settingsWindow;
    private TrayHost? _trayHost;
    private GlobalHotkeyHost? _hotkeys;
    private WtwFFIBridge? _ffi;
    private ProcessPrivacyGuard? _privacyGuard;
    private WindowsPrivacySettings _privacySettings = new();
    private UIAutomationMonitor? _monitor;
    private TextReplacementEngine? _replacer;
    private DispatcherTimer? _pollTimer;

    private FocusedTextSnapshot? _lastSnapshot;
    private PendingDiagnostic? _activeDiag;

    private sealed record PendingDiagnostic(
        string RuleId,
        string Category,
        string Message,
        string MatchedText,
        string Replacement,
        int Utf16Start,
        int Utf16End);

    public App()
    {
        InitializeComponent();
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        var configDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
            "Wordsmith");
        Directory.CreateDirectory(configDir);

        _ffi = new WtwFFIBridge(configDir);
        _privacyGuard = new ProcessPrivacyGuard(_privacySettings);
        _monitor = new UIAutomationMonitor(new NativeUIAutomationAdapter(), _privacyGuard);
        _replacer = new TextReplacementEngine(new NativeTextReplacementBackend());

        _overlayWindow = new OverlayWindow();
        _overlayWindow.AcceptRequested += ApplyActiveDiagnostic;
        _overlayWindow.IgnoreRequested += IgnoreActiveDiagnostic;
        _overlayWindow.AddToDictionaryRequested += AddActiveDiagnosticToDictionary;
        _overlayWindow.Activate();

        var overlayHwnd = WindowNative.GetWindowHandle(_overlayWindow);
        _hotkeys = new GlobalHotkeyHost(overlayHwnd);

        _trayHost = new TrayHost();
        _trayHost.Attach(overlayHwnd);
        _trayHost.OpenSettingsRequested += ShowSettings;
        _trayHost.MasterToggleChanged += enabled =>
        {
            _privacySettings.MasterEnabled = enabled;
            _trayHost.UpdateStatus(
                _lastSnapshot?.Routing.ProcessName ?? "Idle",
                "General Prose",
                !enabled);
        };
        _trayHost.PauseCurrentAppRequested += () =>
        {
            if (_lastSnapshot is not null)
            {
                _privacySettings.TempPausedProcesses.Add(_lastSnapshot.Routing.ProcessName);
                _overlayWindow?.HideSuggestion();
                _overlayWindow?.UpdateIssueCount(0);
            }
        };
        _trayHost.QuitRequested += ShutdownAndExit;

        _monitor.RoutingChanged += decision =>
        {
            var packLabel = decision.Packs.Count > 0 ? string.Join(", ", decision.Packs) : decision.Reason;
            _trayHost?.UpdateStatus(decision.ProcessName, packLabel, decision.Mode != AppPrivacyMode.Active);
            if (decision.Mode != AppPrivacyMode.Active)
            {
                _activeDiag = null;
                _overlayWindow?.HideSuggestion();
                _overlayWindow?.UpdateIssueCount(0);
            }
        };
        _monitor.SnapshotReady += HandleSnapshot;

        // Lightweight debounced poll timer (250ms cadence matches macOS AX debounce).
        _pollTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) };
        _pollTimer.Tick += (_, _) => _monitor?.PollOnce();
        _pollTimer.Start();

        ShowSettings();
    }

    private void HandleSnapshot(FocusedTextSnapshot snapshot)
    {
        if (_ffi is null || _overlayWindow is null) return;
        _lastSnapshot = snapshot;

        try
        {
            using var doc = _ffi.LintForApp(snapshot.Text, snapshot.Routing.ProcessName);
            if (!doc.RootElement.TryGetProperty("data", out var data) ||
                !data.TryGetProperty("diagnostics", out var diags) ||
                diags.ValueKind != JsonValueKind.Array)
            {
                return;
            }

            var count = diags.GetArrayLength();
            _overlayWindow.UpdateIssueCount(count);
            if (count == 0)
            {
                _activeDiag = null;
                _overlayWindow.HideSuggestion();
                return;
            }

            var first = diags[0];
            var rep = first.TryGetProperty("replacement", out var rProp) && rProp.ValueKind == JsonValueKind.String
                ? rProp.GetString() ?? string.Empty
                : string.Empty;
            var span = first.GetProperty("span");
            _activeDiag = new PendingDiagnostic(
                first.GetProperty("rule_id").GetString() ?? "",
                first.GetProperty("category").GetString() ?? "grammar",
                first.GetProperty("message").GetString() ?? "",
                first.GetProperty("matched_text").GetString() ?? "",
                rep,
                span.GetProperty("utf16_start").GetInt32(),
                span.GetProperty("utf16_end").GetInt32());

            _overlayWindow.ShowSuggestion(
                _activeDiag.Category,
                _activeDiag.RuleId,
                _activeDiag.Message,
                _activeDiag.MatchedText,
                string.IsNullOrEmpty(_activeDiag.Replacement) ? "(review phrasing)" : _activeDiag.Replacement);
            _ffi.RecordSuggestionShown(1);
        }
        catch
        {
            // Never crash the background daemon on transient UIA/focus changes.
        }
    }

    private void ApplyActiveDiagnostic()
    {
        if (_lastSnapshot is null || _activeDiag is null || _replacer is null || string.IsNullOrEmpty(_activeDiag.Replacement))
        {
            return;
        }
        var res = _replacer.Apply(new TextReplacementRequest(
            _lastSnapshot.Text,
            _activeDiag.Utf16Start,
            _activeDiag.Utf16End,
            _activeDiag.MatchedText,
            _activeDiag.Replacement));
        if (res.Status is ReplacementStatus.AppliedViaValuePattern or ReplacementStatus.AppliedViaClipboardFallback)
        {
            _ffi?.RecordSuggestionAccepted(1);
            _activeDiag = null;
            _overlayWindow?.HideSuggestion();
            _monitor?.PollOnce();
        }
    }

    private void IgnoreActiveDiagnostic()
    {
        if (_activeDiag is null) return;
        _ffi?.RecordDismissedTerm(_activeDiag.MatchedText);
        _activeDiag = null;
        _overlayWindow?.HideSuggestion();
    }

    private void AddActiveDiagnosticToDictionary()
    {
        if (_activeDiag is null || _ffi is null) return;
        var entryJson = JsonSerializer.Serialize(new
        {
            word = _activeDiag.MatchedText,
            entry_type = "jargon",
            scope = "all_apps",
        });
        using var _ = _ffi.DictionaryAdd(entryJson);
        _activeDiag = null;
        _overlayWindow?.HideSuggestion();
    }

    private void ShowSettings()
    {
        _settingsWindow ??= new SettingsWindow(_ffi!, _privacySettings);
        _settingsWindow.Activate();
    }

    private void ShutdownAndExit()
    {
        _pollTimer?.Stop();
        _hotkeys?.Dispose();
        _trayHost?.Dispose();
        _monitor?.Dispose();
        _ffi?.Dispose();
        Exit();
    }
}

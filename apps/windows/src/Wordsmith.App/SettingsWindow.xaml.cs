using System.Text.Json;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Wordsmith.Core;

namespace Wordsmith.App;

/// <summary>
/// Shared 6-tab WinUI 3 Settings window mirroring macOS `SettingsShellView`.
/// NOTE: Must be compiled &amp; verified on Windows 11 (`windows-latest` CI).
/// </summary>
public sealed partial class SettingsWindow : Window
{
    private readonly WtwFFIBridge _ffi;

    public SettingsWindow(WtwFFIBridge ffi)
    {
        _ffi = ffi;
        InitializeComponent();
        EngineVersionLabel.Text = $"Rust Engine v{WtwFFIBridge.EngineVersion()}";
        ConfigPathLabel.Text = $"Config dir: {Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Wordsmith")}";

        var hw = WindowsHardwareDetector.Detect();
        HardwareSummary.Text = $"Detected: {hw.Architecture} · {hw.LogicalCores} cores · {hw.TotalMemoryGb:0.0} GB RAM · {hw.GpuName} ({hw.Backend})";

        NavView.SelectedItem = NavView.MenuItems[0];
        RefreshData();
    }

    private void OnNavSelectionChanged(NavigationView sender, NavigationViewSelectionChangedEventArgs args)
    {
        var tag = (args.SelectedItem as NavigationViewItem)?.Tag?.ToString() ?? "overview";
        TabOverview.Visibility = tag == "overview" ? Visibility.Visible : Visibility.Collapsed;
        TabPacks.Visibility = tag == "packs" ? Visibility.Visible : Visibility.Collapsed;
        TabRouting.Visibility = tag == "routing" ? Visibility.Visible : Visibility.Collapsed;
        TabAi.Visibility = tag == "ai" ? Visibility.Visible : Visibility.Collapsed;
        TabDictionary.Visibility = tag == "dictionary" ? Visibility.Visible : Visibility.Collapsed;
        TabPrivacy.Visibility = tag == "privacy" ? Visibility.Visible : Visibility.Collapsed;
        RefreshData();
    }

    private void RefreshData()
    {
        using var snap = _ffi.TelemetrySnapshot(6);
        OverviewSummary.Text = snap.RootElement.ToString();

        using var cfg = _ffi.GetConfig();
        RoutingDump.Text = cfg.RootElement.ToString();

        using var dict = _ffi.DictionaryList();
        DictSummary.Text = dict.RootElement.ToString();
    }

    private void OnCheckScratchpad(object sender, RoutedEventArgs e)
    {
        using var res = _ffi.Lint(ScratchpadInput.Text, new[] { "general", "tech-docs" });
        ScratchpadOutput.Text = res.RootElement.ToString();
    }

    private void OnAddDictionaryWord(object sender, RoutedEventArgs e)
    {
        var word = DictWordInput.Text.Trim();
        if (string.IsNullOrEmpty(word)) return;
        var json = JsonSerializer.Serialize(new { word, entry_type = "jargon", scope = "all_apps" });
        using var _ = _ffi.DictionaryAdd(json);
        DictWordInput.Text = string.Empty;
        RefreshData();
    }
}

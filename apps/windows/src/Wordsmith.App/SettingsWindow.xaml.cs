using System.Text.Json;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.UI;
using Wordsmith.Core;

namespace Wordsmith.App;

/// <summary>
/// Interactive 6-tab WinUI 3 Settings window mirroring macOS `SettingsShellView`.
/// </summary>
public sealed partial class SettingsWindow : Window
{
    private readonly WtwFFIBridge _ffi;
    private readonly WindowsPrivacySettings _privacy;
    private readonly LocalOllamaClient _ollama = new();
    private readonly IByokSecretStore _secrets = new WindowsCredentialStore();
    private bool _loading;

    public SettingsWindow(WtwFFIBridge ffi, WindowsPrivacySettings? privacy = null)
    {
        _ffi = ffi;
        _privacy = privacy ?? new WindowsPrivacySettings();
        InitializeComponent();

        EngineVersionLabel.Text = $"Wordsmith v{WtwFFIBridge.EngineVersion()}";
        ConfigPathLabel.Text = $"Local storage: {Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Wordsmith")}";

        var hw = WindowsHardwareDetector.DetectNative();
        HardwareSummary.Text = $"{hw.Architecture} · {hw.LogicalCores} cores · {hw.TotalMemoryGb:0.0} GB RAM · {hw.GpuName} ({hw.Backend})";

        _loading = true;
        LanguagePicker.SelectedIndex = 0;
        MasterToggle.IsOn = _privacy.MasterEnabled;
        _loading = false;

        NavView.SelectedItem = NavView.MenuItems[0];
        RefreshData();
        RefreshByokKeyStatus();
        _ = CheckOllamaAsync();
    }

    private string SelectedByokProvider =>
        (ByokProviderPicker.SelectedItem as ComboBoxItem)?.Tag?.ToString() ?? "gemini_flash_lite";

    private void RefreshByokKeyStatus()
    {
        try
        {
            var hasKey = _secrets.HasKey(SelectedByokProvider);
            ByokStatusLabel.Text = hasKey
                ? "● Key saved in Windows Credential Manager"
                : "No key stored · Local: 0 bytes sent";
        }
        catch
        {
            ByokStatusLabel.Text = "Credential Manager unavailable · Local: 0 bytes sent";
        }
    }

    private void OnByokProviderChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_loading) return;
        RefreshByokKeyStatus();
    }

    private void OnByokSaveKeyClicked(object sender, RoutedEventArgs e)
    {
        var secret = ByokKeyInput.Password?.Trim() ?? string.Empty;
        if (string.IsNullOrEmpty(secret)) return;
        try
        {
            _secrets.SetKey(SelectedByokProvider, secret);
            ByokKeyInput.Password = string.Empty;
            RefreshByokKeyStatus();
        }
        catch (Exception ex)
        {
            ByokStatusLabel.Text = $"Could not save key: {ex.Message}";
        }
    }

    private void OnByokRemoveKeyClicked(object sender, RoutedEventArgs e)
    {
        try
        {
            _secrets.DeleteKey(SelectedByokProvider);
            RefreshByokKeyStatus();
        }
        catch (Exception ex)
        {
            ByokStatusLabel.Text = $"Could not remove key: {ex.Message}";
        }
    }

    private async Task CheckOllamaAsync()
    {
        OllamaStatusLabel.Text = $"Checking {LocalOllamaClient.DefaultEndpoint}…";
        OllamaPullBtn.Visibility = Visibility.Collapsed;
        OllamaInstallBtn.Visibility = Visibility.Collapsed;
        BundledEngineBtn.Visibility = Visibility.Collapsed;

        var status = await _ollama.ProbeAsync();
        DispatcherQueue.TryEnqueue(() =>
        {
            if (status.Connected && status.HasRecommendedModel)
            {
                OllamaStatusLabel.Text = $"● Connected — {LocalOllamaClient.RecommendedModel} ready locally (0 external bytes).";
            }
            else if (status.Connected)
            {
                var found = status.Models.Count > 0 ? $" Installed: {string.Join(", ", status.Models)}." : "";
                OllamaStatusLabel.Text = $"● Ollama running — download {LocalOllamaClient.RecommendedModel} in 1 click.{found}";
                OllamaPullBtn.Visibility = Visibility.Visible;
            }
            else
            {
                OllamaStatusLabel.Text = "Ollama not detected on this PC. Install once for optional local AI rewrites — or keep using instant built-in checks.";
                OllamaInstallBtn.Visibility = Visibility.Visible;
                BundledEngineBtn.Visibility = Visibility.Visible;
            }
        });
    }

    private void OnOllamaRecheckClicked(object sender, RoutedEventArgs e) => _ = CheckOllamaAsync();

    private void OnOllamaInstallClicked(object sender, RoutedEventArgs e)
    {
        try
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
            {
                FileName = "https://ollama.com/download",
                UseShellExecute = true,
            });
        }
        catch { }
    }

    private async void OnOllamaPullClicked(object sender, RoutedEventArgs e)
    {
        OllamaPullBtn.IsEnabled = false;
        OllamaPullProgress.Visibility = Visibility.Visible;
        OllamaPullLabel.Visibility = Visibility.Visible;
        OllamaPullLabel.Text = $"Starting download of {LocalOllamaClient.RecommendedModel}…";

        var progress = new Progress<Wordsmith.Core.OllamaPullProgress>(p =>
        {
            DispatcherQueue.TryEnqueue(() =>
            {
                OllamaPullProgress.Value = p.Percent;
                OllamaPullLabel.Text = $"{p.Status} ({Math.Round(p.Percent * 100)}%)";
            });
        });

        try
        {
            await _ollama.PullModelAsync(LocalOllamaClient.RecommendedModel, progress);
            await CheckOllamaAsync();
        }
        catch (Exception ex)
        {
            OllamaPullLabel.Text = $"Download failed: {ex.Message}";
        }
        finally
        {
            OllamaPullBtn.IsEnabled = true;
        }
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

    private void OnMasterToggled(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        _privacy.MasterEnabled = MasterToggle.IsOn;
    }

    private void OnLanguageChanged(object sender, SelectionChangedEventArgs e)
    {
        if (_loading) return;
        var tag = (LanguagePicker.SelectedItem as ComboBoxItem)?.Tag?.ToString() ?? "auto";
        using var cfgDoc = _ffi.GetConfig();
        if (!cfgDoc.RootElement.TryGetProperty("data", out var data)) return;
        var map = JsonSerializer.Deserialize<Dictionary<string, object?>>(data.GetRawText()) ?? new();
        map["language"] = tag == "auto" ? null : tag;
        using var _ = _ffi.SetConfig(JsonSerializer.Serialize(map));
    }

    private void RefreshData()
    {
        // Overview KPIs
        using (var snap = _ffi.TelemetrySnapshot(6))
        {
            if (snap.RootElement.TryGetProperty("data", out var t))
            {
                KpiWords.Text = t.TryGetProperty("words_checked_today", out var w) ? w.GetUInt64().ToString() : "0";
                KpiAccepted.Text = t.TryGetProperty("suggestions_accepted", out var a) ? a.GetUInt64().ToString() : "0";
                KpiLatency.Text = t.TryGetProperty("avg_latency_ms", out var l) ? $"{l.GetUInt64()}ms" : "0ms";
            }
        }

        // Rule Packs toggles
        PacksListPanel.Children.Clear();
        var activePackCount = 0;
        using (var packsDoc = _ffi.ListPacks())
        {
            if (packsDoc.RootElement.TryGetProperty("data", out var packs) && packs.ValueKind == JsonValueKind.Array)
            {
                foreach (var p in packs.EnumerateArray())
                {
                    var id = p.GetProperty("id").GetString() ?? "";
                    var name = p.GetProperty("name").GetString() ?? id;
                    var desc = p.GetProperty("description").GetString() ?? "";
                    var enabled = p.GetProperty("enabled").GetBoolean();
                    var ruleCount = p.GetProperty("rule_count").GetInt32();
                    if (enabled) activePackCount++;

                    var sw = new ToggleSwitch { IsOn = enabled, OnContent = "On", OffContent = "Off" };
                    sw.Toggled += (_, _) =>
                    {
                        using var _ = _ffi.SetPackEnabled(id, sw.IsOn);
                        RefreshData();
                    };

                    var row = new Grid();
                    row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                    row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

                    var info = new StackPanel { Spacing = 2 };
                    info.Children.Add(new TextBlock { Text = $"{name} ({ruleCount} rules)", FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
                    info.Children.Add(new TextBlock { Text = desc, FontSize = 12, Foreground = new SolidColorBrush(Color.FromArgb(255, 107, 114, 128)), TextWrapping = TextWrapping.Wrap });
                    row.Children.Add(info);
                    Grid.SetColumn(sw, 1);
                    row.Children.Add(sw);

                    PacksListPanel.Children.Add(MakeCard(row));
                }
            }
        }
        KpiPacks.Text = activePackCount.ToString();

        // App Routing list
        RoutingListPanel.Children.Clear();
        foreach (var kv in _privacy.AppRoutes)
        {
            var tb = new TextBlock
            {
                Text = $"{kv.Key}  →  {string.Join(", ", kv.Value)}",
                FontFamily = new FontFamily("Consolas"),
                FontSize = 12,
            };
            RoutingListPanel.Children.Add(MakeCard(tb));
        }

        // Custom Dictionary list
        DictListPanel.Children.Clear();
        using (var dictDoc = _ffi.DictionaryList())
        {
            if (dictDoc.RootElement.TryGetProperty("data", out var entries) && entries.ValueKind == JsonValueKind.Array)
            {
                foreach (var item in entries.EnumerateArray())
                {
                    var id = item.GetProperty("id").GetString() ?? "";
                    var word = item.GetProperty("word").GetString() ?? "";
                    var entryType = item.GetProperty("entry_type").GetString() ?? "jargon";

                    var row = new Grid();
                    row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                    row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

                    var label = new TextBlock
                    {
                        Text = $"{word}  ({entryType})",
                        FontFamily = new FontFamily("Consolas"),
                        VerticalAlignment = VerticalAlignment.Center,
                    };
                    var rm = new Button { Content = "Remove" };
                    rm.Click += (_, _) =>
                    {
                        using var _ = _ffi.DictionaryRemove(id);
                        RefreshData();
                    };
                    row.Children.Add(label);
                    Grid.SetColumn(rm, 1);
                    row.Children.Add(rm);

                    DictListPanel.Children.Add(MakeCard(row));
                }
            }
        }
    }

    private void OnCheckScratchpad(object sender, RoutedEventArgs e)
    {
        ScratchpadResultsPanel.Children.Clear();
        using var res = _ffi.Lint(ScratchpadInput.Text, new[] { "general", "tech-docs" });
        if (!res.RootElement.TryGetProperty("data", out var data) ||
            !data.TryGetProperty("diagnostics", out var diags))
        {
            return;
        }
        var latUs = data.TryGetProperty("latency_us", out var l) ? l.GetUInt64() : 0;
        ScratchpadSummary.Text = $"{diags.GetArrayLength()} issues · {latUs / 1000.0:0.00}ms";
        foreach (var d in diags.EnumerateArray())
        {
            var matched = d.GetProperty("matched_text").GetString() ?? "";
            var ruleId = d.GetProperty("rule_id").GetString() ?? "";
            var msg = d.GetProperty("message").GetString() ?? "";
            ScratchpadResultsPanel.Children.Add(MakeCard(new TextBlock
            {
                Text = $"[{ruleId}] \"{matched}\" — {msg}",
                FontSize = 12,
                TextWrapping = TextWrapping.Wrap,
            }));
        }
    }

    private void OnAddDictionaryWord(object sender, RoutedEventArgs e)
    {
        var word = DictWordInput.Text.Trim();
        if (string.IsNullOrEmpty(word)) return;
        var entryType = (DictTypePicker.SelectedItem as ComboBoxItem)?.Tag?.ToString() ?? "jargon";
        var json = JsonSerializer.Serialize(new { word, entry_type = entryType, scope = "all_apps" });
        using var _ = _ffi.DictionaryAdd(json);
        DictWordInput.Text = string.Empty;
        RefreshData();
    }

    private static Border MakeCard(UIElement child) => new()
    {
        Background = new SolidColorBrush(Color.FromArgb(255, 255, 255, 255)),
        BorderBrush = new SolidColorBrush(Color.FromArgb(255, 229, 231, 235)),
        BorderThickness = new Thickness(1),
        CornerRadius = new CornerRadius(10),
        Padding = new Thickness(14, 10, 14, 10),
        Child = child,
    };
}

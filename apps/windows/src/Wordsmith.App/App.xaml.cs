using Microsoft.UI.Xaml;
using Wordsmith.Core;

namespace Wordsmith.App;

public sealed partial class App : Application
{
    private OverlayWindow? _overlayWindow;
    private SettingsWindow? _settingsWindow;
    private TrayHost? _trayHost;
    private WtwFFIBridge? _ffi;
    private UIAutomationMonitor? _monitor;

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
        _monitor = new UIAutomationMonitor(new NativeUIAutomationAdapter(), new ProcessPrivacyGuard());

        _trayHost = new TrayHost();
        _trayHost.OpenSettingsRequested += ShowSettings;
        _trayHost.QuitRequested += Exit;

        _overlayWindow = new OverlayWindow();
        _overlayWindow.Activate();

        ShowSettings();
    }

    private void ShowSettings()
    {
        _settingsWindow ??= new SettingsWindow(_ffi!);
        _settingsWindow.Activate();
    }
}

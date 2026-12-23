namespace Wordsmith.App;

/// <summary>
/// Minimal Windows 11 system tray controller contract exposing Wordsmith status,
/// Pause-in-App, master toggle, Settings launch, and Quit.
/// Wire with H.NotifyIcon.WinUI or Shell_NotifyIconW on Windows 11 builds.
/// </summary>
public sealed class TrayHost : IDisposable
{
    public bool IsPaused { get; private set; }
    public string ActiveAppLabel { get; private set; } = "Watching active app";
    public string ActivePackLabel { get; private set; } = "General Prose";

    public event Action? OpenSettingsRequested;
    public event Action<bool>? MasterToggleChanged;
    public event Action? PauseCurrentAppRequested;
    public event Action? QuitRequested;

    public void UpdateStatus(string appLabel, string packLabel, bool paused)
    {
        ActiveAppLabel = appLabel;
        ActivePackLabel = packLabel;
        IsPaused = paused;
    }

    public void ToggleMaster()
    {
        IsPaused = !IsPaused;
        MasterToggleChanged?.Invoke(!IsPaused);
    }

    public void RaisePauseCurrentApp() => PauseCurrentAppRequested?.Invoke();
    public void RaiseOpenSettings() => OpenSettingsRequested?.Invoke();
    public void RaiseQuit() => QuitRequested?.Invoke();

    public void Dispose() { }
}

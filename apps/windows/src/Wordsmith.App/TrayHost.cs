#if WINDOWS
using System.Runtime.InteropServices;
#endif

namespace Wordsmith.App;

/// <summary>
/// Windows 11 system tray icon controller backed by Win32 `Shell_NotifyIconW`
/// exposing live status tooltip, Pause-in-App, master toggle, Settings launch, and Quit.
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

#if WINDOWS
    private const uint NIM_ADD = 0x00000000;
    private const uint NIM_MODIFY = 0x00000001;
    private const uint NIM_DELETE = 0x00000002;
    private const uint NIF_MESSAGE = 0x00000001;
    private const uint NIF_ICON = 0x00000002;
    private const uint NIF_TIP = 0x00000004;
    private const uint WM_TRAYICON = 0x8001;
    private const uint TrayIconId = 1001;
    private const uint IMAGE_ICON = 1;
    private const uint LR_LOADFROMFILE = 0x0010;
    private static readonly nint IDI_APPLICATION = new(32512);

    private nint _hwnd;
    private bool _added;
    private nint _customIcon;

    public void Attach(nint hwnd)
    {
        _hwnd = hwnd;
        if (_hwnd == IntPtr.Zero || _added) return;

        var icoPath = Path.Combine(AppContext.BaseDirectory, "Assets", "app.ico");
        if (File.Exists(icoPath))
        {
            _customIcon = LoadImageW(IntPtr.Zero, icoPath, IMAGE_ICON, 16, 16, LR_LOADFROMFILE);
        }
        var data = BuildNotifyData(NIF_MESSAGE | NIF_ICON | NIF_TIP);
        _added = Shell_NotifyIconW(NIM_ADD, ref data);
    }

    private NOTIFYICONDATAW BuildNotifyData(uint flags)
    {
        var tip = $"Wordsmith ({(IsPaused ? "Paused" : "Local")}) — {ActiveAppLabel}";
        if (tip.Length > 127) tip = tip[..127];

        return new NOTIFYICONDATAW
        {
            cbSize = (uint)Marshal.SizeOf<NOTIFYICONDATAW>(),
            hWnd = _hwnd,
            uID = TrayIconId,
            uFlags = flags,
            uCallbackMessage = WM_TRAYICON,
            hIcon = _customIcon != IntPtr.Zero ? _customIcon : LoadIconW(IntPtr.Zero, IDI_APPLICATION),
            szTip = tip,
        };
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct NOTIFYICONDATAW
    {
        public uint cbSize;
        public nint hWnd;
        public uint uID;
        public uint uFlags;
        public uint uCallbackMessage;
        public nint hIcon;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
        public string szTip;
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern bool Shell_NotifyIconW(uint dwMessage, ref NOTIFYICONDATAW lpData);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern nint LoadIconW(nint hInstance, nint lpIconName);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern nint LoadImageW(nint hInst, string name, uint type, int cx, int cy, uint fuLoad);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyIcon(nint hIcon);
#endif

    public void UpdateStatus(string appLabel, string packLabel, bool paused)
    {
        ActiveAppLabel = appLabel;
        ActivePackLabel = packLabel;
        IsPaused = paused;
#if WINDOWS
        if (_added && _hwnd != IntPtr.Zero)
        {
            var data = BuildNotifyData(NIF_TIP);
            Shell_NotifyIconW(NIM_MODIFY, ref data);
        }
#endif
    }

    public void ToggleMaster()
    {
        IsPaused = !IsPaused;
        MasterToggleChanged?.Invoke(!IsPaused);
    }

    public void RaisePauseCurrentApp() => PauseCurrentAppRequested?.Invoke();
    public void RaiseOpenSettings() => OpenSettingsRequested?.Invoke();
    public void RaiseQuit() => QuitRequested?.Invoke();

    public void Dispose()
    {
#if WINDOWS
        if (_added && _hwnd != IntPtr.Zero)
        {
            var data = BuildNotifyData(0);
            Shell_NotifyIconW(NIM_DELETE, ref data);
            _added = false;
        }
        if (_customIcon != IntPtr.Zero)
        {
            DestroyIcon(_customIcon);
            _customIcon = IntPtr.Zero;
        }
#endif
    }
}

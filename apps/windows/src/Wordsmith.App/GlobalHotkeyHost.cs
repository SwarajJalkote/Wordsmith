#if WINDOWS
using System.Runtime.InteropServices;

namespace Wordsmith.App;

/// <summary>
/// Registers global Windows hotkeys (`Ctrl+Space` accept fix, `Ctrl+Shift+K` rewrite)
/// without stealing focus from the active editor.
/// </summary>
public sealed class GlobalHotkeyHost : IDisposable
{
    public const int HotkeyAcceptId = 9001;
    public const int HotkeyRewriteId = 9002;

    private const uint MOD_CONTROL = 0x0002;
    private const uint MOD_SHIFT = 0x0004;
    private const uint MOD_NOREPEAT = 0x4000;
    private const uint VK_SPACE = 0x20;
    private const uint VK_K = 0x4B;

    private readonly nint _hwnd;
    private bool _registeredAccept;
    private bool _registeredRewrite;

    public GlobalHotkeyHost(nint hwnd)
    {
        _hwnd = hwnd;
        _registeredAccept = RegisterHotKey(_hwnd, HotkeyAcceptId, MOD_CONTROL | MOD_NOREPEAT, VK_SPACE);
        _registeredRewrite = RegisterHotKey(_hwnd, HotkeyRewriteId, MOD_CONTROL | MOD_SHIFT | MOD_NOREPEAT, VK_K);
    }

    public bool AcceptRegistered => _registeredAccept;
    public bool RewriteRegistered => _registeredRewrite;

    public void Dispose()
    {
        if (_registeredAccept)
        {
            UnregisterHotKey(_hwnd, HotkeyAcceptId);
            _registeredAccept = false;
        }
        if (_registeredRewrite)
        {
            UnregisterHotKey(_hwnd, HotkeyRewriteId);
            _registeredRewrite = false;
        }
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(nint hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(nint hWnd, int id);
}
#endif

using System.Runtime.InteropServices;

namespace Wordsmith.App;

/// <summary>
/// Applies Win32 extended window styles so floating overlays never steal keyboard focus
/// (`WS_EX_NOACTIVATE`), stay out of Alt-Tab (`WS_EX_TOOLWINDOW`), float above apps
/// (`WS_EX_TOPMOST`), and optionally pass mouse clicks through (`WS_EX_TRANSPARENT`).
/// </summary>
public static class Win32OverlayStyles
{
    private const int GWL_EXSTYLE = -20;
    private const nint WS_EX_TRANSPARENT = 0x00000020;
    private const nint WS_EX_TOOLWINDOW = 0x00000080;
    private const nint WS_EX_TOPMOST = 0x00000008;
    private const nint WS_EX_NOACTIVATE = 0x08000000;

    private static readonly nint HWND_TOPMOST = new(-1);
    private const uint SWP_NOMOVE = 0x0002;
    private const uint SWP_NOSIZE = 0x0001;
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_FRAMECHANGED = 0x0020;

    public static void ApplyNonActivating(nint hwnd, bool clickThrough = false)
    {
        var current = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        var updated = current | WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST;
        if (clickThrough)
        {
            updated |= WS_EX_TRANSPARENT;
        }
        SetWindowLongPtr(hwnd, GWL_EXSTYLE, updated);
        SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_FRAMECHANGED);
    }

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW", SetLastError = true)]
    private static extern nint GetWindowLongPtr(nint hWnd, int nIndex);

    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW", SetLastError = true)]
    private static extern nint SetWindowLongPtr(nint hWnd, int nIndex, nint dwNewLong);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(
        nint hWnd,
        nint hWndInsertAfter,
        int x,
        int y,
        int cx,
        int cy,
        uint uFlags);
}

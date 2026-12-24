#if WINDOWS
using System.Runtime.InteropServices;
using Interop.UIAutomationClient;
using Wordsmith.Core;

namespace Wordsmith.App;

/// <summary>
/// Windows-native `IUIAutomationValuePattern.SetValue` + clipboard-preserving `SendInput` fallback backend.
/// Uses `Interop.UIAutomationClient` COM interop and pure Win32 clipboard APIs (no WPF dependency required).
/// </summary>
public sealed class NativeTextReplacementBackend : ITextReplacementBackend
{
    private const uint INPUT_KEYBOARD = 1;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const ushort VK_CONTROL = 0x11;
    private const ushort VK_V = 0x56;
    private const uint CF_UNICODETEXT = 13;
    private const uint GMEM_MOVEABLE = 0x0002;

    private readonly IUIAutomation _automation = new CUIAutomation8();

    public string? ReadCurrentText()
    {
        try
        {
            var el = _automation.GetFocusedElement();
            if (el is null || Convert.ToBoolean(el.CurrentIsPassword)) return null;
            if (el.GetCurrentPattern(UIA_PatternIds.UIA_TextPatternId) is IUIAutomationTextPattern textPattern)
                return textPattern.DocumentRange?.GetText(50_000);
            if (el.GetCurrentPattern(UIA_PatternIds.UIA_ValuePatternId) is IUIAutomationValuePattern valuePattern)
                return valuePattern.CurrentValue;
        }
        catch (COMException) { }
        return null;
    }

    public bool TrySetValuePattern(string fullUpdatedText)
    {
        try
        {
            var el = _automation.GetFocusedElement();
            if (el is null || Convert.ToBoolean(el.CurrentIsPassword)) return false;
            if (el.GetCurrentPattern(UIA_PatternIds.UIA_ValuePatternId) is IUIAutomationValuePattern valuePattern &&
                !Convert.ToBoolean(valuePattern.CurrentIsReadOnly))
            {
                valuePattern.SetValue(fullUpdatedText);
                return true;
            }
        }
        catch (COMException) { }
        catch (InvalidOperationException) { }
        return false;
    }

    public bool TryReplaceViaClipboardSendInput(string replacement)
    {
        try
        {
            if (!WriteClipboardText(replacement)) return false;
            var inputs = new INPUT[]
            {
                KeyInput(VK_CONTROL, keyUp: false),
                KeyInput(VK_V, keyUp: false),
                KeyInput(VK_V, keyUp: true),
                KeyInput(VK_CONTROL, keyUp: true),
            };
            var sent = SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<INPUT>());
            Thread.Sleep(60); // Allow target Electron/Chromium app to consume paste before clipboard restore.
            return sent == inputs.Length;
        }
        catch
        {
            return false;
        }
    }

    public string? SaveClipboardText()
    {
        if (!OpenClipboard(IntPtr.Zero)) return null;
        try
        {
            var handle = GetClipboardData(CF_UNICODETEXT);
            if (handle == IntPtr.Zero) return null;
            var ptr = GlobalLock(handle);
            if (ptr == IntPtr.Zero) return null;
            try
            {
                return Marshal.PtrToStringUni(ptr);
            }
            finally
            {
                GlobalUnlock(handle);
            }
        }
        finally
        {
            CloseClipboard();
        }
    }

    public void RestoreClipboardText(string? previous)
    {
        if (previous is null)
        {
            if (OpenClipboard(IntPtr.Zero))
            {
                try { EmptyClipboard(); }
                finally { CloseClipboard(); }
            }
            return;
        }
        WriteClipboardText(previous);
    }

    private static bool WriteClipboardText(string text)
    {
        if (!OpenClipboard(IntPtr.Zero)) return false;
        try
        {
            EmptyClipboard();
            var bytes = (text.Length + 1) * 2;
            var hGlobal = GlobalAlloc(GMEM_MOVEABLE, (nuint)bytes);
            if (hGlobal == IntPtr.Zero) return false;
            var ptr = GlobalLock(hGlobal);
            if (ptr == IntPtr.Zero) return false;
            try
            {
                Marshal.Copy(text.ToCharArray(), 0, ptr, text.Length);
                Marshal.WriteInt16(ptr, text.Length * 2, 0);
            }
            finally
            {
                GlobalUnlock(hGlobal);
            }
            return SetClipboardData(CF_UNICODETEXT, hGlobal) != IntPtr.Zero;
        }
        finally
        {
            CloseClipboard();
        }
    }

    private static INPUT KeyInput(ushort vk, bool keyUp) => new()
    {
        type = INPUT_KEYBOARD,
        U = new InputUnion
        {
            ki = new KEYBDINPUT
            {
                wVk = vk,
                dwFlags = keyUp ? KEYEVENTF_KEYUP : 0,
            }
        }
    };

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool OpenClipboard(nint hWndNewOwner);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool CloseClipboard();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool EmptyClipboard();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern nint GetClipboardData(uint uFormat);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern nint SetClipboardData(uint uFormat, nint hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern nint GlobalAlloc(uint uFlags, nuint dwBytes);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern nint GlobalLock(nint hMem);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GlobalUnlock(nint hMem);

    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT
    {
        public uint type;
        public InputUnion U;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputUnion
    {
        [FieldOffset(0)]
        public KEYBDINPUT ki;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT
    {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }
}
#endif

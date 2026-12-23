#if WINDOWS
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using Wordsmith.Core;

namespace Wordsmith.App;

/// <summary>
/// Windows-native `ValuePattern.SetValue` + clipboard-preserving `SendInput` fallback backend.
/// NOTE: Must be compiled &amp; verified on Windows 11 (`windows-latest` CI).
/// </summary>
public sealed class NativeTextReplacementBackend : ITextReplacementBackend
{
    private const uint INPUT_KEYBOARD = 1;
    private const uint KEYEVENTF_KEYUP = 0x0002;
    private const ushort VK_CONTROL = 0x11;
    private const ushort VK_V = 0x56;

    public string? ReadCurrentText()
    {
        try
        {
            var el = AutomationElement.FocusedElement;
            if (el is null || el.Current.IsPassword) return null;
            if (el.TryGetCurrentPattern(TextPattern.Pattern, out var tp) && tp is TextPattern textPattern)
                return textPattern.DocumentRange.GetText(maxLength: 50_000);
            if (el.TryGetCurrentPattern(ValuePattern.Pattern, out var vp) && vp is ValuePattern valuePattern)
                return valuePattern.Current.Value;
        }
        catch (ElementNotAvailableException) { }
        return null;
    }

    public bool TrySetValuePattern(string fullUpdatedText)
    {
        try
        {
            var el = AutomationElement.FocusedElement;
            if (el is null || el.Current.IsPassword) return false;
            if (el.TryGetCurrentPattern(ValuePattern.Pattern, out var vp) &&
                vp is ValuePattern valuePattern &&
                !valuePattern.Current.IsReadOnly)
            {
                valuePattern.SetValue(fullUpdatedText);
                return true;
            }
        }
        catch (ElementNotAvailableException) { }
        catch (InvalidOperationException) { }
        return false;
    }

    public bool TryReplaceViaClipboardSendInput(string replacement)
    {
        try
        {
            Clipboard.SetText(replacement);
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
        try
        {
            return Clipboard.ContainsText() ? Clipboard.GetText() : null;
        }
        catch
        {
            return null;
        }
    }

    public void RestoreClipboardText(string? previous)
    {
        try
        {
            if (previous is null) Clipboard.Clear();
            else Clipboard.SetText(previous);
        }
        catch { }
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

#if WINDOWS
using System.Diagnostics;
using System.Runtime.InteropServices;
using Interop.UIAutomationClient;
using Wordsmith.Core;

namespace Wordsmith.App;

/// <summary>
/// Native Windows UI Automation (`IUIAutomation` via `Interop.UIAutomationClient`) adapter.
/// Reads `CurrentIsPassword` and foreground process name before reading text.
/// No WPF dependency required.
/// </summary>
public sealed class NativeUIAutomationAdapter : IUIAutomationAdapter
{
    private readonly IUIAutomation _automation = new CUIAutomation8();

    public FocusMetadata? GetFocusedMetadata()
    {
        try
        {
            var el = _automation.GetFocusedElement();
            if (el is null) return null;

            var pid = el.CurrentProcessId;
            var processName = ResolveProcessName(pid);
            var isPassword = Convert.ToBoolean(el.CurrentIsPassword);
            var isEditable =
                el.GetCurrentPattern(UIA_PatternIds.UIA_ValuePatternId) is not null ||
                el.GetCurrentPattern(UIA_PatternIds.UIA_TextPatternId) is not null;

            var rect = el.CurrentBoundingRectangle;
            return new FocusMetadata(
                processName,
                pid,
                isPassword,
                isEditable,
                el.CurrentAutomationId ?? string.Empty,
                rect.left,
                rect.top,
                rect.right - rect.left,
                rect.bottom - rect.top);
        }
        catch (COMException)
        {
            return null;
        }
    }

    public string? TryReadFocusedText(FocusMetadata metadata)
    {
        // Defense-in-depth: refuse to read password controls even if called directly.
        if (metadata.IsPasswordField) return null;

        try
        {
            var el = _automation.GetFocusedElement();
            if (el is null || Convert.ToBoolean(el.CurrentIsPassword)) return null;

            if (el.GetCurrentPattern(UIA_PatternIds.UIA_TextPatternId) is IUIAutomationTextPattern textPattern)
            {
                return textPattern.DocumentRange?.GetText(50_000);
            }

            if (el.GetCurrentPattern(UIA_PatternIds.UIA_ValuePatternId) is IUIAutomationValuePattern valuePattern)
            {
                return valuePattern.CurrentValue;
            }
        }
        catch (COMException)
        {
            return null;
        }
        return null;
    }

    private static string ResolveProcessName(int pid)
    {
        try
        {
            using var proc = Process.GetProcessById(pid);
            return ProcessPrivacyGuard.NormalizeExeName(proc.ProcessName);
        }
        catch
        {
            var hwnd = GetForegroundWindow();
            if (hwnd == IntPtr.Zero) return string.Empty;
            GetWindowThreadProcessId(hwnd, out var fgPid);
            try
            {
                using var proc = Process.GetProcessById((int)fgPid);
                return ProcessPrivacyGuard.NormalizeExeName(proc.ProcessName);
            }
            catch
            {
                return string.Empty;
            }
        }
    }

    [DllImport("user32.dll")]
    private static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
}
#endif

#if WINDOWS
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Windows.Automation;
using Wordsmith.Core;

namespace Wordsmith.App;

/// <summary>
/// Native Windows UI Automation (`IUIAutomation` / `System.Windows.Automation`) adapter.
/// Reads `AutomationElement.IsPasswordProperty` and foreground process name before reading text.
/// NOTE: Must be compiled &amp; verified on Windows 11 (`windows-latest` CI).
/// </summary>
public sealed class NativeUIAutomationAdapter : IUIAutomationAdapter
{
    public FocusMetadata? GetFocusedMetadata()
    {
        try
        {
            var el = AutomationElement.FocusedElement;
            if (el is null) return null;

            var pid = el.Current.ProcessId;
            var processName = ResolveProcessName(pid);
            var isPassword = el.Current.IsPassword;
            var isEditable =
                el.TryGetCurrentPattern(ValuePattern.Pattern, out _) ||
                el.TryGetCurrentPattern(TextPattern.Pattern, out _);

            var rect = el.Current.BoundingRectangle;
            return new FocusMetadata(
                processName,
                pid,
                isPassword,
                isEditable,
                el.Current.AutomationId ?? string.Empty,
                rect.X,
                rect.Y,
                rect.Width,
                rect.Height);
        }
        catch (ElementNotAvailableException)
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
            var el = AutomationElement.FocusedElement;
            if (el is null || el.Current.IsPassword) return null;

            if (el.TryGetCurrentPattern(TextPattern.Pattern, out var textObj) &&
                textObj is TextPattern textPattern)
            {
                return textPattern.DocumentRange.GetText(maxLength: 50_000);
            }

            if (el.TryGetCurrentPattern(ValuePattern.Pattern, out var valObj) &&
                valObj is ValuePattern valuePattern)
            {
                return valuePattern.Current.Value;
            }
        }
        catch (ElementNotAvailableException)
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

using Wordsmith.Core;
using Xunit;

namespace Wordsmith.Core.Tests;

public sealed class ProcessPrivacyGuardTests
{
    private sealed class FakeUiaAdapter : IUIAutomationAdapter
    {
        public FocusMetadata? Metadata { get; set; }
        public string? Text { get; set; }
        public int ReadCalls { get; private set; }

        public FocusMetadata? GetFocusedMetadata() => Metadata;

        public string? TryReadFocusedText(FocusMetadata metadata)
        {
            ReadCalls++;
            return Text;
        }
    }

    [Fact]
    public void PasswordField_IsHardBlocked_AndNeverRead()
    {
        var adapter = new FakeUiaAdapter
        {
            Metadata = new FocusMetadata("chrome.exe", 100, true, true, "pwd", 0, 0, 200, 32),
            Text = "super-secret",
        };
        using var monitor = new UIAutomationMonitor(adapter, new ProcessPrivacyGuard());

        var snap = monitor.PollOnce();

        Assert.Null(snap);
        Assert.Equal(0, adapter.ReadCalls);
    }

    [Fact]
    public void HardBlockedAndShieldedProcesses_AreNeverRead()
    {
        var guard = new ProcessPrivacyGuard();
        Assert.Equal(AppPrivacyMode.HardBlocked, guard.Evaluate("1password.exe", false).Mode);
        Assert.Equal(AppPrivacyMode.HardBlocked, guard.Evaluate("Bitwarden", false).Mode);
        Assert.Equal(AppPrivacyMode.ShieldedPaused, guard.Evaluate("wt.exe", false).Mode);
        Assert.Equal(AppPrivacyMode.ShieldedPaused, guard.Evaluate("powershell.exe", false).Mode);
    }

    [Fact]
    public void ActiveProcess_RoutesToConfiguredPacks_AndReadsText()
    {
        var adapter = new FakeUiaAdapter
        {
            Metadata = new FocusMetadata("outlook.exe", 200, false, true, "body", 0, 0, 600, 300),
            Text = "I think we has a plan.",
        };
        using var monitor = new UIAutomationMonitor(adapter, new ProcessPrivacyGuard());

        var snap = monitor.PollOnce();

        Assert.NotNull(snap);
        Assert.Equal(1, adapter.ReadCalls);
        Assert.Equal(new[] { "general", "professional-email" }, snap!.Routing.Packs);
        Assert.Equal("I think we has a plan.", snap.Text);
    }
}

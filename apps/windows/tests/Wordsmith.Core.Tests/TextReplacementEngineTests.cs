using Wordsmith.Core;
using Xunit;

namespace Wordsmith.Core.Tests;

public sealed class TextReplacementEngineTests
{
    private sealed class FakeBackend : ITextReplacementBackend
    {
        public string? CurrentText { get; set; }
        public bool ValuePatternSucceeds { get; set; } = true;
        public bool SendInputSucceeds { get; set; } = true;
        public string? LastValueWritten { get; private set; }
        public string? Clipboard { get; set; } = "original-clip";
        public bool ClipboardRestored { get; private set; }

        public string? ReadCurrentText() => CurrentText;

        public bool TrySetValuePattern(string fullUpdatedText)
        {
            if (!ValuePatternSucceeds) return false;
            LastValueWritten = fullUpdatedText;
            return true;
        }

        public bool TryReplaceViaClipboardSendInput(string replacement)
        {
            if (!SendInputSucceeds) return false;
            Clipboard = replacement;
            return true;
        }

        public string? SaveClipboardText() => Clipboard;

        public void RestoreClipboardText(string? previous)
        {
            Clipboard = previous;
            ClipboardRestored = true;
        }
    }

    [Fact]
    public void PrimaryPath_UsesValuePattern_WithoutTouchingClipboard()
    {
        var backend = new FakeBackend { CurrentText = "I think we has a plan." };
        var engine = new TextReplacementEngine(backend);

        var res = engine.Apply(new TextReplacementRequest("I think we has a plan.", 8, 14, "we has", "we have"));

        Assert.Equal(ReplacementStatus.AppliedViaValuePattern, res.Status);
        Assert.Equal("I think we have a plan.", backend.LastValueWritten);
        Assert.False(backend.ClipboardRestored);
        Assert.Equal("original-clip", backend.Clipboard);
    }

    [Fact]
    public void FallbackPath_PreservesClipboard_Atomically()
    {
        var backend = new FakeBackend { CurrentText = "I think we has a plan.", ValuePatternSucceeds = false };
        var engine = new TextReplacementEngine(backend);

        var res = engine.Apply(new TextReplacementRequest("I think we has a plan.", 8, 14, "we has", "we have"));

        Assert.Equal(ReplacementStatus.AppliedViaClipboardFallback, res.Status);
        Assert.True(backend.ClipboardRestored);
        Assert.Equal("original-clip", backend.Clipboard);
    }

    [Fact]
    public void StaleBuffer_IsRejected()
    {
        var backend = new FakeBackend { CurrentText = "I think we has already edited this." };
        var engine = new TextReplacementEngine(backend);

        var res = engine.Apply(new TextReplacementRequest("I think we has a plan.", 8, 14, "we has", "we have"));

        Assert.Equal(ReplacementStatus.AbortedStaleText, res.Status);
        Assert.Null(backend.LastValueWritten);
    }
}

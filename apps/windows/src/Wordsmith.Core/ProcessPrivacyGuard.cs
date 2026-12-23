namespace Wordsmith.Core;

public enum AppPrivacyMode
{
    Active,
    Paused,
    ShieldedPaused,
    HardBlocked,
}

public sealed record AppRoutingDecision(
    string ProcessName,
    AppPrivacyMode Mode,
    IReadOnlyList<string> Packs,
    string Reason);

public sealed class WindowsPrivacySettings
{
    public bool MasterEnabled { get; set; } = true;

    public HashSet<string> HardBlockedProcesses { get; } = new(StringComparer.OrdinalIgnoreCase)
    {
        "1Password.exe",
        "Bitwarden.exe",
        "KeePassXC.exe",
        "KeePass.exe",
        "CredentialUIBroker.exe",
    };

    public HashSet<string> ShieldedProcesses { get; } = new(StringComparer.OrdinalIgnoreCase)
    {
        "WindowsTerminal.exe",
        "wt.exe",
        "powershell.exe",
        "pwsh.exe",
        "cmd.exe",
        "conhost.exe",
    };

    public HashSet<string> EnabledShieldedProcesses { get; } = new(StringComparer.OrdinalIgnoreCase);
    public HashSet<string> IgnoredProcesses { get; } = new(StringComparer.OrdinalIgnoreCase);
    public HashSet<string> TempPausedProcesses { get; } = new(StringComparer.OrdinalIgnoreCase);
    public List<string> DefaultPacks { get; set; } = new() { "general" };
    public Dictionary<string, List<string>> AppRoutes { get; } = new(StringComparer.OrdinalIgnoreCase)
    {
        ["slack.exe"] = new() { "general", "chat-and-prompts" },
        ["ms-teams.exe"] = new() { "general", "chat-and-prompts" },
        ["outlook.exe"] = new() { "general", "professional-email" },
        ["olk.exe"] = new() { "general", "professional-email" },
        ["Obsidian.exe"] = new() { "general", "tech-docs" },
        ["ChatGPT.exe"] = new() { "general", "prompt-optimizer" },
        ["Claude.exe"] = new() { "general", "prompt-optimizer" },
        ["WINWORD.EXE"] = new() { "general", "legal" },
    };
}

/// <summary>
/// Enforces Windows 11 privacy tiers and app-aware rule-pack routing before any text is read.
/// Password fields (`isPassword = true`) and hard-blocked processes are never inspected.
/// </summary>
public sealed class ProcessPrivacyGuard
{
    private readonly WindowsPrivacySettings _settings;

    public ProcessPrivacyGuard(WindowsPrivacySettings? settings = null)
    {
        _settings = settings ?? new WindowsPrivacySettings();
    }

    public AppRoutingDecision Evaluate(string processName, bool isPasswordField)
    {
        var normalized = NormalizeExeName(processName);

        if (isPasswordField)
        {
            return new AppRoutingDecision(
                normalized,
                AppPrivacyMode.HardBlocked,
                Array.Empty<string>(),
                "Auto-paused on UIA IsPassword control");
        }

        if (!_settings.MasterEnabled)
        {
            return new AppRoutingDecision(
                normalized,
                AppPrivacyMode.Paused,
                Array.Empty<string>(),
                "Master switch is paused");
        }

        if (_settings.HardBlockedProcesses.Contains(normalized))
        {
            return new AppRoutingDecision(
                normalized,
                AppPrivacyMode.HardBlocked,
                Array.Empty<string>(),
                "Hard-blocked process");
        }

        if (_settings.ShieldedProcesses.Contains(normalized) &&
            !_settings.EnabledShieldedProcesses.Contains(normalized))
        {
            return new AppRoutingDecision(
                normalized,
                AppPrivacyMode.ShieldedPaused,
                Array.Empty<string>(),
                "Shielded terminal (opt-in required)");
        }

        if (_settings.IgnoredProcesses.Contains(normalized) ||
            _settings.TempPausedProcesses.Contains(normalized))
        {
            return new AppRoutingDecision(
                normalized,
                AppPrivacyMode.Paused,
                Array.Empty<string>(),
                "Paused for this app");
        }

        var packs = _settings.AppRoutes.TryGetValue(normalized, out var configured)
            ? configured
            : _settings.DefaultPacks;

        return new AppRoutingDecision(
            normalized,
            AppPrivacyMode.Active,
            packs.Distinct(StringComparer.Ordinal).ToArray(),
            "Active");
    }

    public static string NormalizeExeName(string processName)
    {
        var name = Path.GetFileName(processName.Trim());
        if (string.IsNullOrEmpty(name)) return string.Empty;
        return name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? name : $"{name}.exe";
    }
}

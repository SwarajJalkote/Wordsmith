use wtw_core::{AppPrivacyMode, Engine, MacosConfig};

#[test]
fn windows_defaults_enforce_privacy_and_process_routing() {
    let cfg = MacosConfig::windows_default();

    // Password managers & credential prompts are hard-blocked (case-insensitive).
    for exe in [
        "1Password.exe",
        "1password.exe",
        "Bitwarden.exe",
        "KeePassXC.exe",
        "CredentialUIBroker.exe",
    ] {
        assert_eq!(
            cfg.resolve_for_app(exe).mode,
            AppPrivacyMode::HardBlocked,
            "{exe} must be hard-blocked"
        );
    }

    // Terminals are shielded by default.
    for exe in ["WindowsTerminal.exe", "wt.exe", "pwsh.exe", "cmd.exe"] {
        assert_eq!(
            cfg.resolve_for_app(exe).mode,
            AppPrivacyMode::ShieldedPaused,
            "{exe} must be shielded"
        );
    }

    // Known apps route to expected packs.
    let slack = cfg.resolve_for_app("slack.exe");
    assert_eq!(slack.mode, AppPrivacyMode::Active);
    assert_eq!(slack.packs, vec!["general", "chat-and-prompts"]);

    let word = cfg.resolve_for_app("WINWORD.EXE");
    assert_eq!(word.mode, AppPrivacyMode::Active);
    assert_eq!(word.packs, vec!["general", "legal"]);

    // Unknown apps fall back to general.
    let other = cfg.resolve_for_app("notepad.exe");
    assert_eq!(other.mode, AppPrivacyMode::Active);
    assert_eq!(other.packs, vec!["general"]);
}

#[test]
fn windows_toml_reference_file_parses_and_matches_defaults() {
    let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../apps/windows/config/windows.toml");
    let loaded = MacosConfig::load_or_default(&path).expect("windows.toml must parse cleanly");
    assert_eq!(loaded, MacosConfig::windows_default());

    let mut engine = Engine::new().unwrap();
    let blocked = engine.lint_for_app("I think we has a plan.", "1Password.exe", &loaded);
    assert!(blocked.diagnostics.is_empty());

    let active = engine.lint_for_app("I think we has a plan.", "outlook.exe", &loaded);
    assert!(!active.diagnostics.is_empty());
}

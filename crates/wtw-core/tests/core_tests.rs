use wtw_core::{AppPrivacyMode, Engine, MacosConfig, Severity, TextIndex};

#[test]
fn embedded_packs_compile_cleanly() {
    let engine = Engine::new().expect("embedded packs should compile");
    let packs = engine.list_packs();
    assert_eq!(packs.len(), 7);
    assert!(packs.iter().any(|p| p.id == "general" && p.always_on));
    assert!(packs.iter().any(|p| p.id == "tech-docs"));
    assert!(packs.iter().any(|p| p.id == "chat-and-prompts"));
}

#[test]
fn detects_uxpilot_notes_sample() {
    let mut engine = Engine::new().unwrap();
    let sample = "I think we has a solid plan, but the beta window is very very tight and we should make a decision on whether or not to move. Let's discuss about options for you're calendar.";
    let res = engine.lint(sample, &["general"]);

    let ids: Vec<&str> = res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    assert!(ids.contains(&"GRM-0142"), "expected GRM-0142 in {ids:?}");
    assert!(ids.contains(&"CLR-0310"), "expected CLR-0310 in {ids:?}");
    assert!(ids.contains(&"CLR-0087"), "expected CLR-0087 in {ids:?}");
    assert!(ids.contains(&"CLR-0219"), "expected CLR-0219 in {ids:?}");
    assert!(ids.contains(&"GRM-0508"), "expected GRM-0508 in {ids:?}");

    let grm_142 = res
        .diagnostics
        .iter()
        .find(|d| d.rule_id == "GRM-0142")
        .unwrap();
    assert_eq!(grm_142.replacement.as_deref(), Some("we have"));
    assert_eq!(grm_142.severity, Severity::Error);
}

#[test]
fn detects_uxpilot_mail_and_scratchpad_samples() {
    let mut engine = Engine::new().unwrap();

    let mail = "To be candid, their is no guarantee we land Friday, in order to facilitate the utilization of the API.";
    let mail_res = engine.lint(mail, &["general", "tech-docs"]);
    assert!(mail_res.diagnostics.iter().any(|d| d.rule_id == "GRM-0103"
        && d.replacement.as_deref() == Some("there is")));
    assert!(mail_res.diagnostics.iter().any(|d| d.rule_id == "TD003"
        && d.replacement.as_deref() == Some("to use")));

    let scratchpad = "The endpoint was configured by the admin, and you should basically utilize get_user_profile in order to fetch data. It is not uncommon to fail.";
    let sp_res = engine.lint(scratchpad, &["general", "tech-docs"]);
    let ids: Vec<&str> = sp_res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    assert!(ids.contains(&"TD002"));
    assert!(ids.contains(&"TD001"));
    assert!(ids.contains(&"TD004"));
    assert!(ids.contains(&"TD005"));
    assert!(ids.contains(&"CLR-0088"));
    assert!(ids.contains(&"GRM-0105"));
}

#[test]
fn computes_exact_utf16_spans_across_emojis_and_multiline() {
    let text = "🚀 Café\nWe has teh bug.";
    let index = TextIndex::new(text);

    // "🚀" is 4 UTF-8 bytes / 2 UTF-16 code units.
    // "🚀 Café\n" is: 4 + 1 + 3 + 2 (é) + 1 (\n) = 11? Wait: C(1)a(1)f(1)é(2) = 5 bytes, so 4+1+5+1 = 11 bytes.
    // In UTF-16: 🚀(2) + ' '(1) + C(1)a(1)f(1)é(1) + '\n'(1) = 8 UTF-16 units.
    let we_has_byte = text.find("We has").unwrap();
    let span = index.span(we_has_byte, we_has_byte + "We has".len());
    assert_eq!(span.line, 2);
    assert_eq!(span.column, 1);
    assert_eq!(span.utf16_start, 8);
    assert_eq!(span.utf16_end, 14);

    let mut engine = Engine::new().unwrap();
    let res = engine.lint(text, &["general"]);
    let grm = res.diagnostics.iter().find(|d| d.rule_id == "GRM-0142").unwrap();
    assert_eq!(grm.span.utf16_start, 8);
    assert_eq!(grm.replacement.as_deref(), Some("We have"));

    let typo = res.diagnostics.iter().find(|d| d.rule_id == "GRM-0101").unwrap();
    assert_eq!(typo.matched_text, "teh");
    assert_eq!(typo.replacement.as_deref(), Some("the"));
}

#[test]
fn masks_code_blocks_inline_code_and_urls() {
    let mut engine = Engine::new().unwrap();
    let text = "Check `get_user_profile` or https://example.com/get_user_profile/simply.\n\n```rust\nlet my_var_name = \"simply\";\n```\n";
    let res = engine.lint(text, &["general", "tech-docs"]);
    assert!(
        res.diagnostics.is_empty(),
        "expected code & URLs to be masked, got {:?}",
        res.diagnostics
    );
}

#[test]
fn respects_custom_dictionary_and_rule_toggles() {
    let mut engine = Engine::new().unwrap();
    engine.dictionary_mut().add("teh");
    engine.set_rule_enabled("TD001", false);

    let res = engine.lint("teh code is simply fast", &["general", "tech-docs"]);
    assert!(res.diagnostics.is_empty());
}

#[test]
fn enforces_app_routing_and_privacy_tiers() {
    let cfg = MacosConfig::default();
    assert_eq!(
        cfg.resolve_for_app("com.1password.1password").mode,
        AppPrivacyMode::HardBlocked
    );
    assert_eq!(
        cfg.resolve_for_app("com.apple.Terminal").mode,
        AppPrivacyMode::ShieldedPaused
    );

    let slack = cfg.resolve_for_app("com.tinyspeck.slackmacgap");
    assert_eq!(slack.mode, AppPrivacyMode::Active);
    assert_eq!(slack.packs, vec!["general", "chat-and-prompts"]);

    let mut engine = Engine::new().unwrap();
    let blocked_res = engine.lint_for_app("we has teh bug", "com.1password.1password", &cfg);
    assert!(blocked_res.diagnostics.is_empty());
}

#[test]
fn imports_custom_toml_pack_and_records_telemetry() {
    let mut engine = Engine::new().unwrap();
    let custom = r#"
[pack]
id = "custom-style"
name = "Custom Style"

[[rules]]
id = "CS001"
name = "avoid-synergy"
category = "style"
severity = "info"
pattern = '\bsynergy\b'
case_insensitive = true
message = "Avoid buzzword '{match}'."
replacement = "collaboration"
"#;
    let id = engine.import_pack_toml(custom, "custom.toml").unwrap();
    assert_eq!(id, "custom-style");

    let res = engine.lint("We need synergy now.", &["custom-style"]);
    assert_eq!(res.diagnostics.len(), 1);
    assert_eq!(res.diagnostics[0].replacement.as_deref(), Some("collaboration"));
    assert_eq!(engine.telemetry().hit_count("CS001"), 1);
    assert_eq!(engine.telemetry().words_checked_today, 4);
}

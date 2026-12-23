use wtw_core::{
    AppPrivacyMode, Category, Dictionary, DictionaryEntry, DictionaryEntryType, DictionaryScope,
    Engine, MacosConfig, Severity, TelemetryStore, TextIndex, MAX_LATENCY_SAMPLES,
};

#[test]
fn embedded_packs_compile_cleanly() {
    let engine = Engine::new().expect("embedded packs should compile");
    let packs = engine.list_packs();
    assert_eq!(packs.len(), 11);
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

#[test]
fn dictionary_toml_roundtrip_scoping_and_import_export() {
    let mut dict = Dictionary::new();
    assert!(dict.add_entry(DictionaryEntry::new(
        "SQLCipher",
        DictionaryEntryType::Brand,
        DictionaryScope::AllApps,
    )));
    assert!(!dict.add_entry(DictionaryEntry::new(
        "sqlcipher",
        DictionaryEntryType::Brand,
        DictionaryScope::AllApps,
    )));
    assert!(dict.add_entry(DictionaryEntry::new(
        "simply",
        DictionaryEntryType::Jargon,
        DictionaryScope::App("md.obsidian".to_string()),
    )));
    assert!(dict.add_entry(DictionaryEntry::new(
        "TD001",
        DictionaryEntryType::IgnoreRule,
        DictionaryScope::App("com.tinyspeck.slackmacgap".to_string()),
    )));
    dict.record_false_flag_avoided(5);

    assert!(dict.contains("SQLCipher"));
    assert!(dict.contains_for_app("simply", Some("md.obsidian")));
    assert!(!dict.contains_for_app("simply", Some("com.apple.mail")));
    assert!(dict.is_rule_ignored("TD001", "avoid-weasel-words", Some("com.tinyspeck.slackmacgap")));
    assert!(!dict.is_rule_ignored("TD001", "avoid-weasel-words", Some("md.obsidian")));

    let toml_out = dict.export_toml().expect("TOML export should succeed");
    let mut imported = Dictionary::new();
    let added = imported
        .import_toml(&toml_out)
        .expect("TOML import should succeed");
    assert_eq!(added, 3);
    assert_eq!(imported.false_flags_avoided(), 5);

    let plain = imported.export_plain_text();
    assert!(plain.contains("sqlcipher"));
    assert!(plain.contains("simply"));
    assert!(!plain.contains("td001"));

    let mut from_plain = Dictionary::new();
    assert_eq!(from_plain.import_plain_text("# comment\nKubernetes\nTauri\n"), 2);
    assert!(from_plain.contains("kubernetes"));
    assert!(from_plain.contains("tauri"));

    let tmp_path = std::env::temp_dir().join("wordsmith_test_dictionary.toml");
    dict.save(&tmp_path).expect("save dictionary.toml");
    let reloaded = Dictionary::load_or_empty(&tmp_path).expect("reload dictionary.toml");
    assert_eq!(reloaded.len(), dict.len());
    assert_eq!(reloaded.false_flags_avoided(), 5);
    let _ = std::fs::remove_file(&tmp_path);
}

#[test]
fn engine_applies_scoped_dictionary_and_counts_false_flags_avoided() {
    let mut cfg = MacosConfig::default();
    cfg.routing.apps.insert(
        "com.tinyspeck.slackmacgap".to_string(),
        vec!["general".into(), "tech-docs".into()],
    );
    cfg.routing
        .apps
        .insert("md.obsidian".to_string(), vec!["general".into(), "tech-docs".into()]);

    let mut engine = Engine::new().unwrap();
    engine.dictionary_mut().add_entry(DictionaryEntry::new(
        "TD001",
        DictionaryEntryType::IgnoreRule,
        DictionaryScope::App("com.tinyspeck.slackmacgap".to_string()),
    ));
    engine.dictionary_mut().add_entry(DictionaryEntry::new(
        "teh",
        DictionaryEntryType::Jargon,
        DictionaryScope::AllApps,
    ));

    let slack_res = engine.lint_for_app("teh code is simply fast", "com.tinyspeck.slackmacgap", &cfg);
    assert!(
        slack_res.diagnostics.is_empty(),
        "expected both typo and TD001 suppressed in Slack, got {:?}",
        slack_res.diagnostics
    );
    assert_eq!(engine.dictionary().false_flags_avoided(), 2);

    // Outside Slack, TD001 should still fire when tech-docs is active
    let obsidian_res = engine.lint_for_app("simply fast", "md.obsidian", &cfg);
    assert!(obsidian_res.diagnostics.iter().any(|d| d.rule_id == "TD001"));
}

#[test]
fn telemetry_tracks_overview_metrics_ring_buffer_and_rollover() {
    let mut store = TelemetryStore::new();
    let day0 = store.day_epoch;

    store.record_lint_with_categories(
        100,
        2_000,
        vec![("GRM-0142", Category::Grammar), ("CLR-0310", Category::Clarity)],
    );
    store.record_lint_with_categories(50, 9_000, vec![("TD002", Category::Style)]);
    store.record_suggestion_shown(10);
    store.record_suggestion_accepted(7);
    store.record_dismissed_term("Northbeam");
    store.record_dismissed_term("Northbeam");
    store.record_dismissed_term("Tauri");
    store.record_dismissed_term("Tauri");
    store.record_dismissed_term("Tauri");
    store.record_dismissed_term("OnceOnly");

    let snap = store.snapshot(5);
    assert_eq!(snap.bytes_sent, 0);
    assert_eq!(snap.words_checked_today, 150);
    assert_eq!(snap.suggestions_shown, 10);
    assert_eq!(snap.suggestions_accepted, 7);
    assert!((store.acceptance_rate() - 0.7).abs() < 1e-9);
    assert_eq!(snap.p99_latency_ms, 9);
    assert_eq!(snap.weekly_issues.len(), 7);
    let today_bucket = snap.weekly_issues.last().unwrap();
    assert_eq!(today_bucket.day_epoch, day0);
    assert_eq!(today_bucket.grammar, 1);
    assert_eq!(today_bucket.clarity, 1);
    assert_eq!(today_bucket.style, 1);
    assert_eq!(snap.suggested_dictionary_words, vec!["Tauri", "Northbeam"]);

    // Verify ring buffer stays bounded
    for i in 0..(MAX_LATENCY_SAMPLES + 20) {
        store.record_lint(1, (i as u64) * 100, std::iter::empty());
    }
    assert_eq!(store.latency_samples_us.len(), MAX_LATENCY_SAMPLES);

    // Next-day rollover preserves yesterday count
    let prev_today = store.words_checked_today;
    store.roll_day_to(day0 + 1);
    assert_eq!(store.words_checked_yesterday, prev_today);
    assert_eq!(store.words_checked_today, 0);

    // Skipping multiple days clears yesterday count
    store.roll_day_to(day0 + 5);
    assert_eq!(store.words_checked_yesterday, 0);

    // Backward-compatible deserialization of legacy stats.json
    let legacy_json = r#"{
        "day_epoch": 20000,
        "words_checked_today": 42,
        "total_lint_us": 3000,
        "lint_runs_today": 1,
        "rule_hits": { "GRM-0142": 2 }
    }"#;
    let parsed: TelemetryStore = serde_json::from_str(legacy_json).expect("legacy JSON parses");
    assert_eq!(parsed.words_checked_today, 42);
    assert_eq!(parsed.words_checked_yesterday, 0);
    assert_eq!(parsed.hit_count("GRM-0142"), 2);
}

#[test]
fn spellchecker_catches_thans_and_variants_live() {
    let mut engine = Engine::new().unwrap();
    let sample = "Hi Dana,\n\nThans for sending over the roadmap. Also thaks and thakns!";
    let res = engine.lint(sample, &["general"]);

    let flagged: Vec<(&str, Option<&str>)> = res
        .diagnostics
        .iter()
        .filter(|d| d.rule_id == "GRM-0102")
        .map(|d| (d.matched_text.as_str(), d.replacement.as_deref()))
        .collect();

    assert!(
        flagged.contains(&("Thans", Some("Thanks"))),
        "expected Thans -> Thanks in {flagged:?}"
    );
    assert!(
        flagged.contains(&("thaks", Some("thanks"))),
        "expected thaks -> thanks in {flagged:?}"
    );
    assert!(
        flagged.contains(&("thakns", Some("thanks"))),
        "expected thakns -> thanks in {flagged:?}"
    );
}

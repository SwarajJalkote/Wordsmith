use wtw_core::{count_words_multilingual, Engine, Language, MacosConfig};

fn utf16_slice(text: &str, start: usize, end: usize) -> String {
    let units: Vec<u16> = text.encode_utf16().collect();
    String::from_utf16(&units[start..end]).expect("valid UTF-16 span boundaries")
}

#[test]
fn detects_and_lints_all_five_languages_with_exact_utf16_spans() {
    let mut engine = Engine::new().expect("all 11 embedded packs compile");
    let cfg = MacosConfig::default();

    // 1. English (en)
    let en = "Please review this; I think we has a solid plan.";
    let (lang, res) = engine.lint_auto_language(en, None, &cfg);
    assert_eq!(lang, Language::En);
    assert!(res.diagnostics.iter().any(|d| d.rule_id == "GRM-0142"));
    for d in &res.diagnostics {
        assert_eq!(utf16_slice(en, d.span.utf16_start, d.span.utf16_end), d.matched_text);
    }

    // 2. Spanish (es)
    let es = "Hola, es muy muy importante qeu revises esto antes de subir arriba.";
    let (lang, res) = engine.lint_auto_language(es, None, &cfg);
    assert_eq!(lang, Language::Es);
    let ids: Vec<&str> = res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    assert!(ids.contains(&"ES-001"), "missing ES-001 in {ids:?}");
    assert!(ids.contains(&"ES-006"), "missing ES-006 in {ids:?}");
    assert!(ids.contains(&"ES-002"), "missing ES-002 in {ids:?}");
    for d in &res.diagnostics {
        assert_eq!(utf16_slice(es, d.span.utf16_start, d.span.utf16_end), d.matched_text);
    }

    // 3. Mandarin Chinese (zh)
    let zh = "我觉得这个计划非常非常棒，但是的的细节需要确认，请看这里,谢谢。";
    let (lang, res) = engine.lint_auto_language(zh, None, &cfg);
    assert_eq!(lang, Language::Zh);
    assert!(res.word_count >= 25, "expected CJK char token count >= 25, got {}", res.word_count);
    let ids: Vec<&str> = res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    assert!(ids.contains(&"ZH-001"), "missing ZH-001 in {ids:?}");
    assert!(ids.contains(&"ZH-002"), "missing ZH-002 in {ids:?}");
    assert!(ids.contains(&"ZH-004"), "missing ZH-004 in {ids:?}");
    let comma = res.diagnostics.iter().find(|d| d.rule_id == "ZH-004").unwrap();
    assert_eq!(comma.replacement.as_deref(), Some("里，谢"));
    for d in &res.diagnostics {
        assert_eq!(utf16_slice(zh, d.span.utf16_start, d.span.utf16_end), d.matched_text);
    }

    // 4. Hindi (hi)
    let hi = "कृपया करके आप यहाँ वापस लौट आइए, बहुत बहुत धन्यवाद।।";
    let (lang, res) = engine.lint_auto_language(hi, None, &cfg);
    assert_eq!(lang, Language::Hi);
    let ids: Vec<&str> = res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    assert!(ids.contains(&"HI-002"), "missing HI-002 in {ids:?}");
    assert!(ids.contains(&"HI-003"), "missing HI-003 in {ids:?}");
    assert!(ids.contains(&"HI-001"), "missing HI-001 in {ids:?}");
    assert!(ids.contains(&"HI-005"), "missing HI-005 in {ids:?}");
    for d in &res.diagnostics {
        assert_eq!(utf16_slice(hi, d.span.utf16_start, d.span.utf16_end), d.matched_text);
    }

    // 5. French (fr)
    let fr = "Bonjour, au jour d'aujourd'hui c'est très très important malgré que nous voulons faire une décision.";
    let (lang, res) = engine.lint_auto_language(fr, None, &cfg);
    assert_eq!(lang, Language::Fr);
    let ids: Vec<&str> = res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    assert!(ids.contains(&"FR-002"), "missing FR-002 in {ids:?}");
    assert!(ids.contains(&"FR-001"), "missing FR-001 in {ids:?}");
    assert!(ids.contains(&"FR-006"), "missing FR-006 in {ids:?}");
    assert!(ids.contains(&"FR-005"), "missing FR-005 in {ids:?}");
    for d in &res.diagnostics {
        assert_eq!(utf16_slice(fr, d.span.utf16_start, d.span.utf16_end), d.matched_text);
    }
}

#[test]
fn manual_language_override_and_mixed_script_utf16_spans() {
    let mut engine = Engine::new().unwrap();
    let mut cfg = MacosConfig::default();
    cfg.language = Some("fr-FR".to_string());

    let mixed = "🚀 café très très 😀";
    let (lang, res) = engine.lint_auto_language(mixed, None, &cfg);
    assert_eq!(lang, Language::Fr);
    assert_eq!(res.diagnostics.len(), 1);
    let d = &res.diagnostics[0];
    assert_eq!(d.rule_id, "FR-001");
    assert_eq!(utf16_slice(mixed, d.span.utf16_start, d.span.utf16_end), "très très");
    assert_eq!(count_words_multilingual("🚀 你好 café"), 3);
}

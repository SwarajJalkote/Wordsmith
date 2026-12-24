use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;
use wtw_byok::{
    build_request, parse_response, ByokBudgetConfig, ByokError, ByokHttpRequest,
    ByokPrivacyConfig, ByokProvider, ByokRouter, ByokSuggestionRequest, ByokTransport, CancelFlag,
    InMemorySecretStore, SecretStore,
};
use wtw_core::AppPrivacyMode;

struct MockTransport {
    calls: Arc<AtomicUsize>,
    response_body: String,
}

impl ByokTransport for MockTransport {
    fn send(&self, _request: &ByokHttpRequest) -> Result<String, ByokError> {
        self.calls.fetch_add(1, Ordering::SeqCst);
        Ok(self.response_body.clone())
    }
}

fn sample_req(provider: ByokProvider, app_id: &str, mode: AppPrivacyMode, is_pwd: bool) -> ByokSuggestionRequest {
    ByokSuggestionRequest {
        provider,
        model: None,
        custom_base_url: None,
        mode: "concise".into(),
        text: "We should basically simplify this.".into(),
        app_id: app_id.into(),
        app_mode: mode,
        is_password_field: is_pwd,
    }
}

#[test]
fn off_by_default_and_privacy_guardrails_block_transport() {
    let calls = Arc::new(AtomicUsize::new(0));
    let transport = MockTransport {
        calls: calls.clone(),
        response_body: r#"{"choices":[{"message":{"content":"Simplify this."}}]}"#.into(),
    };
    let secrets = InMemorySecretStore::new();
    secrets.set_key(ByokProvider::OpenAiMini, "sk-test".into());

    // 1. Default config is disabled.
    let mut router = ByokRouter::new(ByokPrivacyConfig::default(), ByokBudgetConfig::default());
    let err = router
        .execute(&sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, false), &secrets, &transport, &CancelFlag::new())
        .unwrap_err();
    assert_eq!(err, ByokError::Disabled);

    // 2. Enabled with allowlist still blocks password fields, HardBlocked, Shielded, and unlisted apps.
    router.privacy.enabled = true;
    router.privacy.allowed_apps = vec!["md.obsidian".into()];

    assert!(matches!(
        router.execute(&sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, true), &secrets, &transport, &CancelFlag::new()),
        Err(ByokError::PrivacyBlocked(_))
    ));
    assert!(matches!(
        router.execute(&sample_req(ByokProvider::OpenAiMini, "1Password.exe", AppPrivacyMode::HardBlocked, false), &secrets, &transport, &CancelFlag::new()),
        Err(ByokError::PrivacyBlocked(_))
    ));
    assert!(matches!(
        router.execute(&sample_req(ByokProvider::OpenAiMini, "wt.exe", AppPrivacyMode::ShieldedPaused, false), &secrets, &transport, &CancelFlag::new()),
        Err(ByokError::PrivacyBlocked(_))
    ));
    assert!(matches!(
        router.execute(&sample_req(ByokProvider::OpenAiMini, "com.apple.mail", AppPrivacyMode::Active, false), &secrets, &transport, &CancelFlag::new()),
        Err(ByokError::AppNotAllowlisted(_))
    ));

    assert_eq!(calls.load(Ordering::SeqCst), 0);
    assert_eq!(router.telemetry.snapshot().byok_blocked_by_privacy, 4);
    assert_eq!(router.telemetry.snapshot().local_bytes_sent, 0);
}

#[test]
fn builds_and_parses_all_five_providers() {
    // Gemini Flash-Lite
    let r = build_request(ByokProvider::GeminiFlashLite, None, None, "gkey", "hi", 64).unwrap();
    assert!(r.url.contains("gemini-2.5-flash-lite"));
    let p = parse_response(
        ByokProvider::GeminiFlashLite,
        r#"{"candidates":[{"content":{"parts":[{"text":"Fixed."}]}}],"usageMetadata":{"promptTokenCount":10,"candidatesTokenCount":4}}"#,
    )
    .unwrap();
    assert_eq!(p.text, "Fixed.");
    assert_eq!((p.input_tokens, p.output_tokens), (10, 4));

    // OpenAI Mini & Groq
    for prov in [ByokProvider::OpenAiMini, ByokProvider::Groq] {
        let req = build_request(prov, None, None, "key", "hi", 64).unwrap();
        assert!(req.url.ends_with("/chat/completions"));
        let parsed = parse_response(
            prov,
            r#"{"choices":[{"message":{"content":"Cleaner."}}],"usage":{"prompt_tokens":12,"completion_tokens":3}}"#,
        )
        .unwrap();
        assert_eq!(parsed.text, "Cleaner.");
    }

    // OpenAI-compatible rejects insecure non-loopback http://
    assert!(matches!(
        build_request(ByokProvider::OpenAiCompatible, None, Some("http://evil.example.com"), "k", "hi", 64),
        Err(ByokError::InvalidEndpoint(_))
    ));
    let local = build_request(ByokProvider::OpenAiCompatible, Some("my-model"), Some("http://127.0.0.1:11434/v1"), "k", "hi", 64).unwrap();
    assert_eq!(local.url, "http://127.0.0.1:11434/v1/chat/completions");

    // Claude Haiku
    let c = build_request(ByokProvider::ClaudeHaiku, None, None, "ckey", "hi", 64).unwrap();
    assert!(c.url.contains("anthropic.com"));
    let cp = parse_response(
        ByokProvider::ClaudeHaiku,
        r#"{"content":[{"text":"Polished."}],"usage":{"input_tokens":8,"output_tokens":5}}"#,
    )
    .unwrap();
    assert_eq!(cp.text, "Polished.");
    assert_eq!((cp.input_tokens, cp.output_tokens), (8, 5));
}

#[test]
fn caching_budgets_cancellation_spend_cap_and_split_telemetry() {
    let calls = Arc::new(AtomicUsize::new(0));
    let transport = MockTransport {
        calls: calls.clone(),
        response_body: r#"{"choices":[{"message":{"content":"Simplify this."}}],"usage":{"prompt_tokens":1000,"completion_tokens":500}}"#.into(),
    };
    let secrets = InMemorySecretStore::new();
    secrets.set_key(ByokProvider::OpenAiMini, "sk-test".into());

    let mut router = ByokRouter::new(
        ByokPrivacyConfig {
            enabled: true,
            allowed_apps: vec!["md.obsidian".into()],
        },
        ByokBudgetConfig {
            max_input_chars: 100,
            max_output_tokens: 128,
            daily_spend_cap_usd: 0.0002,
            max_cache_entries: 10,
        },
    );
    router.telemetry.record_local_check();

    // First call hits transport.
    let r1 = router
        .execute(&sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, false), &secrets, &transport, &CancelFlag::new())
        .unwrap();
    assert!(!r1.cache_hit);
    assert_eq!(r1.suggestion, "Simplify this.");
    assert_eq!(calls.load(Ordering::SeqCst), 1);

    // Identical second call hits cache ($0, zero extra transport call).
    let r2 = router
        .execute(&sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, false), &secrets, &transport, &CancelFlag::new())
        .unwrap();
    assert!(r2.cache_hit);
    assert_eq!(r2.estimated_cost_usd, 0.0);
    assert_eq!(calls.load(Ordering::SeqCst), 1);

    // Oversized input rejected by budget.
    let mut big = sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, false);
    big.text = "a".repeat(200);
    assert!(matches!(
        router.execute(&big, &secrets, &transport, &CancelFlag::new()),
        Err(ByokError::BudgetExceeded { .. })
    ));

    // Cancelled request rejected.
    let cancel = CancelFlag::new();
    cancel.cancel();
    assert_eq!(
        router.execute(&sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, false), &secrets, &transport, &cancel).unwrap_err(),
        ByokError::Cancelled
    );

    // Different uncached text hits daily spend cap after first call ($0.0003 >= $0.0002).
    let mut other = sample_req(ByokProvider::OpenAiMini, "md.obsidian", AppPrivacyMode::Active, false);
    other.text = "Another sentence to improve.".into();
    assert!(matches!(
        router.execute(&other, &secrets, &transport, &CancelFlag::new()),
        Err(ByokError::SpendCapExceeded { .. })
    ));

    // Split telemetry keeps local_bytes_sent == 0.
    let snap = router.telemetry.snapshot();
    assert_eq!(snap.local_bytes_sent, 0);
    assert_eq!(snap.local_checks, 1);
    assert_eq!(snap.byok_requests, 1);
    assert_eq!(snap.byok_cache_hits, 1);
    assert_eq!(snap.byok_input_tokens, 1000);
    assert_eq!(snap.byok_output_tokens, 500);

    // Privacy config JSON never leaks API keys.
    let serialized = serde_json::to_string(&router.privacy).unwrap();
    assert!(!serialized.contains("sk-test"));
}

#[cfg(feature = "system-https")]
#[test]
fn system_https_transport_validates_urls_and_formats_curl_stdin_config() {
    use wtw_byok::{format_curl_config, validate_transport_url};

    assert!(validate_transport_url("https://api.openai.com/v1/chat/completions").is_ok());
    assert!(validate_transport_url("http://127.0.0.1:11434/v1/chat/completions").is_ok());
    assert!(validate_transport_url("http://evil.example.com/steal").is_err());

    let req = build_request(ByokProvider::OpenAiMini, None, None, "sk-stdin-only", "hi", 32).unwrap();
    let cfg = format_curl_config(&req);
    assert!(cfg.contains("url = \"https://api.openai.com/v1/chat/completions\""));
    assert!(cfg.contains("header = \"Authorization: Bearer sk-stdin-only\""));
}

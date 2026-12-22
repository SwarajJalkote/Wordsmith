use std::time::{Duration, Instant};
use wtw_slm::{
    build_rewrite_prompt, CancellationToken, ModelState, RewriteIntent, RewriteRequest, SlmError,
    SlmRuntime,
};

#[test]
fn catalog_load_unload_and_ram_reporting() {
    let mut runtime = SlmRuntime::new(Duration::from_secs(60));
    assert_eq!(runtime.catalog().len(), 3);
    assert_eq!(runtime.ram_used_gb(), 0.0);

    runtime.load_model("qwen-2.5-1.5b-q4", None).unwrap();
    assert_eq!(runtime.active_model_id(), Some("qwen-2.5-1.5b-q4"));
    assert!((runtime.ram_used_gb() - 1.4).abs() < 1e-9);
    assert_eq!(runtime.catalog()[0].state, ModelState::Loaded);

    let later = Instant::now() + Duration::from_secs(61);
    assert!(runtime.unload_if_idle(later));
    assert_eq!(runtime.active_model_id(), None);
    assert_eq!(runtime.ram_used_gb(), 0.0);
}

#[test]
fn validates_gguf_header_strictly() {
    let bad = std::env::temp_dir().join("bad_model.gguf");
    std::fs::write(&bad, b"NOPE").unwrap();
    assert!(matches!(
        SlmRuntime::validate_gguf_file(&bad),
        Err(SlmError::InvalidModelFile(_))
    ));
    let _ = std::fs::remove_file(&bad);

    let good = std::env::temp_dir().join("good_model.gguf");
    std::fs::write(&good, b"GGUF\x03\x00\x00\x00").unwrap();
    assert!(SlmRuntime::validate_gguf_file(&good).is_ok());
    let _ = std::fs::remove_file(&good);
}

#[test]
fn rewrite_prompt_and_cancellation() {
    let mut runtime = SlmRuntime::new(Duration::from_secs(300));
    let req = RewriteRequest {
        original_text: "  We   should   probably   simplify  this. ".into(),
        intent: RewriteIntent::CustomRule,
        custom_instruction: Some("Make it direct.".into()),
    };

    let prompt = build_rewrite_prompt(&req);
    assert!(prompt.contains("Make it direct."));
    assert!(prompt.contains("Return ONLY the rewritten text"));

    assert!(matches!(
        runtime.rewrite(&req, &CancellationToken::new()),
        Err(SlmError::NotLoaded)
    ));

    runtime.load_model("smollm2-360m-q8", None).unwrap();
    let cancelled = CancellationToken::new();
    cancelled.cancel();
    assert!(matches!(
        runtime.rewrite(&req, &cancelled),
        Err(SlmError::Cancelled)
    ));

    let resp = runtime.rewrite(&req, &CancellationToken::new()).unwrap();
    assert_eq!(resp.rewritten_text, "We should probably simplify this.");
    assert_eq!(resp.model_id, "smollm2-360m-q8");
}

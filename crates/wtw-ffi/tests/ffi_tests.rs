use serde_json::Value;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use wtw_ffi::{
    wtw_dictionary_add, wtw_dictionary_export_text, wtw_dictionary_export_toml,
    wtw_dictionary_import_text, wtw_dictionary_import_toml, wtw_dictionary_list,
    wtw_dictionary_remove, wtw_dictionary_stats, wtw_engine_free, wtw_engine_new,
    wtw_engine_new_with_config_dir, wtw_engine_version, wtw_get_config, wtw_import_pack_toml,
    wtw_lint, wtw_lint_for_app, wtw_list_packs, wtw_list_rules, wtw_record_dismissed_term,
    wtw_record_suggestion_accepted, wtw_record_suggestion_shown, wtw_set_config,
    wtw_set_pack_enabled, wtw_set_rule_enabled, wtw_string_free, wtw_telemetry_snapshot,
};

unsafe fn take_json(ptr: *mut c_char) -> Value {
    assert!(!ptr.is_null(), "FFI returned unexpected null pointer");
    let raw = CStr::from_ptr(ptr).to_str().expect("valid UTF-8 JSON").to_string();
    wtw_string_free(ptr);
    serde_json::from_str(&raw).unwrap_or_else(|e| panic!("invalid JSON ({e}): {raw}"))
}

#[test]
fn ffi_null_safety_and_version() {
    let ver = unsafe { take_json(wtw_engine_version()) };
    assert_eq!(ver["ok"], true);
    assert_eq!(ver["data"], env!("CARGO_PKG_VERSION"));

    let null_lint = unsafe { take_json(wtw_lint(std::ptr::null_mut(), std::ptr::null(), std::ptr::null())) };
    assert_eq!(null_lint["ok"], false);
    assert!(null_lint["error"].as_str().unwrap().contains("null"));

    unsafe {
        wtw_string_free(std::ptr::null_mut());
        wtw_engine_free(std::ptr::null_mut());
    }
}

#[test]
fn ffi_lint_packs_rules_and_privacy_guardrails() {
    let handle = wtw_engine_new();
    assert!(!handle.is_null());

    let packs = unsafe { take_json(wtw_list_packs(handle)) };
    assert_eq!(packs["ok"], true);
    assert_eq!(packs["data"].as_array().unwrap().len(), 11);

    let general = CString::new("general").unwrap();
    let rules = unsafe { take_json(wtw_list_rules(handle, general.as_ptr())) };
    assert_eq!(rules["ok"], true);
    assert!(!rules["data"].as_array().unwrap().is_empty());

    let text = CString::new("We has teh bug simply everywhere.").unwrap();
    let pack_json = CString::new(r#"["general","tech-docs"]"#).unwrap();
    let lint = unsafe { take_json(wtw_lint(handle, text.as_ptr(), pack_json.as_ptr())) };
    assert_eq!(lint["ok"], true);
    let diags = lint["data"]["diagnostics"].as_array().unwrap();
    assert!(diags.iter().any(|d| d["rule_id"] == "GRM-0142"));
    assert!(diags.iter().any(|d| d["rule_id"] == "TD001"));

    // Hard-blocked app must return zero diagnostics
    let blocked = CString::new("com.1password.1password").unwrap();
    let blocked_res = unsafe { take_json(wtw_lint_for_app(handle, text.as_ptr(), blocked.as_ptr())) };
    assert_eq!(blocked_res["ok"], true);
    assert!(blocked_res["data"]["diagnostics"].as_array().unwrap().is_empty());

    // Disable rule TD001 and pack tech-docs
    let rule_id = CString::new("TD001").unwrap();
    assert_eq!(unsafe { take_json(wtw_set_rule_enabled(handle, rule_id.as_ptr(), false)) }["ok"], true);
    let tech = CString::new("tech-docs").unwrap();
    assert_eq!(unsafe { take_json(wtw_set_pack_enabled(handle, tech.as_ptr(), false)) }["ok"], true);

    let after = unsafe { take_json(wtw_lint(handle, text.as_ptr(), pack_json.as_ptr())) };
    let after_diags = after["data"]["diagnostics"].as_array().unwrap();
    assert!(!after_diags.iter().any(|d| d["rule_id"] == "TD001"));

    // Import custom TOML pack
    let custom = CString::new(
        r#"
[pack]
id = "ffi-custom"
name = "FFI Custom"

[[rules]]
id = "FC001"
name = "no-synergy"
category = "style"
severity = "info"
pattern = '\bsynergy\b'
case_insensitive = true
message = "Avoid synergy."
replacement = "teamwork"
"#,
    )
    .unwrap();
    let src = CString::new("ffi-custom.toml").unwrap();
    let imported = unsafe { take_json(wtw_import_pack_toml(handle, custom.as_ptr(), src.as_ptr())) };
    assert_eq!(imported["ok"], true);
    assert_eq!(imported["data"]["pack_id"], "ffi-custom");

    let custom_text = CString::new("High synergy today.").unwrap();
    let custom_packs = CString::new(r#"["ffi-custom"]"#).unwrap();
    let custom_res = unsafe { take_json(wtw_lint(handle, custom_text.as_ptr(), custom_packs.as_ptr())) };
    assert_eq!(custom_res["data"]["diagnostics"][0]["rule_id"], "FC001");

    unsafe { wtw_engine_free(handle) };
}

#[test]
fn ffi_dictionary_telemetry_and_disk_persistence() {
    let dir = std::env::temp_dir().join("wordsmith_ffi_persist_test");
    let _ = std::fs::remove_dir_all(&dir);
    let c_dir = CString::new(dir.to_str().unwrap()).unwrap();

    let handle = unsafe { wtw_engine_new_with_config_dir(c_dir.as_ptr()) };
    assert!(!handle.is_null());

    // Add structured dictionary entry
    let entry_json = CString::new(
        r#"{
            "id": "brand-all-sqlcipher",
            "word": "SQLCipher",
            "entry_type": "brand",
            "scope": "all_apps",
            "added_at": "2026-12-22"
        }"#,
    )
    .unwrap();
    assert_eq!(unsafe { take_json(wtw_dictionary_add(handle, entry_json.as_ptr())) }["data"]["value"], true);

    let list = unsafe { take_json(wtw_dictionary_list(handle)) };
    assert_eq!(list["data"].as_array().unwrap().len(), 1);

    let exported_toml = unsafe { take_json(wtw_dictionary_export_toml(handle)) };
    assert!(exported_toml["data"].as_str().unwrap().contains("SQLCipher"));

    let import_txt = CString::new("# note\nNorthbeam\nTauri\n").unwrap();
    let txt_added = unsafe { take_json(wtw_dictionary_import_text(handle, import_txt.as_ptr())) };
    assert_eq!(txt_added["data"]["added"], 2);

    let exported_txt = unsafe { take_json(wtw_dictionary_export_text(handle)) };
    assert!(exported_txt["data"].as_str().unwrap().contains("northbeam"));

    // Import TOML round-trip
    let toml_in = CString::new(
        r#"
false_flags_avoided = 3
[[entries]]
id = "jargon-all-kube"
word = "Kubernetes"
entry_type = "jargon"
scope = "all_apps"
added_at = "2026-12-22"
"#,
    )
    .unwrap();
    let toml_added = unsafe { take_json(wtw_dictionary_import_toml(handle, toml_in.as_ptr())) };
    assert_eq!(toml_added["data"]["added"], 1);

    // Record telemetry & dismissed terms
    let term = CString::new("Rustacean").unwrap();
    assert_eq!(unsafe { take_json(wtw_record_suggestion_shown(handle, 10)) }["ok"], true);
    assert_eq!(unsafe { take_json(wtw_record_suggestion_accepted(handle, 8)) }["ok"], true);
    assert_eq!(unsafe { take_json(wtw_record_dismissed_term(handle, term.as_ptr())) }["ok"], true);
    assert_eq!(unsafe { take_json(wtw_record_dismissed_term(handle, term.as_ptr())) }["ok"], true);

    let snap = unsafe { take_json(wtw_telemetry_snapshot(handle, 5)) };
    assert_eq!(snap["data"]["bytes_sent"], 0);
    assert_eq!(snap["data"]["suggestions_shown"], 10);
    assert_eq!(snap["data"]["suggestions_accepted"], 8);
    assert_eq!(snap["data"]["suggested_dictionary_words"][0], "Rustacean");

    let stats = unsafe { take_json(wtw_dictionary_stats(handle)) };
    assert_eq!(stats["data"]["total_words"], 4);
    assert_eq!(stats["data"]["false_flags_avoided"], 3);

    // Config round-trip
    let cfg = unsafe { take_json(wtw_get_config(handle)) };
    assert_eq!(cfg["ok"], true);
    let cfg_str = CString::new(serde_json::to_string(&cfg["data"]).unwrap()).unwrap();
    assert_eq!(unsafe { take_json(wtw_set_config(handle, cfg_str.as_ptr())) }["ok"], true);

    // Remove entry and verify count
    let rm_id = CString::new("brand-all-sqlcipher").unwrap();
    assert_eq!(unsafe { take_json(wtw_dictionary_remove(handle, rm_id.as_ptr())) }["data"]["value"], true);
    unsafe { wtw_engine_free(handle) };

    // Reopen from disk and confirm persistence
    let reopened = unsafe { wtw_engine_new_with_config_dir(c_dir.as_ptr()) };
    let persisted_list = unsafe { take_json(wtw_dictionary_list(reopened)) };
    assert_eq!(persisted_list["data"].as_array().unwrap().len(), 3);
    let persisted_snap = unsafe { take_json(wtw_telemetry_snapshot(reopened, 5)) };
    assert_eq!(persisted_snap["data"]["suggestions_accepted"], 8);
    unsafe { wtw_engine_free(reopened) };

    let _ = std::fs::remove_dir_all(&dir);
}

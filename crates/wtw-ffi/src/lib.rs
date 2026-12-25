use serde::{Deserialize, Serialize};
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use wtw_core::{
    Dictionary, DictionaryEntry, DictionaryEntryType, DictionaryScope, Engine, MacosConfig,
    TelemetryStore,
};

const CONFIG_FILENAME: &str = "macos.toml";
const DICTIONARY_FILENAME: &str = "dictionary.toml";
const STATS_FILENAME: &str = "stats.json";

/// Thread-safe handle shared across Rust ↔ Swift calls.
pub struct EngineHandle {
    state: Mutex<EngineState>,
}

struct EngineState {
    engine: Engine,
    config: MacosConfig,
    config_dir: Option<PathBuf>,
}

#[derive(Serialize)]
struct FfiEnvelope<T: Serialize> {
    ok: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    data: Option<T>,
    #[serde(skip_serializing_if = "Option::is_none")]
    error: Option<String>,
}

#[derive(Serialize)]
struct DictionaryStatsPayload {
    total_words: usize,
    false_flags_avoided: u64,
    suggested_words: Vec<String>,
}

#[derive(Serialize, Deserialize)]
struct DictionaryEntryWire {
    id: String,
    word: String,
    entry_type: DictionaryEntryType,
    scope: DictionaryScope,
    added_at: String,
}

impl From<&DictionaryEntry> for DictionaryEntryWire {
    fn from(entry: &DictionaryEntry) -> Self {
        Self {
            id: entry.id.clone(),
            word: entry.word.clone(),
            entry_type: entry.entry_type,
            scope: entry.scope.clone(),
            added_at: entry.added_at.clone(),
        }
    }
}

impl From<DictionaryEntryWire> for DictionaryEntry {
    fn from(wire: DictionaryEntryWire) -> Self {
        Self {
            id: wire.id,
            word: wire.word,
            entry_type: wire.entry_type,
            scope: wire.scope,
            added_at: wire.added_at,
        }
    }
}

#[derive(Serialize)]
struct AddedCountPayload {
    added: usize,
}

#[derive(Serialize)]
struct PackIdPayload {
    pack_id: String,
}

#[derive(Serialize)]
struct BoolPayload {
    value: bool,
}

impl EngineState {
    fn new(config_dir: Option<PathBuf>) -> Result<Self, String> {
        let mut engine = Engine::new().map_err(|e| e.to_string())?;
        let config = if let Some(dir) = config_dir.as_deref() {
            let cfg = MacosConfig::load_or_default(&dir.join(CONFIG_FILENAME))
                .map_err(|e| e.to_string())?;
            let dict = Dictionary::load_or_empty(&dir.join(DICTIONARY_FILENAME))
                .map_err(|e| e.to_string())?;
            let telemetry = TelemetryStore::load_or_new(&dir.join(STATS_FILENAME))
                .map_err(|e| e.to_string())?;
            engine.apply_config(&cfg);
            engine.set_dictionary(dict);
            engine.set_telemetry(telemetry);
            cfg
        } else {
            MacosConfig::default()
        };

        Ok(Self {
            engine,
            config,
            config_dir,
        })
    }

    fn persist_config(&self) -> Result<(), String> {
        if let Some(dir) = self.config_dir.as_deref() {
            self.config
                .save(&dir.join(CONFIG_FILENAME))
                .map_err(|e| e.to_string())?;
        }
        Ok(())
    }

    fn persist_dictionary(&self) -> Result<(), String> {
        if let Some(dir) = self.config_dir.as_deref() {
            self.engine
                .dictionary()
                .save(&dir.join(DICTIONARY_FILENAME))
                .map_err(|e| e.to_string())?;
        }
        Ok(())
    }

    fn persist_telemetry(&self) -> Result<(), String> {
        if let Some(dir) = self.config_dir.as_deref() {
            self.engine
                .telemetry()
                .save(&dir.join(STATS_FILENAME))
                .map_err(|e| e.to_string())?;
        }
        Ok(())
    }

    fn sync_disabled_into_config(&mut self) {
        let mut disabled_packs = Vec::new();
        for pack in self.engine.list_packs() {
            if !pack.enabled {
                disabled_packs.push(pack.id);
            }
        }
        self.config.disabled_packs = disabled_packs;
    }
}

fn ok_json<T: Serialize>(data: T) -> *mut c_char {
    let env = FfiEnvelope {
        ok: true,
        data: Some(data),
        error: None,
    };
    let json = serde_json::to_string(&env)
        .unwrap_or_else(|e| format!(r#"{{"ok":false,"error":"serialize error: {e}"}}"#));
    to_c_string(json)
}

fn err_json(msg: impl Into<String>) -> *mut c_char {
    let env: FfiEnvelope<()> = FfiEnvelope {
        ok: false,
        data: None,
        error: Some(msg.into()),
    };
    let json = serde_json::to_string(&env)
        .unwrap_or_else(|_| r#"{"ok":false,"error":"unknown error"}"#.to_string());
    to_c_string(json)
}

fn to_c_string(s: String) -> *mut c_char {
    match CString::new(s) {
        Ok(cstr) => cstr.into_raw(),
        Err(_) => CString::new(r#"{"ok":false,"error":"interior NUL byte"}"#)
            .expect("static string has no NUL")
            .into_raw(),
    }
}

unsafe fn read_c_str<'a>(ptr: *const c_char, field: &str) -> Result<&'a str, String> {
    if ptr.is_null() {
        return Err(format!("null pointer for '{field}'"));
    }
    CStr::from_ptr(ptr)
        .to_str()
        .map_err(|e| format!("invalid UTF-8 for '{field}': {e}"))
}

fn run_guarded<F>(f: F) -> *mut c_char
where
    F: FnOnce() -> *mut c_char,
{
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(ptr) => ptr,
        Err(_) => err_json("panic caught across FFI boundary"),
    }
}

fn with_state<T, F>(handle: *mut EngineHandle, f: F) -> *mut c_char
where
    T: Serialize,
    F: FnOnce(&mut EngineState) -> Result<T, String>,
{
    run_guarded(|| {
        if handle.is_null() {
            return err_json("null EngineHandle");
        }
        let handle_ref = unsafe { &*handle };
        let mut guard = match handle_ref.state.lock() {
            Ok(g) => g,
            Err(_) => return err_json("EngineHandle mutex poisoned"),
        };
        match f(&mut guard) {
            Ok(data) => ok_json(data),
            Err(msg) => err_json(msg),
        }
    })
}

// MARK: - Lifecycle & Metadata

/// Frees a C string previously returned by any `wtw_*` function.
///
/// # Safety
/// `ptr` must be null or a pointer returned by a `wtw_*` function that has not yet been freed.
#[no_mangle]
pub unsafe extern "C" fn wtw_string_free(ptr: *mut c_char) {
    if !ptr.is_null() {
        drop(CString::from_raw(ptr));
    }
}

/// Returns the semantic version of `wtw-core` as a JSON envelope.
#[no_mangle]
pub extern "C" fn wtw_engine_version() -> *mut c_char {
    run_guarded(|| ok_json(env!("CARGO_PKG_VERSION")))
}

/// Creates a new in-memory `EngineHandle` preloaded with all embedded rule packs.
#[no_mangle]
pub extern "C" fn wtw_engine_new() -> *mut EngineHandle {
    match catch_unwind(|| EngineState::new(None)) {
        Ok(Ok(state)) => Box::into_raw(Box::new(EngineHandle {
            state: Mutex::new(state),
        })),
        _ => std::ptr::null_mut(),
    }
}

/// Creates a new `EngineHandle` backed by local files under `config_dir`
/// (`macos.toml`, `dictionary.toml`, `stats.json`).
///
/// # Safety
/// `config_dir` must be a valid NUL-terminated UTF-8 string or null.
#[no_mangle]
pub unsafe extern "C" fn wtw_engine_new_with_config_dir(
    config_dir: *const c_char,
) -> *mut EngineHandle {
    let dir = match read_c_str(config_dir, "config_dir") {
        Ok(s) if !s.trim().is_empty() => Some(Path::new(s).to_path_buf()),
        _ => None,
    };
    match catch_unwind(|| EngineState::new(dir)) {
        Ok(Ok(state)) => Box::into_raw(Box::new(EngineHandle {
            state: Mutex::new(state),
        })),
        _ => std::ptr::null_mut(),
    }
}

/// Frees an `EngineHandle` previously created by `wtw_engine_new*`.
///
/// # Safety
/// `handle` must be null or a valid pointer returned by `wtw_engine_new*` and freed once.
#[no_mangle]
pub unsafe extern "C" fn wtw_engine_free(handle: *mut EngineHandle) {
    if !handle.is_null() {
        drop(Box::from_raw(handle));
    }
}

// MARK: - Linting

/// Lints `text` using the JSON array of pack IDs in `pack_ids_json` (e.g. `["general","tech-docs"]`).
///
/// # Safety
/// `handle`, `text`, and `pack_ids_json` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_lint(
    handle: *mut EngineHandle,
    text: *const c_char,
    pack_ids_json: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let text_str = read_c_str(text, "text")?;
        let packs_raw = read_c_str(pack_ids_json, "pack_ids_json")?;
        let pack_ids: Vec<String> = serde_json::from_str(packs_raw)
            .map_err(|e| format!("invalid pack_ids_json: {e}"))?;
        let pack_refs: Vec<&str> = pack_ids.iter().map(String::as_str).collect();
        let result = state.engine.lint(text_str, &pack_refs);
        state.persist_telemetry()?;
        Ok(result)
    })
}

/// Lints `text` enforcing privacy tiers, app routing, and scoped dictionary rules for `bundle_id`.
///
/// # Safety
/// `handle`, `text`, and `bundle_id` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_lint_for_app(
    handle: *mut EngineHandle,
    text: *const c_char,
    bundle_id: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let text_str = read_c_str(text, "text")?;
        let bundle = read_c_str(bundle_id, "bundle_id")?;
        let result = state.engine.lint_for_app(text_str, bundle, &state.config);
        state.persist_telemetry()?;
        Ok(result)
    })
}

/// Lints `text` with offline language detection (`en`, `es`, `zh`, `hi`, `fr`) or an optional
/// `language_override` (`""` or `null` for auto-detect). Returns `{ ok, data: { language, result } }`.
///
/// # Safety
/// `handle` and `text` must be valid pointers; `language_override` may be null.
#[no_mangle]
pub unsafe extern "C" fn wtw_lint_auto_language(
    handle: *mut EngineHandle,
    text: *const c_char,
    language_override: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let text_str = read_c_str(text, "text")?;
        let lang_opt = if language_override.is_null() {
            state.config.language.clone()
        } else {
            let raw = read_c_str(language_override, "language_override")?;
            let trimmed = raw.trim();
            if trimmed.is_empty() || trimmed.eq_ignore_ascii_case("auto") {
                None
            } else {
                Some(trimmed.to_string())
            }
        };
        let (lang, result) = state
            .engine
            .lint_auto_language(text_str, lang_opt.as_deref(), &state.config);
        state.persist_telemetry()?;
        Ok(serde_json::json!({
            "language": format!("{lang:?}").to_lowercase(),
            "result": result,
        }))
    })
}

// MARK: - Packs & Rules

/// Lists all loaded rule packs and their enabled state.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_list_packs(handle: *mut EngineHandle) -> *mut c_char {
    with_state(handle, |state| Ok(state.engine.list_packs()))
}

/// Lists all rules in `pack_id` along with current hit counts and enabled state.
///
/// # Safety
/// `handle` and `pack_id` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_list_rules(
    handle: *mut EngineHandle,
    pack_id: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let id = read_c_str(pack_id, "pack_id")?;
        state.engine.list_rules(id).map_err(|e| e.to_string())
    })
}

/// Enables or disables a rule pack globally.
///
/// # Safety
/// `handle` and `pack_id` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_set_pack_enabled(
    handle: *mut EngineHandle,
    pack_id: *const c_char,
    enabled: bool,
) -> *mut c_char {
    with_state(handle, |state| {
        let id = read_c_str(pack_id, "pack_id")?;
        state
            .engine
            .set_pack_enabled(id, enabled)
            .map_err(|e| e.to_string())?;
        state.sync_disabled_into_config();
        state.persist_config()?;
        Ok(BoolPayload { value: enabled })
    })
}

/// Enables or disables an individual rule globally.
///
/// # Safety
/// `handle` and `rule_id` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_set_rule_enabled(
    handle: *mut EngineHandle,
    rule_id: *const c_char,
    enabled: bool,
) -> *mut c_char {
    with_state(handle, |state| {
        let id = read_c_str(rule_id, "rule_id")?;
        state.engine.set_rule_enabled(id, enabled);
        if enabled {
            state.config.disabled_rules.retain(|r| r != id);
        } else if !state.config.disabled_rules.iter().any(|r| r == id) {
            state.config.disabled_rules.push(id.to_string());
        }
        state.persist_config()?;
        Ok(BoolPayload { value: enabled })
    })
}

/// Compiles and registers a custom TOML rule pack.
///
/// # Safety
/// `handle`, `toml_str`, and `source` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_import_pack_toml(
    handle: *mut EngineHandle,
    toml_str: *const c_char,
    source: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let toml = read_c_str(toml_str, "toml_str")?;
        let src = read_c_str(source, "source")?;
        let pack_id = state
            .engine
            .import_pack_toml(toml, src)
            .map_err(|e| e.to_string())?;
        Ok(PackIdPayload { pack_id })
    })
}

// MARK: - Config (`macos.toml`)

/// Returns the current `MacosConfig` as JSON.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_get_config(handle: *mut EngineHandle) -> *mut c_char {
    with_state(handle, |state| Ok(state.config.clone()))
}

/// Updates `MacosConfig` from JSON, applies disabled packs/rules, and persists if configured.
///
/// # Safety
/// `handle` and `config_json` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_set_config(
    handle: *mut EngineHandle,
    config_json: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let raw = read_c_str(config_json, "config_json")?;
        let cfg: MacosConfig =
            serde_json::from_str(raw).map_err(|e| format!("invalid config_json: {e}"))?;
        state.engine.apply_config(&cfg);
        state.config = cfg.clone();
        state.persist_config()?;
        Ok(cfg)
    })
}

// MARK: - Custom Dictionary (`dictionary.toml`)

/// Lists all structured dictionary entries.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_list(handle: *mut EngineHandle) -> *mut c_char {
    with_state(handle, |state| {
        let entries: Vec<DictionaryEntryWire> = state
            .engine
            .dictionary()
            .entries()
            .iter()
            .map(DictionaryEntryWire::from)
            .collect();
        Ok(entries)
    })
}

/// Returns dictionary summary stats including `false_flags_avoided` and suggested words.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_stats(handle: *mut EngineHandle) -> *mut c_char {
    with_state(handle, |state| {
        Ok(DictionaryStatsPayload {
            total_words: state.engine.dictionary().len(),
            false_flags_avoided: state.engine.dictionary().false_flags_avoided(),
            suggested_words: state.engine.telemetry().suggested_dictionary_words(2, 5),
        })
    })
}

/// Adds a structured `DictionaryEntry` from JSON and persists `dictionary.toml`.
///
/// # Safety
/// `handle` and `entry_json` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_add(
    handle: *mut EngineHandle,
    entry_json: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let raw = read_c_str(entry_json, "entry_json")?;
        let wire: DictionaryEntryWire =
            serde_json::from_str(raw).map_err(|e| format!("invalid entry_json: {e}"))?;
        let added = state.engine.dictionary_mut().add_entry(wire.into());
        state.persist_dictionary()?;
        Ok(BoolPayload { value: added })
    })
}

/// Removes a dictionary entry by its `id` and persists `dictionary.toml`.
///
/// # Safety
/// `handle` and `entry_id` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_remove(
    handle: *mut EngineHandle,
    entry_id: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let id = read_c_str(entry_id, "entry_id")?;
        let removed = state.engine.dictionary_mut().remove_by_id(id);
        state.persist_dictionary()?;
        Ok(BoolPayload { value: removed })
    })
}

/// Exports the dictionary as TOML text.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_export_toml(handle: *mut EngineHandle) -> *mut c_char {
    with_state(handle, |state| {
        state
            .engine
            .dictionary()
            .export_toml()
            .map_err(|e| e.to_string())
    })
}

/// Imports entries from a TOML dictionary string and persists `dictionary.toml`.
///
/// # Safety
/// `handle` and `toml_str` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_import_toml(
    handle: *mut EngineHandle,
    toml_str: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let raw = read_c_str(toml_str, "toml_str")?;
        let added = state
            .engine
            .dictionary_mut()
            .import_toml(raw)
            .map_err(|e| e.to_string())?;
        state.persist_dictionary()?;
        Ok(AddedCountPayload { added })
    })
}

/// Exports non-rule dictionary words as newline-delimited plain text.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_export_text(handle: *mut EngineHandle) -> *mut c_char {
    with_state(handle, |state| Ok(state.engine.dictionary().export_plain_text()))
}

/// Imports words from newline-delimited plain text and persists `dictionary.toml`.
///
/// # Safety
/// `handle` and `text` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_dictionary_import_text(
    handle: *mut EngineHandle,
    text: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let raw = read_c_str(text, "text")?;
        let added = state.engine.dictionary_mut().import_plain_text(raw);
        state.persist_dictionary()?;
        Ok(AddedCountPayload { added })
    })
}

// MARK: - Telemetry / Overview (`stats.json`)

/// Returns a zero-network Overview telemetry snapshot.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_telemetry_snapshot(
    handle: *mut EngineHandle,
    top_rules_limit: u32,
) -> *mut c_char {
    with_state(handle, |state| {
        Ok(state.engine.telemetry().snapshot(top_rules_limit as usize))
    })
}

/// Records how many suggestions were displayed to the user.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_record_suggestion_shown(
    handle: *mut EngineHandle,
    count: u64,
) -> *mut c_char {
    with_state(handle, |state| {
        let mut t = state.engine.telemetry().clone();
        t.record_suggestion_shown(count);
        state.engine.set_telemetry(t);
        state.persist_telemetry()?;
        Ok(BoolPayload { value: true })
    })
}

/// Records how many suggestions were accepted by the user.
///
/// # Safety
/// `handle` must be a valid pointer.
#[no_mangle]
pub unsafe extern "C" fn wtw_record_suggestion_accepted(
    handle: *mut EngineHandle,
    count: u64,
) -> *mut c_char {
    with_state(handle, |state| {
        let mut t = state.engine.telemetry().clone();
        t.record_suggestion_accepted(count);
        state.engine.set_telemetry(t);
        state.persist_telemetry()?;
        Ok(BoolPayload { value: true })
    })
}

/// Records a dismissed term for `"Suggested from your writing"`.
///
/// # Safety
/// `handle` and `term` must be valid pointers.
#[no_mangle]
pub unsafe extern "C" fn wtw_record_dismissed_term(
    handle: *mut EngineHandle,
    term: *const c_char,
) -> *mut c_char {
    with_state(handle, |state| {
        let t_str = read_c_str(term, "term")?;
        let mut t = state.engine.telemetry().clone();
        t.record_dismissed_term(t_str);
        state.engine.set_telemetry(t);
        state.persist_telemetry()?;
        Ok(BoolPayload { value: true })
    })
}

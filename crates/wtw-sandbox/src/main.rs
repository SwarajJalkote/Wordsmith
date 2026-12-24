use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::HashSet;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use wtw_byok::{
    ByokBudgetConfig, ByokError, ByokHttpRequest, ByokPrivacyConfig, ByokProvider, ByokRouter,
    ByokSuggestionRequest, ByokTransport, CancelFlag, InMemorySecretStore, SecretStore,
    SplitTelemetry,
};
use wtw_core::{
    AppPrivacyMode, Dictionary, DictionaryEntry, DictionaryEntryType, DictionaryScope, Engine,
    EngineMode, Language, MacosConfig, TelemetryStore,
};
use wtw_slm::{CancellationToken, RewriteIntent, RewriteRequest, SlmRuntime};

mod local_llm;

const DEFAULT_ADDR: &str = "0.0.0.0:8080";
const SHOWCASE_HTML_EMBEDDED: &str = include_str!("../../../apps/website/showcase.html");
const APP_HTML_EMBEDDED: &str = include_str!("../../../apps/website/app.html");

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
struct FixHistoryEntry {
    time: String,
    category: String,
    rule_id: String,
    from: String,
    to: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
struct ByokPersistedState {
    #[serde(default = "default_byok_provider")]
    provider: ByokProvider,
    #[serde(default)]
    privacy: ByokPrivacyConfig,
    #[serde(default)]
    budget: ByokBudgetConfig,
    #[serde(default)]
    telemetry: SplitTelemetry,
}

fn default_byok_provider() -> ByokProvider {
    ByokProvider::GeminiFlashLite
}

impl Default for ByokPersistedState {
    fn default() -> Self {
        Self {
            provider: default_byok_provider(),
            privacy: ByokPrivacyConfig::default(),
            budget: ByokBudgetConfig::default(),
            telemetry: SplitTelemetry::default(),
        }
    }
}

struct SandboxState {
    engine: Engine,
    config: MacosConfig,
    slm: SlmRuntime,
    temp_paused: HashSet<String>,
    fix_history: Vec<FixHistoryEntry>,
    byok: ByokPersistedState,
    byok_secrets: InMemorySecretStore,
    data_dir: Option<PathBuf>,
}

impl SandboxState {
    fn new(data_dir: Option<PathBuf>) -> wtw_core::Result<Self> {
        let mut engine = Engine::new()?;
        let mut config = MacosConfig::default();
        let mut fix_history = Vec::new();
        let mut byok = ByokPersistedState::default();
        let mut seeded_dict = false;

        if let Some(dir) = data_dir.as_deref() {
            let _ = std::fs::create_dir_all(dir);
            let cfg_path = dir.join("macos.toml");
            let dict_path = dir.join("dictionary.toml");
            let stats_path = dir.join("stats.json");
            let hist_path = dir.join("history.json");
            let byok_path = dir.join("byok.json");

            if let Ok(loaded_cfg) = MacosConfig::load_or_default(&cfg_path) {
                config = loaded_cfg;
            }
            if dict_path.exists() {
                if let Ok(loaded_dict) = Dictionary::load_or_empty(&dict_path) {
                    engine.set_dictionary(loaded_dict);
                    seeded_dict = true;
                }
            }
            if let Ok(loaded_stats) = TelemetryStore::load_or_new(&stats_path) {
                engine.set_telemetry(loaded_stats);
            }
            if hist_path.exists() {
                if let Ok(raw) = std::fs::read_to_string(&hist_path) {
                    if let Ok(loaded_hist) = serde_json::from_str::<Vec<FixHistoryEntry>>(&raw) {
                        fix_history = loaded_hist;
                    }
                }
            }
            if byok_path.exists() {
                if let Ok(raw) = std::fs::read_to_string(&byok_path) {
                    if let Ok(loaded_byok) = serde_json::from_str::<ByokPersistedState>(&raw) {
                        byok = loaded_byok;
                    }
                }
            }
        }

        engine.apply_config(&config);
        if !seeded_dict {
            engine.dictionary_mut().add_entry(DictionaryEntry::new(
                "Kubernetes",
                DictionaryEntryType::Jargon,
                DictionaryScope::AllApps,
            ));
            engine.dictionary_mut().add_entry(DictionaryEntry::new(
                "SQLCipher",
                DictionaryEntryType::Brand,
                DictionaryScope::AllApps,
            ));
            engine.dictionary_mut().add_entry(DictionaryEntry::new(
                "Wordsmith",
                DictionaryEntryType::Brand,
                DictionaryScope::AllApps,
            ));
        }

        let st = Self {
            engine,
            config,
            slm: SlmRuntime::new(Duration::from_secs(600)),
            temp_paused: HashSet::new(),
            fix_history,
            byok,
            byok_secrets: InMemorySecretStore::new(),
            data_dir,
        };
        st.persist_all();
        Ok(st)
    }

    fn persist_all(&self) {
        let Some(dir) = self.data_dir.as_deref() else {
            return;
        };
        let _ = std::fs::create_dir_all(dir);
        let _ = self.config.save(&dir.join("macos.toml"));
        let _ = self.engine.dictionary().save(&dir.join("dictionary.toml"));
        let _ = self.engine.telemetry().save(&dir.join("stats.json"));
        if let Ok(json) = serde_json::to_string_pretty(&self.fix_history) {
            let _ = std::fs::write(dir.join("history.json"), json);
        }
        // Non-secret BYOK settings & split telemetry only — API keys stay in memory only.
        if let Ok(json) = serde_json::to_string_pretty(&self.byok) {
            let _ = std::fs::write(dir.join("byok.json"), json);
        }
    }

    fn byok_status(&self) -> Value {
        let transport_enabled = byok_transport_enabled();
        let note = if transport_enabled {
            "Opt-in HTTPS transport enabled (requires BYOK toggle + allowlist + API key)."
        } else {
            "Adapter ready (0 outbound bytes). Opt in with --features byok-https and WTW_ENABLE_BYOK_TRANSPORT=1."
        };
        json!({
            "provider": self.byok.provider,
            "default_model": self.byok.provider.default_model(),
            "privacy": self.byok.privacy,
            "budget": self.byok.budget,
            "telemetry": self.byok.telemetry.snapshot(),
            "api_key_configured": self.byok_secrets.get_key(self.byok.provider).is_some(),
            "transport_enabled": transport_enabled,
            "note": note,
        })
    }

    fn resolve_mode(&self, bundle_id: &str) -> (AppPrivacyMode, Vec<String>) {
        if self.config.master_enabled == Some(false) {
            return (AppPrivacyMode::Paused, Vec::new());
        }
        let mut decision = self.config.resolve_for_app(bundle_id);
        if decision.mode == AppPrivacyMode::Active
            && self.temp_paused.contains(&bundle_id.to_ascii_lowercase())
        {
            decision.mode = AppPrivacyMode::Paused;
            decision.packs.clear();
        }
        (decision.mode, decision.packs)
    }

    fn full_state(&self) -> Value {
        let packs = self.engine.list_packs();
        let mut rules_by_pack = serde_json::Map::new();
        for p in &packs {
            if let Ok(rules) = self.engine.list_rules(&p.id) {
                rules_by_pack.insert(p.id.clone(), json!(rules));
            }
        }
        let routes = self.build_routes();
        let snap = self.engine.telemetry().snapshot(6);
        let dict_entries = self.engine.dictionary().entries();
        let hw = self.slm.hardware_profile();

        json!({
            "version": env!("CARGO_PKG_VERSION"),
            "config": self.config,
            "packs": packs,
            "rules_by_pack": rules_by_pack,
            "routes": routes,
            "dictionary": {
                "entries": dict_entries,
                "total_words": dict_entries.len(),
                "false_flags_avoided": self.engine.dictionary().false_flags_avoided(),
                "suggested_words": snap.suggested_dictionary_words,
            },
            "telemetry": snap,
            "fix_history": self.fix_history,
            "persisted": self.data_dir.is_some(),
            "supported_languages": Language::ALL.iter().map(|l| json!({
                "code": l.code(),
                "name": l.display_name(),
                "pack_id": l.default_pack_id(),
            })).collect::<Vec<_>>(),
            "byok": self.byok_status(),
            "slm": {
                "hardware": hw,
                "active_model_id": self.slm.active_model_id(),
                "catalog": self.slm.catalog(),
            }
        })
    }

    fn build_routes(&self) -> Vec<Value> {
        let known = [
            ("com.apple.Notes", "Apple Notes"),
            ("com.apple.mail", "Apple Mail"),
            ("com.tinyspeck.slackmacgap", "Slack"),
            ("md.obsidian", "Obsidian"),
            ("com.openai.chat", "ChatGPT"),
            ("com.anthropic.claudefordesktop", "Claude Desktop"),
            ("com.microsoft.Word", "Microsoft Word"),
            ("com.1password.1password", "1Password"),
            ("com.apple.Terminal", "Terminal"),
        ];
        let mut seen = HashSet::new();
        let mut out = Vec::new();
        for (id, label) in known {
            seen.insert(id.to_string());
            let (mode, packs) = self.resolve_mode(id);
            let configured_pack = self
                .config
                .routing
                .apps
                .get(id)
                .and_then(|v| v.last().cloned())
                .or_else(|| packs.last().cloned());
            out.push(json!({
                "bundle_id": id,
                "display_name": label,
                "mode": mode,
                "assigned_pack_id": configured_pack,
            }));
        }
        for (id, packs) in &self.config.routing.apps {
            if seen.contains(id) {
                continue;
            }
            let (mode, _) = self.resolve_mode(id);
            out.push(json!({
                "bundle_id": id,
                "display_name": id,
                "mode": mode,
                "assigned_pack_id": packs.last().cloned().unwrap_or_else(|| "general".into()),
            }));
        }
        out
    }
}

#[derive(Deserialize)]
struct LintRequest {
    text: String,
    #[serde(default)]
    bundle_id: Option<String>,
    #[serde(default)]
    packs: Vec<String>,
    #[serde(default)]
    auto_language: bool,
}

#[derive(Deserialize)]
struct LanguageConfigReq {
    #[serde(default)]
    language: Option<String>,
}

#[derive(Deserialize)]
struct ByokConfigReq {
    #[serde(default)]
    enabled: Option<bool>,
    #[serde(default)]
    provider: Option<ByokProvider>,
    #[serde(default)]
    allowed_apps: Option<Vec<String>>,
    #[serde(default)]
    daily_spend_cap_usd: Option<f64>,
    #[serde(default)]
    max_input_chars: Option<usize>,
    #[serde(default)]
    max_output_tokens: Option<u32>,
}

#[derive(Deserialize)]
struct ByokKeyReq {
    provider: ByokProvider,
    api_key: String,
}

#[derive(Deserialize)]
struct ByokSuggestReq {
    text: String,
    #[serde(default = "default_byok_mode")]
    mode: String,
    #[serde(default = "default_byok_app")]
    app_id: String,
    #[serde(default)]
    model: Option<String>,
    #[serde(default)]
    custom_base_url: Option<String>,
    #[serde(default)]
    is_password_field: bool,
}

fn default_byok_mode() -> String {
    "concise".to_string()
}

fn default_byok_app() -> String {
    "wordsmith.webapp".to_string()
}

fn byok_transport_enabled() -> bool {
    cfg!(feature = "byok-https")
        && std::env::var("WTW_ENABLE_BYOK_TRANSPORT").ok().as_deref() == Some("1")
}

struct DisabledByokTransport;

impl ByokTransport for DisabledByokTransport {
    fn send(&self, _request: &ByokHttpRequest) -> Result<String, ByokError> {
        Err(ByokError::Transport(
            "Outbound HTTPS transport is disabled (start with --features byok-https and WTW_ENABLE_BYOK_TRANSPORT=1)."
                .to_string(),
        ))
    }
}

#[derive(Deserialize)]
struct TogglePackReq {
    pack_id: String,
    enabled: bool,
}

#[derive(Deserialize)]
struct ToggleRuleReq {
    rule_id: String,
    enabled: bool,
}

#[derive(Deserialize)]
struct ImportPackReq {
    toml: String,
    #[serde(default = "default_source")]
    source: String,
}

fn default_source() -> String {
    "custom.toml".to_string()
}

#[derive(Deserialize)]
struct MasterToggleReq {
    enabled: bool,
}

#[derive(Deserialize)]
struct RoutingUpdateReq {
    bundle_id: String,
    #[serde(default)]
    pack_id: Option<String>,
    #[serde(default)]
    action: Option<String>, // "pause" | "resume" | "opt_in_shielded" | "add"
}

#[derive(Deserialize)]
struct DictAddReq {
    word: String,
    #[serde(default)]
    entry_type: DictionaryEntryType,
    #[serde(default)]
    scope: DictionaryScope,
}

#[derive(Deserialize)]
struct DictRemoveReq {
    id: String,
}

#[derive(Deserialize)]
struct DictImportReq {
    format: String, // "toml" | "text"
    content: String,
}

#[derive(Deserialize)]
struct TelemetryActionReq {
    action: String, // "shown" | "accepted" | "dismiss"
    #[serde(default = "default_one")]
    count: u64,
    #[serde(default)]
    term: Option<String>,
}

fn default_one() -> u64 {
    1
}

#[derive(Deserialize)]
struct SlmModeReq {
    mode: EngineMode,
}

#[derive(Deserialize)]
struct SlmLoadReq {
    model_id: String,
}

#[derive(Deserialize)]
struct SlmRewriteReq {
    text: String,
    #[serde(default = "default_intent")]
    intent: RewriteIntent,
    #[serde(default)]
    custom_instruction: Option<String>,
}

#[derive(Deserialize)]
struct LocalPolishReq {
    text: String,
    model: String,
    #[serde(default = "default_grammar")]
    mode: String,
}

fn default_grammar() -> String {
    "grammar".to_string()
}

fn default_intent() -> RewriteIntent {
    RewriteIntent::Concise
}

#[derive(Serialize)]
struct SelfTestCase {
    name: String,
    passed: bool,
    detail: String,
}

#[derive(Serialize)]
struct SelfTestReport {
    passed: usize,
    total: usize,
    cases: Vec<SelfTestCase>,
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let addr = std::env::var("WTW_BIND_ADDR").unwrap_or_else(|_| DEFAULT_ADDR.to_string());
    let web_dir = std::env::var("WTW_WEB_DIR").ok().map(PathBuf::from);
    let data_dir = std::env::var("WTW_DATA_DIR").ok().map(PathBuf::from);
    let state = Arc::new(Mutex::new(SandboxState::new(data_dir.clone())?));

    let listener = TcpListener::bind(&addr)?;
    println!("Wordsmith Local Server listening on http://127.0.0.1:8080 (bound {addr})");
    println!("  Showcase site : http://127.0.0.1:8080/");
    println!("  Full Web App  : http://127.0.0.1:8080/app");
    if let Some(d) = data_dir {
        println!("  Data volume   : {}", d.display());
    }
    println!("Zero external requests. All linting executes locally via wtw-core & wtw-slm.");

    for stream in listener.incoming() {
        match stream {
            Ok(stream) => {
                if let Err(err) = handle_connection(stream, &state, web_dir.as_deref()) {
                    eprintln!("request error: {err}");
                }
            }
            Err(err) => eprintln!("accept error: {err}"),
        }
    }
    Ok(())
}

fn load_html(web_dir: Option<&Path>, filename: &str, fallback: &str) -> String {
    web_dir
        .map(|d| d.join(filename))
        .and_then(|p| std::fs::read_to_string(p).ok())
        .unwrap_or_else(|| fallback.to_string())
}

fn ui_version(web_dir: Option<&Path>) -> String {
    if let Some(meta) = web_dir
        .map(|d| d.join("app.html"))
        .and_then(|p| std::fs::metadata(p).ok())
    {
        let mtime = meta
            .modified()
            .ok()
            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
            .map(|d| d.as_secs())
            .unwrap_or(0);
        return format!("{}-{mtime}", meta.len());
    }
    format!("{}-{}", env!("CARGO_PKG_VERSION"), APP_HTML_EMBEDDED.len())
}

fn handle_connection(
    mut stream: TcpStream,
    state: &Arc<Mutex<SandboxState>>,
    web_dir: Option<&Path>,
) -> std::io::Result<()> {
    let mut reader = BufReader::new(stream.try_clone()?);
    let mut request_line = String::new();
    if reader.read_line(&mut request_line)? == 0 {
        return Ok(());
    }
    let parts: Vec<&str> = request_line.split_whitespace().collect();
    if parts.len() < 2 {
        return send_response(&mut stream, "400 Bad Request", "text/plain", b"Bad Request");
    }
    let method = parts[0];
    let raw_target = parts[1];
    let path = raw_target.split('?').next().unwrap_or("/");
    let query = raw_target.split('?').nth(1).unwrap_or("");

    let mut content_length = 0usize;
    loop {
        let mut header = String::new();
        if reader.read_line(&mut header)? == 0 {
            break;
        }
        let trimmed = header.trim();
        if trimmed.is_empty() {
            break;
        }
        if let Some(val) = trimmed
            .strip_prefix("Content-Length:")
            .or_else(|| trimmed.strip_prefix("content-length:"))
        {
            content_length = val.trim().parse::<usize>().unwrap_or(0);
        }
    }

    let mut body = vec![0u8; content_length.min(2_097_152)];
    if !body.is_empty() {
        reader.read_exact(&mut body)?;
    }

    match (method, path) {
        ("GET", "/") | ("GET", "/index.html") | ("GET", "/showcase") => {
            let html = load_html(web_dir, "showcase.html", SHOWCASE_HTML_EMBEDDED);
            send_response(&mut stream, "200 OK", "text/html; charset=utf-8", html.as_bytes())
        }
        ("GET", "/app") | ("GET", "/app.html") | ("GET", "/sandbox") => {
            let html = load_html(web_dir, "app.html", APP_HTML_EMBEDDED);
            send_response(&mut stream, "200 OK", "text/html; charset=utf-8", html.as_bytes())
        }
        ("GET", "/api/health") => send_json(
            &mut stream,
            &json!({
                "ok": true,
                "local_only": true,
                "bytes_sent_externally": 0,
                "ui_version": ui_version(web_dir),
            }),
        ),
        ("GET", "/api/state") => {
            let guard = state.lock().unwrap();
            send_json(&mut stream, &guard.full_state())
        }
        ("GET", "/api/packs") => {
            let guard = state.lock().unwrap();
            send_json(&mut stream, &guard.engine.list_packs())
        }
        ("GET", "/api/rules") => {
            let pack_id = query_param(query, "pack_id").unwrap_or("general");
            let guard = state.lock().unwrap();
            match guard.engine.list_rules(pack_id) {
                Ok(rules) => send_json(&mut stream, &rules),
                Err(e) => send_error(&mut stream, &e.to_string()),
            }
        }
        ("POST", "/api/lint") => {
            let req: LintRequest = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            let result = if let Some(bundle_id) = req.bundle_id.as_deref() {
                let (mode, resolved_packs) = guard.resolve_mode(bundle_id);
                if mode != AppPrivacyMode::Active {
                    json!({
                        "diagnostics": [],
                        "latency_us": 0,
                        "word_count": 0,
                        "active_packs": [],
                        "privacy_mode": mode
                    })
                } else {
                    let chosen = if req.packs.is_empty() {
                        resolved_packs
                    } else {
                        req.packs
                    };
                    let refs: Vec<&str> = chosen.iter().map(String::as_str).collect();
                    let res = guard.engine.lint_with_context(&req.text, &refs, Some(bundle_id));
                    let mut val = serde_json::to_value(res).unwrap();
                    val["privacy_mode"] = json!(mode);
                    val
                }
            } else if req.auto_language {
                let cfg = guard.config.clone();
                let (lang, res) = guard.engine.lint_auto_language(&req.text, None, &cfg);
                guard.byok.telemetry.record_local_check();
                let mut val = serde_json::to_value(res).unwrap();
                val["detected_language"] = json!(lang.code());
                val["detected_language_name"] = json!(lang.display_name());
                val
            } else {
                let chosen = if req.packs.is_empty() {
                    vec!["general".to_string()]
                } else {
                    req.packs
                };
                let refs: Vec<&str> = chosen.iter().map(String::as_str).collect();
                let res = guard.engine.lint(&req.text, &refs);
                guard.byok.telemetry.record_local_check();
                serde_json::to_value(res).unwrap()
            };
            guard.persist_all();
            send_json(&mut stream, &result)
        }
        ("POST", "/api/config/language") => {
            let req: LanguageConfigReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let normalized = match req.language.as_deref().map(str::trim) {
                None | Some("") | Some("auto") => None,
                Some(code) => match Language::from_code(code) {
                    Some(lang) => Some(lang.code().to_string()),
                    None => return send_error(&mut stream, &format!("unsupported language '{code}'")),
                },
            };
            let mut guard = state.lock().unwrap();
            guard.config.language = normalized;
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("GET", "/api/byok/status") => {
            let guard = state.lock().unwrap();
            send_json(&mut stream, &guard.byok_status())
        }
        ("POST", "/api/byok/config") => {
            let req: ByokConfigReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            if let Some(enabled) = req.enabled {
                guard.byok.privacy.enabled = enabled;
            }
            if let Some(provider) = req.provider {
                guard.byok.provider = provider;
            }
            if let Some(apps) = req.allowed_apps {
                guard.byok.privacy.allowed_apps = apps
                    .into_iter()
                    .map(|s| s.trim().to_string())
                    .filter(|s| !s.is_empty())
                    .collect();
            }
            if let Some(cap) = req.daily_spend_cap_usd {
                guard.byok.budget.daily_spend_cap_usd = cap.max(0.0);
            }
            if let Some(chars) = req.max_input_chars {
                guard.byok.budget.max_input_chars = chars.max(64);
            }
            if let Some(tokens) = req.max_output_tokens {
                guard.byok.budget.max_output_tokens = tokens.max(16);
            }
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/byok/key") => {
            let req: ByokKeyReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let guard = state.lock().unwrap();
            let trimmed = req.api_key.trim();
            if trimmed.is_empty() {
                guard.byok_secrets.delete_key(req.provider);
            } else {
                guard.byok_secrets.set_key(req.provider, trimmed.to_string());
            }
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/byok/suggest") => {
            let req: ByokSuggestReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            let (app_mode, _) = guard.resolve_mode(&req.app_id);
            let mut router =
                ByokRouter::new(guard.byok.privacy.clone(), guard.byok.budget.clone());
            router.telemetry = guard.byok.telemetry.clone();
            let sreq = ByokSuggestionRequest {
                provider: guard.byok.provider,
                model: req.model,
                custom_base_url: req.custom_base_url,
                mode: req.mode,
                text: req.text,
                app_id: req.app_id,
                app_mode,
                is_password_field: req.is_password_field,
            };
            let res = {
                #[cfg(feature = "byok-https")]
                {
                    if byok_transport_enabled() {
                        router.execute(
                            &sreq,
                            &guard.byok_secrets,
                            &wtw_byok::OsHttpsTransport::default(),
                            &CancelFlag::new(),
                        )
                    } else {
                        router.execute(
                            &sreq,
                            &guard.byok_secrets,
                            &DisabledByokTransport,
                            &CancelFlag::new(),
                        )
                    }
                }
                #[cfg(not(feature = "byok-https"))]
                {
                    router.execute(
                        &sreq,
                        &guard.byok_secrets,
                        &DisabledByokTransport,
                        &CancelFlag::new(),
                    )
                }
            };
            guard.byok.telemetry = router.telemetry;
            guard.persist_all();
            match res {
                Ok(out) => send_json(&mut stream, &out),
                Err(e) => send_error(&mut stream, &e.to_string()),
            }
        }
        ("POST", "/api/config/master") => {
            let req: MasterToggleReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            guard.config.master_enabled = Some(req.enabled);
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/packs/toggle") => {
            let req: TogglePackReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            if let Err(e) = guard.engine.set_pack_enabled(&req.pack_id, req.enabled) {
                return send_error(&mut stream, &e.to_string());
            }
            if req.enabled {
                guard.config.disabled_packs.retain(|p| p != &req.pack_id);
            } else if !guard.config.disabled_packs.contains(&req.pack_id) {
                guard.config.disabled_packs.push(req.pack_id);
            }
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/packs/import") => {
            let req: ImportPackReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            match guard.engine.import_pack_toml(&req.toml, req.source) {
                Ok(pack_id) => {
                    let mut st = guard.full_state();
                    st["imported_pack_id"] = json!(pack_id);
                    send_json(&mut stream, &st)
                }
                Err(e) => send_error(&mut stream, &e.to_string()),
            }
        }
        ("POST", "/api/rules/toggle") => {
            let req: ToggleRuleReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            guard.engine.set_rule_enabled(&req.rule_id, req.enabled);
            if req.enabled {
                guard.config.disabled_rules.retain(|r| r != &req.rule_id);
            } else if !guard.config.disabled_rules.contains(&req.rule_id) {
                guard.config.disabled_rules.push(req.rule_id);
            }
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/routing/app") => {
            let req: RoutingUpdateReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            let hard_blocked = guard
                .config
                .privacy
                .hard_blocked_bundle_ids
                .iter()
                .any(|b| b.eq_ignore_ascii_case(&req.bundle_id));
            if hard_blocked {
                return send_error(&mut stream, "hard-blocked apps cannot be modified");
            }
            if let Some(pack_id) = req.pack_id {
                let packs = if pack_id == "general" {
                    vec!["general".to_string()]
                } else {
                    vec!["general".to_string(), pack_id]
                };
                guard.config.routing.apps.insert(req.bundle_id.clone(), packs);
            }
            if let Some(action) = req.action.as_deref() {
                match action {
                    "pause" => {
                        guard.temp_paused.insert(req.bundle_id.to_ascii_lowercase());
                    }
                    "resume" => {
                        guard.temp_paused.remove(&req.bundle_id.to_ascii_lowercase());
                        guard.config.privacy.ignored_bundle_ids.retain(|b| b != &req.bundle_id);
                    }
                    "opt_in_shielded" => {
                        if !guard
                            .config
                            .privacy
                            .enabled_shielded_bundle_ids
                            .contains(&req.bundle_id)
                        {
                            guard
                                .config
                                .privacy
                                .enabled_shielded_bundle_ids
                                .push(req.bundle_id.clone());
                        }
                        guard.temp_paused.remove(&req.bundle_id.to_ascii_lowercase());
                    }
                    _ => {}
                }
            }
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/dictionary/add") => {
            let req: DictAddReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            guard.engine.dictionary_mut().add_entry(DictionaryEntry::new(req.word, req.entry_type, req.scope));
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/dictionary/remove") => {
            let req: DictRemoveReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            guard.engine.dictionary_mut().remove_by_id(&req.id);
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("GET", "/api/dictionary/export") => {
            let format = query_param(query, "format").unwrap_or("toml");
            let guard = state.lock().unwrap();
            if format == "text" {
                let txt = guard.engine.dictionary().export_plain_text();
                send_response(&mut stream, "200 OK", "text/plain; charset=utf-8", txt.as_bytes())
            } else {
                match guard.engine.dictionary().export_toml() {
                    Ok(toml) => send_response(
                        &mut stream,
                        "200 OK",
                        "text/plain; charset=utf-8",
                        toml.as_bytes(),
                    ),
                    Err(e) => send_error(&mut stream, &e.to_string()),
                }
            }
        }
        ("POST", "/api/dictionary/import") => {
            let req: DictImportReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            let added = if req.format == "text" {
                guard.engine.dictionary_mut().import_plain_text(&req.content)
            } else {
                match guard.engine.dictionary_mut().import_toml(&req.content) {
                    Ok(n) => n,
                    Err(e) => return send_error(&mut stream, &e.to_string()),
                }
            };
            guard.persist_all();
            let mut st = guard.full_state();
            st["imported_count"] = json!(added);
            send_json(&mut stream, &st)
        }
        ("POST", "/api/telemetry/action") => {
            let req: TelemetryActionReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            let mut t = guard.engine.telemetry().clone();
            match req.action.as_str() {
                "shown" => t.record_suggestion_shown(req.count),
                "accepted" => t.record_suggestion_accepted(req.count),
                "dismiss" => {
                    if let Some(term) = req.term.as_deref() {
                        t.record_dismissed_term(term);
                    }
                }
                _ => return send_error(&mut stream, "unknown telemetry action"),
            }
            guard.engine.set_telemetry(t);
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/history/add") => {
            let entry: FixHistoryEntry = match serde_json::from_slice(&body) {
                Ok(e) => e,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            guard.fix_history.insert(0, entry);
            guard.fix_history.truncate(200);
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/history/clear") => {
            let mut guard = state.lock().unwrap();
            guard.fix_history.clear();
            guard.persist_all();
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/slm/mode") => {
            let req: SlmModeReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            guard.config.slm.mode = req.mode;
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/slm/load") => {
            let req: SlmLoadReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            if let Err(e) = guard.slm.load_model(&req.model_id, None) {
                return send_error(&mut stream, &e.to_string());
            }
            guard.config.slm.mode = EngineMode::HybridLocalAi;
            guard.config.slm.active_model_id = Some(req.model_id);
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/slm/unload") => {
            let mut guard = state.lock().unwrap();
            guard.slm.unload_active_model();
            guard.config.slm.active_model_id = None;
            send_json(&mut stream, &guard.full_state())
        }
        ("POST", "/api/slm/rewrite") => {
            let req: SlmRewriteReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut guard = state.lock().unwrap();
            let rewrite_req = RewriteRequest {
                original_text: req.text,
                intent: req.intent,
                custom_instruction: req.custom_instruction,
            };
            match guard.slm.rewrite(&rewrite_req, &CancellationToken::new()) {
                Ok(resp) => send_json(&mut stream, &resp),
                Err(e) => send_error(&mut stream, &e.to_string()),
            }
        }
        ("GET", "/api/selftest") => send_json(&mut stream, &run_selftest()),
        ("GET", "/api/llm/status") => send_json(&mut stream, &local_llm::probe_status()),
        ("POST", "/api/llm/polish") => {
            let req: LocalPolishReq = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let word_count = req.text.split_whitespace().count();
            let (dictionary, lang_override) = {
                let guard = state.lock().unwrap();
                (guard.engine.dictionary().clone(), guard.config.language.clone())
            };
            match local_llm::polish_text_with_dictionary(
                &req.text,
                &req.model,
                &req.mode,
                &dictionary,
                lang_override.as_deref(),
            ) {
                Ok(res) => {
                    let mut guard = state.lock().unwrap();
                    guard.byok.telemetry.record_local_check();
                    if res.false_flags_avoided > 0 {
                        guard
                            .engine
                            .dictionary_mut()
                            .record_false_flag_avoided(res.false_flags_avoided);
                    }
                    let mut t = guard.engine.telemetry().clone();
                    let rule_tag = format!("AI-{}", res.mode.to_ascii_uppercase());
                    let cat = if res.mode == "grammar" {
                        wtw_core::Category::Grammar
                    } else if res.mode == "clarity" {
                        wtw_core::Category::Clarity
                    } else {
                        wtw_core::Category::Style
                    };
                    t.record_lint_with_categories(
                        word_count,
                        res.elapsed_ms.saturating_mul(1000),
                        std::iter::once((rule_tag.as_str(), cat)),
                    );
                    t.record_suggestion_shown(1);
                    guard.engine.set_telemetry(t);
                    guard.persist_all();
                    send_json(&mut stream, &res)
                }
                Err(e) => send_error(&mut stream, &e),
            }
        }
        _ => send_response(&mut stream, "404 Not Found", "text/plain", b"Not Found"),
    }
}

fn query_param<'a>(query: &'a str, key: &str) -> Option<&'a str> {
    query.split('&').find_map(|pair| {
        let mut it = pair.splitn(2, '=');
        let k = it.next()?;
        let v = it.next()?;
        if k == key {
            Some(v)
        } else {
            None
        }
    })
}

fn run_selftest() -> SelfTestReport {
    let mut cases = Vec::new();
    let mut engine = Engine::new().expect("embedded packs compile");

    let packs = engine.list_packs();
    cases.push(SelfTestCase {
        name: "All 11 embedded rule packs compile cleanly".into(),
        passed: packs.len() == 11,
        detail: format!("loaded {} packs", packs.len()),
    });

    let notes = "I think we has a solid plan, but the beta window is very very tight and we should make a decision on whether or not to move. Let's discuss about options for you're calendar.";
    let notes_res = engine.lint(notes, &["general"]);
    let notes_ids: Vec<&str> = notes_res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    let notes_ok = ["GRM-0142", "CLR-0310", "CLR-0087", "CLR-0219", "GRM-0508"]
        .iter()
        .all(|id| notes_ids.contains(id));
    cases.push(SelfTestCase {
        name: "Notes sample detects all 5 Grammar & Clarity rules".into(),
        passed: notes_ok,
        detail: format!("found {:?} in {}us", notes_ids, notes_res.latency_us),
    });

    let tech = "The endpoint was configured by the admin, and you should basically utilize get_user_profile in order to fetch data. It is not uncommon to fail.";
    let tech_res = engine.lint(tech, &["general", "tech-docs"]);
    let tech_ids: Vec<&str> = tech_res.diagnostics.iter().map(|d| d.rule_id.as_str()).collect();
    let tech_ok = ["TD001", "TD002", "TD004", "TD005"].iter().all(|id| tech_ids.contains(id));
    cases.push(SelfTestCase {
        name: "Tech Docs scratchpad flags active-voice, filler & camelCase".into(),
        passed: tech_ok,
        detail: format!("found {:?} in {}us", tech_ids, tech_res.latency_us),
    });

    let masked = "Check `get_user_profile` or https://example.com/simply.\n```rust\nlet x = \"simply\";\n```";
    let mask_res = engine.lint(masked, &["general", "tech-docs"]);
    cases.push(SelfTestCase {
        name: "Masks inline code, URLs, and fenced code blocks".into(),
        passed: mask_res.diagnostics.is_empty(),
        detail: format!("{} false positives", mask_res.diagnostics.len()),
    });

    let cfg = MacosConfig::default();
    let blocked = cfg.resolve_for_app("com.1password.1password").mode == AppPrivacyMode::HardBlocked;
    let blocked_res = engine.lint_for_app("We has teh bug.", "com.1password.1password", &cfg);
    cases.push(SelfTestCase {
        name: "1Password hard-blocked with zero diagnostics".into(),
        passed: blocked && blocked_res.diagnostics.is_empty(),
        detail: "AppPrivacyMode::HardBlocked".into(),
    });

    let emoji = "🚀 Café\nWe has teh bug.";
    let emoji_res = engine.lint(emoji, &["general"]);
    let grm = emoji_res.diagnostics.iter().find(|d| d.rule_id == "GRM-0142");
    let utf16_ok = grm.is_some_and(|d| d.span.utf16_start == 8 && d.span.utf16_end == 14);
    cases.push(SelfTestCase {
        name: "Exact UTF-16 spans across emojis & multiline text".into(),
        passed: utf16_ok,
        detail: grm
            .map(|d| format!("utf16 {}..{}", d.span.utf16_start, d.span.utf16_end))
            .unwrap_or_else(|| "missing GRM-0142".into()),
    });

    let mut slm = SlmRuntime::new(Duration::from_secs(60));
    let slm_ok = slm.load_model("qwen-2.5-1.5b-q4", None).is_ok()
        && slm
            .rewrite(
                &RewriteRequest {
                    original_text: "  Hello   world  ".into(),
                    intent: RewriteIntent::Concise,
                    custom_instruction: None,
                },
                &CancellationToken::new(),
            )
            .is_ok_and(|r| r.rewritten_text == "Hello world");
    cases.push(SelfTestCase {
        name: "On-device SLM runtime loads model & builds rewrite prompt".into(),
        passed: slm_ok,
        detail: "qwen-2.5-1.5b-q4".into(),
    });

    let passed = cases.iter().filter(|c| c.passed).count();
    let total = cases.len();
    SelfTestReport {
        passed,
        total,
        cases,
    }
}

fn send_json<T: Serialize>(stream: &mut TcpStream, value: &T) -> std::io::Result<()> {
    let json = serde_json::to_vec(value).unwrap_or_else(|_| b"{}".to_vec());
    send_response(stream, "200 OK", "application/json", &json)
}

fn send_error(stream: &mut TcpStream, msg: &str) -> std::io::Result<()> {
    let body = serde_json::to_vec(&json!({ "ok": false, "error": msg }))
        .unwrap_or_else(|_| b"{\"ok\":false}".to_vec());
    send_response(stream, "400 Bad Request", "application/json", &body)
}

fn send_response(
    stream: &mut TcpStream,
    status: &str,
    content_type: &str,
    body: &[u8],
) -> std::io::Result<()> {
    write!(
        stream,
        "HTTP/1.1 {status}\r\nContent-Type: {content_type}\r\nContent-Length: {}\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n",
        body.len()
    )?;
    stream.write_all(body)?;
    stream.flush()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn selftest_passes_all_cases() {
        let report = run_selftest();
        assert_eq!(report.passed, report.total, "some selftests failed");
        assert!(report.total >= 7);
    }

    #[test]
    fn sandbox_state_routes_and_dictionary_work() {
        let mut st = SandboxState::new(None).unwrap();
        assert_eq!(st.resolve_mode("com.1password.1password").0, AppPrivacyMode::HardBlocked);
        assert_eq!(st.resolve_mode("com.apple.Terminal").0, AppPrivacyMode::ShieldedPaused);
        st.temp_paused.insert("com.apple.notes".into());
        assert_eq!(st.resolve_mode("com.apple.Notes").0, AppPrivacyMode::Paused);
        let full = st.full_state();
        assert_eq!(full["packs"].as_array().unwrap().len(), 11);
        assert_eq!(full["telemetry"]["bytes_sent"], 0);
    }

    #[test]
    fn sandbox_state_persists_telemetry_history_and_dictionary() {
        let dir = std::env::temp_dir().join(format!(
            "wtw_sandbox_persist_test_{}",
            std::process::id()
        ));
        let _ = std::fs::remove_dir_all(&dir);

        {
            let mut st = SandboxState::new(Some(dir.clone())).unwrap();
            let mut t = st.engine.telemetry().clone();
            t.record_suggestion_shown(2);
            t.record_suggestion_accepted(1);
            st.engine.set_telemetry(t);
            st.engine.dictionary_mut().add_entry(DictionaryEntry::new(
                "AcmeCorp",
                DictionaryEntryType::Brand,
                DictionaryScope::AllApps,
            ));
            st.fix_history.insert(
                0,
                FixHistoryEntry {
                    time: "12:00".into(),
                    category: "grammar".into(),
                    rule_id: "AI-GRAMMAR".into(),
                    from: "we has".into(),
                    to: "we have".into(),
                },
            );
            st.persist_all();
        }

        let reloaded = SandboxState::new(Some(dir.clone())).unwrap();
        let full = reloaded.full_state();
        assert_eq!(full["persisted"], true);
        assert_eq!(full["telemetry"]["suggestions_shown"], 2);
        assert_eq!(full["telemetry"]["suggestions_accepted"], 1);
        assert_eq!(full["fix_history"].as_array().unwrap().len(), 1);
        assert_eq!(full["fix_history"][0]["rule_id"], "AI-GRAMMAR");
        assert!(reloaded
            .engine
            .dictionary()
            .entries()
            .iter()
            .any(|e| e.word == "AcmeCorp"));

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn byok_secrets_stay_in_memory_and_state_exposes_languages() {
        let mut st = SandboxState::new(None).unwrap();
        st.byok_secrets
            .set_key(ByokProvider::GeminiFlashLite, "secret-xyz".into());
        st.config.language = Some("es".into());
        let full = st.full_state();
        assert_eq!(full["supported_languages"].as_array().unwrap().len(), 5);
        assert_eq!(full["byok"]["api_key_configured"], true);
        assert_eq!(full["byok"]["privacy"]["enabled"], false);
        assert_eq!(full["byok"]["telemetry"]["local_bytes_sent"], 0);
        let serialized = serde_json::to_string(&full).unwrap();
        assert!(!serialized.contains("secret-xyz"));
        assert!(!byok_transport_enabled());
    }
}

use clap::{Parser, Subcommand};
use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::Duration;
use wtw_core::{AppPrivacyMode, Engine, MacosConfig};

const DEFAULT_OLLAMA_ADDR: &str = "127.0.0.1:11434";
const RECOMMENDED_MODEL: &str = "qwen3:1.7b";

#[derive(Parser)]
#[command(
    name = "wordsmith-linux",
    about = "Wordsmith native Linux writing assistant (100% local, zero telemetry)"
)]
struct Cli {
    /// Override config directory (defaults to ~/.config/wordsmith)
    #[arg(long, global = true)]
    config_dir: Option<PathBuf>,

    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand)]
enum Commands {
    /// Inspect display server (Wayland/X11), clipboard tools, config, and local Ollama status
    Doctor,
    /// Check text or a file with auto-detected language (en/es/zh/hi/fr)
    Check {
        /// Text to check directly (omit when using --file)
        text: Option<String>,
        /// Path to a UTF-8 text or markdown file
        #[arg(long)]
        file: Option<PathBuf>,
        /// Emit JSON instead of formatted diagnostics
        #[arg(long)]
        json: bool,
    },
    /// Show privacy routing decision for a Linux app ID / WM_CLASS
    Privacy {
        /// Application identifier (e.g. slack, 1password, alacritty, obsidian)
        app_id: String,
    },
    /// Check loopback Ollama status (127.0.0.1:11434) for optional 1-click AI rewrites
    Ollama,
    /// Run debounced clipboard/selection watcher (wl-paste on Wayland, xclip/xsel on X11)
    Daemon {
        /// Polling interval in milliseconds (minimum 250)
        #[arg(long, default_value_t = 700)]
        interval_ms: u64,
        /// Send desktop notifications via notify-send when issues are detected
        #[arg(long, default_value_t = true)]
        notify: bool,
    },
}

fn default_config_dir() -> PathBuf {
    if let Ok(xdg) = std::env::var("XDG_CONFIG_HOME") {
        if !xdg.trim().is_empty() {
            return PathBuf::from(xdg).join("wordsmith");
        }
    }
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".to_string());
    PathBuf::from(home).join(".config").join("wordsmith")
}

fn load_linux_config(dir: &Path) -> MacosConfig {
    let path = dir.join("linux.toml");
    if path.exists() {
        if let Ok(raw) = std::fs::read_to_string(&path) {
            if let Ok(cfg) = toml::from_str::<MacosConfig>(&raw) {
                return cfg;
            }
        }
    }
    MacosConfig::linux_default()
}

fn build_engine(cfg: &MacosConfig) -> Result<Engine, Box<dyn std::error::Error>> {
    let mut engine = Engine::new()?;
    engine.apply_config(cfg);
    Ok(engine)
}

fn has_cmd(name: &str) -> bool {
    Command::new("which")
        .arg(name)
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

fn detect_display_server() -> &'static str {
    if std::env::var("WAYLAND_DISPLAY").map(|v| !v.is_empty()).unwrap_or(false) {
        "wayland"
    } else if std::env::var("DISPLAY").map(|v| !v.is_empty()).unwrap_or(false) {
        "x11"
    } else {
        "headless"
    }
}

fn read_clipboard(display: &str) -> Option<String> {
    let output = match display {
        "wayland" => Command::new("wl-paste").args(["--no-newline"]).output().ok()?,
        "x11" if has_cmd("xclip") => Command::new("xclip")
            .args(["-selection", "clipboard", "-o"])
            .output()
            .ok()?,
        "x11" if has_cmd("xsel") => Command::new("xsel")
            .args(["--clipboard", "--output"])
            .output()
            .ok()?,
        _ => return None,
    };
    if !output.status.success() {
        return None;
    }
    let text = String::from_utf8(output.stdout).ok()?;
    if text.trim().is_empty() || text.len() > 25_000 {
        return None;
    }
    Some(text)
}

fn notify_desktop(summary: &str, body: &str) {
    if has_cmd("notify-send") {
        let _ = Command::new("notify-send")
            .args(["--app-name=Wordsmith", summary, body])
            .status();
    }
}

/// Pure loopback-only HTTP/1.1 probe against `127.0.0.1:11434/api/tags`.
fn is_loopback_addr(addr: &str) -> bool {
    let host = addr.split(':').next().unwrap_or("");
    matches!(host, "127.0.0.1" | "localhost")
}

fn probe_local_ollama(addr: &str) -> Result<Vec<String>, String> {
    if !is_loopback_addr(addr) {
        return Err(format!("Refusing non-local Ollama address '{addr}' (privacy lock)."));
    }
    let sock = addr
        .to_socket_addrs()
        .map_err(|e| e.to_string())?
        .next()
        .ok_or_else(|| "Unable to resolve loopback address".to_string())?;
    let mut stream =
        TcpStream::connect_timeout(&sock, Duration::from_secs(1)).map_err(|e| e.to_string())?;
    let _ = stream.set_read_timeout(Some(Duration::from_secs(2)));
    let _ = stream.set_write_timeout(Some(Duration::from_secs(2)));
    stream
        .write_all(b"GET /api/tags HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n")
        .map_err(|e| e.to_string())?;
    let mut raw = String::new();
    stream.read_to_string(&mut raw).map_err(|e| e.to_string())?;
    let body = raw
        .split("\r\n\r\n")
        .nth(1)
        .ok_or_else(|| "Invalid HTTP response from local Ollama".to_string())?;
    parse_ollama_models(body)
}

fn parse_ollama_models(json_body: &str) -> Result<Vec<String>, String> {
    let val: serde_json::Value =
        serde_json::from_str(json_body).map_err(|e| format!("Invalid JSON: {e}"))?;
    let mut models = Vec::new();
    if let Some(arr) = val.get("models").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(name) = item.get("name").and_then(|v| v.as_str()) {
                models.push(name.to_string());
            }
        }
    }
    Ok(models)
}

fn run_doctor(config_dir: &Path, cfg: &MacosConfig) {
    let display = detect_display_server();
    println!("Wordsmith Linux Doctor (100% local · 0 bytes sent externally)");
    println!("  config_dir     : {}", config_dir.display());
    println!("  display_server : {display}");
    println!("  wl-paste       : {}", has_cmd("wl-paste"));
    println!("  xclip          : {}", has_cmd("xclip"));
    println!("  xsel           : {}", has_cmd("xsel"));
    println!("  notify-send    : {}", has_cmd("notify-send"));
    println!(
        "  shortcuts      : accept={}  rewrite={}",
        cfg.overlay.accept_fix_shortcut, cfg.overlay.rewrite_with_slm_shortcut
    );
    match probe_local_ollama(DEFAULT_OLLAMA_ADDR) {
        Ok(models) => {
            let has_rec = models.iter().any(|m| m.starts_with(RECOMMENDED_MODEL));
            println!(
                "  ollama         : connected (models: {}, recommended ready: {})",
                if models.is_empty() {
                    "none".to_string()
                } else {
                    models.join(", ")
                },
                has_rec
            );
        }
        Err(_) => {
            println!("  ollama         : offline (optional — install from https://ollama.com & run `ollama pull {RECOMMENDED_MODEL}`)");
        }
    }
}

fn run_daemon(cfg: &MacosConfig, interval_ms: u64, notify: bool) -> Result<(), Box<dyn std::error::Error>> {
    let display = detect_display_server();
    if display == "headless" {
        return Err("No DISPLAY or WAYLAND_DISPLAY detected. Run `wordsmith-linux check` for headless linting.".into());
    }
    let mut engine = build_engine(cfg)?;
    let sleep_dur = Duration::from_millis(interval_ms.max(250));
    let mut last_seen = String::new();
    println!("Wordsmith Linux daemon running ({display}, 0 bytes sent externally). Press Ctrl+C to stop.");

    loop {
        if let Some(text) = read_clipboard(display) {
            if text != last_seen {
                last_seen = text.clone();
                let (lang, res) = engine.lint_auto_language(&text, cfg.language.as_deref(), cfg);
                if !res.diagnostics.is_empty() {
                    let count = res.diagnostics.len();
                    let first = &res.diagnostics[0];
                    let summary = format!("Wordsmith ({:?}): {count} suggestion{}", lang, if count == 1 { "" } else { "s" });
                    let detail = format!("[{}] {}", first.rule_id, first.message);
                    println!("{summary} — {detail} ({:.2}ms)", res.latency_us as f64 / 1000.0);
                    if notify {
                        notify_desktop(&summary, &detail);
                    }
                }
            }
        }
        std::thread::sleep(sleep_dur);
    }
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let cli = Cli::parse();
    let config_dir = cli.config_dir.unwrap_or_else(default_config_dir);
    let cfg = load_linux_config(&config_dir);

    match cli.command {
        Commands::Doctor => {
            run_doctor(&config_dir, &cfg);
        }
        Commands::Check { text, file, json } => {
            let input = match (text, file) {
                (Some(t), _) => t,
                (None, Some(path)) => std::fs::read_to_string(path)?,
                (None, None) => {
                    let mut buf = String::new();
                    std::io::stdin().read_to_string(&mut buf)?;
                    buf
                }
            };
            let mut engine = build_engine(&cfg)?;
            let (lang, res) = engine.lint_auto_language(&input, cfg.language.as_deref(), &cfg);
            if json {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "language": format!("{lang:?}"),
                        "result": res,
                    }))?
                );
            } else if res.diagnostics.is_empty() {
                println!("No issues found ({:?}, {} words, {:.2}ms).", lang, res.word_count, res.latency_us as f64 / 1000.0);
            } else {
                println!(
                    "Found {} issue(s) ({:?}, {} words, {:.2}ms):",
                    res.diagnostics.len(),
                    lang,
                    res.word_count,
                    res.latency_us as f64 / 1000.0
                );
                for d in &res.diagnostics {
                    let fix = d
                        .replacement
                        .as_deref()
                        .map(|r| format!(" -> \"{r}\""))
                        .unwrap_or_default();
                    println!("  [{:?}] {} \"{}\"{}: {}", d.category, d.rule_id, d.matched_text, fix, d.message);
                }
            }
        }
        Commands::Privacy { app_id } => {
            let decision = cfg.resolve_for_app(&app_id);
            let mode = match decision.mode {
                AppPrivacyMode::Active => "active",
                AppPrivacyMode::Paused => "paused",
                AppPrivacyMode::ShieldedPaused => "shielded_paused",
                AppPrivacyMode::HardBlocked => "hard_blocked",
            };
            println!(
                "{}",
                serde_json::to_string_pretty(&serde_json::json!({
                    "app_id": decision.bundle_id,
                    "mode": mode,
                    "packs": decision.packs,
                }))?
            );
        }
        Commands::Ollama => match probe_local_ollama(DEFAULT_OLLAMA_ADDR) {
            Ok(models) => {
                let has_rec = models.iter().any(|m| m.starts_with(RECOMMENDED_MODEL));
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "connected": true,
                        "endpoint": format!("http://{DEFAULT_OLLAMA_ADDR}"),
                        "recommended_model": RECOMMENDED_MODEL,
                        "has_recommended_model": has_rec,
                        "models": models,
                    }))?
                );
            }
            Err(err) => {
                println!(
                    "{}",
                    serde_json::to_string_pretty(&serde_json::json!({
                        "connected": false,
                        "endpoint": format!("http://{DEFAULT_OLLAMA_ADDR}"),
                        "recommended_model": RECOMMENDED_MODEL,
                        "error": err,
                    }))?
                );
            }
        },
        Commands::Daemon { interval_ms, notify } => {
            run_daemon(&cfg, interval_ms, notify)?;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn linux_privacy_locks_password_managers_and_shields_terminals() {
        let cfg = MacosConfig::linux_default();
        assert_eq!(cfg.resolve_for_app("1password").mode, AppPrivacyMode::HardBlocked);
        assert_eq!(cfg.resolve_for_app("keepassxc").mode, AppPrivacyMode::HardBlocked);
        assert_eq!(cfg.resolve_for_app("alacritty").mode, AppPrivacyMode::ShieldedPaused);
        assert_eq!(cfg.resolve_for_app("gnome-terminal").mode, AppPrivacyMode::ShieldedPaused);
        let slack = cfg.resolve_for_app("slack");
        assert_eq!(slack.mode, AppPrivacyMode::Active);
        assert!(slack.packs.contains(&"chat-and-prompts".to_string()));
    }

    #[test]
    fn ollama_probe_rejects_non_loopback_hosts() {
        assert!(is_loopback_addr("127.0.0.1:11434"));
        assert!(is_loopback_addr("localhost:11434"));
        assert!(!is_loopback_addr("api.openai.com:443"));
        assert!(probe_local_ollama("example.com:11434").is_err());
    }

    #[test]
    fn parses_ollama_tags_json() {
        let models = parse_ollama_models(r#"{"models":[{"name":"qwen3:1.7b"}]}"#).unwrap();
        assert_eq!(models, vec!["qwen3:1.7b"]);
    }

    #[test]
    fn lints_text_with_linux_default_config() {
        let cfg = MacosConfig::linux_default();
        let mut engine = build_engine(&cfg).unwrap();
        let (_lang, res) = engine.lint_auto_language("I think we has a solid plan.", None, &cfg);
        assert!(res.diagnostics.iter().any(|d| d.rule_id == "GRM-0142"));
    }
}

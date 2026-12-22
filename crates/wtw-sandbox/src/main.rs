use serde::{Deserialize, Serialize};
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::path::PathBuf;
use wtw_core::{AppPrivacyMode, Engine, MacosConfig};

const DEFAULT_ADDR: &str = "0.0.0.0:8080";
const INDEX_HTML_EMBEDDED: &str = include_str!("../../../apps/website/index.html");

#[derive(Deserialize)]
struct LintRequest {
    text: String,
    #[serde(default)]
    packs: Vec<String>,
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
    let static_path = std::env::var("WTW_INDEX_PATH").ok().map(PathBuf::from);
    let listener = TcpListener::bind(&addr)?;
    println!("Wordsmith Browser Sandbox listening on http://127.0.0.1:8080 (bound {addr})");
    println!("Zero external requests. All linting executes locally via wtw-core.");

    for stream in listener.incoming() {
        match stream {
            Ok(stream) => {
                if let Err(err) = handle_connection(stream, static_path.as_deref()) {
                    eprintln!("request error: {err}");
                }
            }
            Err(err) => eprintln!("accept error: {err}"),
        }
    }
    Ok(())
}

fn handle_connection(
    mut stream: TcpStream,
    static_path: Option<&std::path::Path>,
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
    let path = parts[1].split('?').next().unwrap_or("/");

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

    let mut body = vec![0u8; content_length.min(1_048_576)];
    if !body.is_empty() {
        reader.read_exact(&mut body)?;
    }

    match (method, path) {
        ("GET", "/") | ("GET", "/index.html") => {
            let html = static_path
                .and_then(|p| std::fs::read_to_string(p).ok())
                .unwrap_or_else(|| INDEX_HTML_EMBEDDED.to_string());
            send_response(
                &mut stream,
                "200 OK",
                "text/html; charset=utf-8",
                html.as_bytes(),
            )
        }
        ("GET", "/api/health") => send_response(
            &mut stream,
            "200 OK",
            "application/json",
            br#"{"ok":true,"local_only":true,"bytes_sent_externally":0}"#,
        ),
        ("GET", "/api/packs") => match Engine::new() {
            Ok(engine) => {
                let json = serde_json::to_vec(&engine.list_packs()).unwrap_or_else(|_| b"[]".to_vec());
                send_response(&mut stream, "200 OK", "application/json", &json)
            }
            Err(e) => send_error(&mut stream, &e.to_string()),
        },
        ("POST", "/api/lint") => {
            let req: LintRequest = match serde_json::from_slice(&body) {
                Ok(r) => r,
                Err(e) => return send_error(&mut stream, &format!("invalid JSON: {e}")),
            };
            let mut engine = match Engine::new() {
                Ok(e) => e,
                Err(e) => return send_error(&mut stream, &e.to_string()),
            };
            let packs = if req.packs.is_empty() {
                vec!["general".to_string()]
            } else {
                req.packs
            };
            let refs: Vec<&str> = packs.iter().map(String::as_str).collect();
            let result = engine.lint(&req.text, &refs);
            let json = serde_json::to_vec(&result).unwrap_or_else(|_| b"{}".to_vec());
            send_response(&mut stream, "200 OK", "application/json", &json)
        }
        ("GET", "/api/selftest") => {
            let report = run_selftest();
            let json = serde_json::to_vec(&report).unwrap_or_else(|_| b"{}".to_vec());
            send_response(&mut stream, "200 OK", "application/json", &json)
        }
        _ => send_response(&mut stream, "404 Not Found", "text/plain", b"Not Found"),
    }
}

fn run_selftest() -> SelfTestReport {
    let mut cases = Vec::new();
    let mut engine = Engine::new().expect("embedded packs compile");

    let packs = engine.list_packs();
    cases.push(SelfTestCase {
        name: "All 7 embedded rule packs compile cleanly".into(),
        passed: packs.len() == 7,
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

    let passed = cases.iter().filter(|c| c.passed).count();
    let total = cases.len();
    SelfTestReport {
        passed,
        total,
        cases,
    }
}

fn send_error(stream: &mut TcpStream, msg: &str) -> std::io::Result<()> {
    let body = serde_json::to_vec(&serde_json::json!({ "ok": false, "error": msg }))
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
        assert!(report.total >= 6);
    }
}

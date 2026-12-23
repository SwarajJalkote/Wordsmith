use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::{Duration, Instant};

use serde::Serialize;
use serde_json::{json, Value};
use wtw_core::mask::ExclusionMask;
use wtw_core::{detect_language, Dictionary, DictionaryEntryType, Engine, Language, SpellChecker};

pub const RECOMMENDED_MODELS: &[&str] = &["qwen3:1.7b"];

#[derive(Serialize, Clone)]
pub struct LocalModelInfo {
    pub name: String,
    pub size_bytes: u64,
    pub family: Option<String>,
    pub parameter_size: Option<String>,
    pub quantization: Option<String>,
}

#[derive(Serialize)]
pub struct LocalLlmStatus {
    pub connected: bool,
    pub endpoint: String,
    pub models: Vec<String>,
    pub model_details: Vec<LocalModelInfo>,
    pub recommended: Vec<&'static str>,
    pub error: Option<String>,
}

#[derive(Serialize)]
pub struct LocalPolishResult {
    pub rewritten_text: String,
    pub model: String,
    pub mode: String,
    pub elapsed_ms: u64,
    pub deterministic_fixes_applied: usize,
    pub false_flags_avoided: u64,
    pub local_only: bool,
}

/// Resolves the local loopback LLM endpoint (Ollama-compatible).
pub fn default_endpoint() -> String {
    std::env::var("WTW_LLM_URL").unwrap_or_else(|_| "http://host.docker.internal:11434".to_string())
}

/// Checks installed models on the local Ollama server (tries configured URL then 127.0.0.1).
pub fn probe_status() -> LocalLlmStatus {
    let primary = default_endpoint();
    let candidates = if primary.contains("host.docker.internal") {
        vec![primary.clone(), "http://127.0.0.1:11434".to_string()]
    } else {
        vec![primary.clone()]
    };

    let mut last_err = None;
    for base in candidates {
        match http_request(&base, "GET", "/api/tags", None, Duration::from_secs(2)) {
            Ok(body) => {
                if let Ok(val) = serde_json::from_str::<Value>(&body) {
                    let mut model_details = val
                        .get("models")
                        .and_then(Value::as_array)
                        .map(|arr| {
                            arr.iter()
                                .filter_map(|m| {
                                    let name = m.get("name").and_then(Value::as_str)?.to_string();
                                    let size_bytes = m.get("size").and_then(Value::as_u64).unwrap_or(0);
                                    let details = m.get("details");
                                    Some(LocalModelInfo {
                                        name,
                                        size_bytes,
                                        family: details
                                            .and_then(|d| d.get("family"))
                                            .and_then(Value::as_str)
                                            .map(String::from),
                                        parameter_size: details
                                            .and_then(|d| d.get("parameter_size"))
                                            .and_then(Value::as_str)
                                            .map(String::from),
                                        quantization: details
                                            .and_then(|d| d.get("quantization_level"))
                                            .and_then(Value::as_str)
                                            .map(String::from),
                                    })
                                })
                                .collect::<Vec<_>>()
                        })
                        .unwrap_or_default();
                    // Prefer recommended local models first (e.g. qwen3:1.7b).
                    model_details.sort_by_key(|m| {
                        RECOMMENDED_MODELS
                            .iter()
                            .position(|r| m.name.starts_with(r))
                            .unwrap_or(usize::MAX)
                    });
                    let models = model_details.iter().map(|m| m.name.clone()).collect();
                    return LocalLlmStatus {
                        connected: true,
                        endpoint: base,
                        models,
                        model_details,
                        recommended: RECOMMENDED_MODELS.to_vec(),
                        error: None,
                    };
                }
            }
            Err(e) => last_err = Some(e),
        }
    }

    LocalLlmStatus {
        connected: false,
        endpoint: primary,
        models: Vec::new(),
        model_details: Vec::new(),
        recommended: RECOMMENDED_MODELS.to_vec(),
        error: last_err,
    }
}

/// Runs Tier 1 deterministic `wtw-core` fixes first (zero hallucination, <1ms).
/// Intentionally skips fuzzy dictionary spellcheck (`GRM-0102`) so valid words not in the
/// small embedded list (like `logs`, `roll`, `asking`, `Priya`) are never corrupted before
/// reaching the local LLM, which handles context far better.
#[cfg(test)]
pub fn apply_deterministic_pass(text: &str) -> (String, usize) {
    let (out, count, _) = apply_deterministic_pass_with_dictionary(text, &Dictionary::new(), None);
    (out, count)
}

/// Same as `apply_deterministic_pass`, applying the user's Custom Dictionary allowlist,
/// `ignore_rule` entries, and optional language override (`en`/`es`/`zh`/`hi`/`fr`).
pub fn apply_deterministic_pass_with_dictionary(
    text: &str,
    dictionary: &Dictionary,
    language_override: Option<&str>,
) -> (String, usize, u64) {
    let Ok(mut engine) = Engine::new() else {
        return (text.to_string(), 0, 0);
    };
    let before_avoided = dictionary.false_flags_avoided();
    engine.set_dictionary(dictionary.clone());
    engine.set_rule_enabled("GRM-0102", false);
    let detected = language_override
        .and_then(Language::from_code)
        .unwrap_or_else(|| detect_language(text));
    let res = if detected == Language::En {
        let packs = ["general", "tech-docs", "professional-email", "chat-and-prompts"];
        engine.lint(text, &packs)
    } else {
        engine.lint(text, &[detected.default_pack_id()])
    };
    let avoided_delta = engine
        .dictionary()
        .false_flags_avoided()
        .saturating_sub(before_avoided);
    let mut fixable: Vec<_> = res
        .diagnostics
        .into_iter()
        .filter(|d| d.replacement.is_some())
        .collect();
    fixable.sort_by(|a, b| b.span.byte_start.cmp(&a.span.byte_start));

    let mut count = fixable.len();
    let mut out = text.to_string();
    for d in fixable {
        if let Some(rep) = d.replacement {
            if d.span.byte_start <= d.span.byte_end
                && d.span.byte_end <= out.len()
                && out.is_char_boundary(d.span.byte_start)
                && out.is_char_boundary(d.span.byte_end)
            {
                out.replace_range(d.span.byte_start..d.span.byte_end, &rep);
            }
        }
    }

    // Deterministic keyboard-mash recovery (e.g. `roaasdasdasddmap` -> `roadmap`,
    // `projezxczxcct` -> `project`), skipping code/URLs and Custom Dictionary entries.
    if detected == Language::En {
        let mask = ExclusionMask::build(&out);
        let checker = SpellChecker::global();
        let mut mash_edits: Vec<(usize, usize, String)> = Vec::new();
        let mut idx = 0usize;
        let bytes = out.as_bytes();
        while idx < bytes.len() {
            if bytes[idx].is_ascii_alphabetic() {
                let start = idx;
                while idx < bytes.len() && bytes[idx].is_ascii_alphabetic() {
                    idx += 1;
                }
                let prev_ok = start == 0 || bytes[start - 1] != b'_';
                let next_ok = idx == bytes.len() || bytes[idx] != b'_';
                if prev_ok && next_ok && !mask.overlaps(start, idx) {
                    let word = &out[start..idx];
                    if !dictionary.contains_for_app(word, None) {
                        if let Some(fixed) = checker.recover_keyboard_mash(word) {
                            mash_edits.push((start, idx, fixed));
                        }
                    }
                }
            } else {
                idx += 1;
            }
        }
        mash_edits.sort_by(|a, b| b.0.cmp(&a.0));
        count += mash_edits.len();
        for (s, e, rep) in mash_edits {
            out.replace_range(s..e, &rep);
        }
    }

    (out, count, avoided_delta)
}

fn build_polish_prompt(cleaned_text: &str, mode: &str, protected_terms: &[String]) -> String {
    let instruction = match mode {
        "grammar" => "Proofread this message. Fix any remaining spelling, grammar, punctuation, or wrong-word-in-context errors (for example 'waited to flag' -> 'wanted to flag', 'move the lunch' -> 'move the launch'). Keep the exact original tone, structure, and meaning.",
        "concise" => "Rewrite this message to be noticeably shorter, sharper, and direct. Remove filler words and fix any remaining spelling/grammar/context errors.",
        "professional" => "Rewrite this message in a clear, polite, executive/professional tone. Fix any remaining spelling/grammar/context errors and prefer active voice.",
        "friendly" => "Rewrite this message in a warm, natural, friendly tone while fixing any remaining spelling/grammar/context errors.",
        "clarity" => "Rewrite this message for maximum clarity using active voice and plain everyday language. Fix any remaining spelling/grammar/context errors.",
        _ => "Fix all spelling, grammar, and wrong-word-in-context errors while preserving meaning.",
    };

    let protected_rule = if protected_terms.is_empty() {
        String::new()
    } else {
        format!(
            "- NEVER alter, respell, lowercase, or replace these exact custom dictionary terms: {}.\n",
            protected_terms.join(", ")
        )
    };

    format!(
        "You are a careful local writing editor.\n\
         Task: {instruction}\n\
         Strict rules:\n\
         - Fix obviously mistyped, garbled, or keyboard-mashed everyday words (e.g. stray home-row runs like 'docuasdfment' -> 'document', 'schqweredule' -> 'schedule') when context makes the intended word clear.\n\
         - NEVER change people's names, days of the week, dates, times, numbers, or API/code identifiers (like snake_case or camelCase).\n\
         {protected_rule}\
         - Keep the exact greeting (e.g. 'Hi ...') and sign-off (e.g. 'Best, ...') if present.\n\
         - Do NOT add commentary, explanations, notes, or surrounding quotes.\n\
         - Return ONLY the revised message.\n\n\
         Message:\n{cleaned_text}\n\n\
         Revised message:"
    )
}

/// Hybrid Tier 1 -> Tier 2 rewrite: deterministic Rust fixes followed by strictly local Ollama polish.
/// Applies the user's Custom Dictionary in both the Rust pass and the LLM prompt guardrails.
pub fn polish_text_with_dictionary(
    text: &str,
    model: &str,
    mode: &str,
    dictionary: &Dictionary,
    language_override: Option<&str>,
) -> Result<LocalPolishResult, String> {
    let trimmed = text.trim();
    if trimmed.is_empty() {
        return Err("Text is empty.".to_string());
    }

    let start = Instant::now();
    let (cleaned_text, deterministic_fixes_applied, false_flags_avoided) =
        apply_deterministic_pass_with_dictionary(trimmed, dictionary, language_override);

    let protected_terms: Vec<String> = dictionary
        .entries()
        .iter()
        .filter(|e| e.entry_type != DictionaryEntryType::IgnoreRule)
        .map(|e| e.word.clone())
        .collect();
    let prompt = build_polish_prompt(&cleaned_text, mode, &protected_terms);

    let payload = json!({
        "model": model,
        "prompt": prompt,
        "stream": false,
        "think": false,
        "options": {
            "temperature": if mode == "grammar" { 0.0 } else { 0.2 }
        }
    });
    let payload_str = serde_json::to_string(&payload).map_err(|e| e.to_string())?;

    let status = probe_status();
    if !status.connected {
        return Err(
            "Local Ollama server not reachable. Start it with: ./scripts/run-docker-ollama.sh"
                .to_string(),
        );
    }

    let body = http_request(
        &status.endpoint,
        "POST",
        "/api/generate",
        Some(&payload_str),
        Duration::from_secs(90),
    )?;
    let elapsed_ms = start.elapsed().as_millis() as u64;

    let val: Value = serde_json::from_str(&body)
        .map_err(|e| format!("Invalid response from local model: {e}"))?;
    if let Some(err) = val.get("error").and_then(Value::as_str) {
        return Err(err.to_string());
    }
    let raw = val
        .get("response")
        .and_then(Value::as_str)
        .ok_or_else(|| "Local model returned no response text.".to_string())?;

    let cleaned = strip_think_tags(raw).trim().trim_matches('"').trim().to_string();
    Ok(LocalPolishResult {
        rewritten_text: cleaned,
        model: model.to_string(),
        mode: mode.to_string(),
        elapsed_ms,
        deterministic_fixes_applied,
        false_flags_avoided,
        local_only: true,
    })
}

/// Minimal HTTP/1.1 client over `std::net::TcpStream` restricted strictly to local hosts.
fn http_request(
    base_url: &str,
    method: &str,
    path: &str,
    body: Option<&str>,
    timeout: Duration,
) -> Result<String, String> {
    let stripped = base_url
        .strip_prefix("http://")
        .ok_or_else(|| "Only local http:// endpoints are supported for privacy.".to_string())?;
    let host_port = stripped.split('/').next().unwrap_or(stripped);
    let host_only = host_port.split(':').next().unwrap_or(host_port);

    // Hard privacy guardrail: refuse any non-local host!
    let is_local = host_only == "127.0.0.1"
        || host_only == "localhost"
        || host_only == "host.docker.internal"
        || host_only == "::1";
    if !is_local {
        return Err(format!("Refusing non-local LLM endpoint '{host_only}' (privacy lock)."));
    }

    let addr = host_port
        .to_socket_addrs()
        .map_err(|e| format!("Cannot resolve {host_port}: {e}"))?
        .next()
        .ok_or_else(|| format!("No socket address for {host_port}"))?;

    let mut stream = TcpStream::connect_timeout(&addr, timeout)
        .map_err(|e| format!("Cannot connect to {host_port}: {e}"))?;
    let _ = stream.set_read_timeout(Some(timeout));
    let _ = stream.set_write_timeout(Some(timeout));

    let body_bytes = body.map(str::as_bytes).unwrap_or(&[]);
    let request = if body.is_some() {
        format!(
            "{method} {path} HTTP/1.1\r\nHost: {host_port}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
            body_bytes.len()
        )
    } else {
        format!("{method} {path} HTTP/1.1\r\nHost: {host_port}\r\nConnection: close\r\n\r\n")
    };

    stream
        .write_all(request.as_bytes())
        .map_err(|e| e.to_string())?;
    if !body_bytes.is_empty() {
        stream.write_all(body_bytes).map_err(|e| e.to_string())?;
    }
    stream.flush().map_err(|e| e.to_string())?;

    let mut raw = Vec::new();
    stream.read_to_end(&mut raw).map_err(|e| e.to_string())?;
    let sep = raw
        .windows(4)
        .position(|w| w == b"\r\n\r\n")
        .ok_or_else(|| "Malformed HTTP response from local model server.".to_string())?;
    let header_str = String::from_utf8_lossy(&raw[..sep]).to_ascii_lowercase();
    let body_bytes = &raw[sep + 4..];

    if header_str.contains("transfer-encoding: chunked") {
        let decoded = decode_chunked_body(body_bytes)?;
        String::from_utf8(decoded).map_err(|e| format!("Invalid UTF-8 from local model: {e}"))
    } else {
        String::from_utf8(body_bytes.to_vec())
            .map_err(|e| format!("Invalid UTF-8 from local model: {e}"))
    }
}

fn strip_think_tags(text: &str) -> &str {
    if let Some((_, after)) = text.split_once("</think>") {
        after
    } else {
        text
    }
}

fn decode_chunked_body(mut input: &[u8]) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    loop {
        let Some(pos) = input.windows(2).position(|w| w == b"\r\n") else {
            return Err("Malformed chunked HTTP response.".to_string());
        };
        let size_line = std::str::from_utf8(&input[..pos])
            .map_err(|_| "Invalid chunk size encoding.".to_string())?;
        let size_hex = size_line.split(';').next().unwrap_or("").trim();
        let size = usize::from_str_radix(size_hex, 16)
            .map_err(|_| format!("Invalid chunk size '{size_hex}'."))?;
        input = &input[pos + 2..];
        if size == 0 {
            break;
        }
        if input.len() < size {
            return Err("Truncated chunked HTTP response.".to_string());
        }
        out.extend_from_slice(&input[..size]);
        input = &input[size..];
        if input.starts_with(b"\r\n") {
            input = &input[2..];
        }
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn refuses_non_local_llm_endpoints() {
        let res = http_request(
            "http://api.example.com:11434",
            "GET",
            "/api/tags",
            None,
            Duration::from_secs(1),
        );
        assert!(res.is_err());
        assert!(res.unwrap_err().contains("non-local"));
    }

    #[test]
    fn decodes_chunked_http_json_body() {
        let chunked = b"7\r\n{\"ok\":t\r\n4\r\nrue}\r\n0\r\n\r\n";
        let decoded = decode_chunked_body(chunked).unwrap();
        assert_eq!(String::from_utf8(decoded).unwrap(), "{\"ok\":true}");
    }

    #[test]
    fn deterministic_pass_cleans_typos_and_wordiness() {
        let (fixed, count) = apply_deterministic_pass(
            "We has to recieve the logs and dont forget to discuss about options with Priya.",
        );
        assert!(count >= 4, "expected >= 4 fixes, got {count} ({fixed})");
        assert!(fixed.contains("We have"));
        assert!(fixed.contains("receive"));
        assert!(fixed.contains("logs"), "must not corrupt 'logs': {fixed}");
        assert!(fixed.contains("don't"), "must fix 'dont' -> 'don't': {fixed}");
        assert!(fixed.contains("Priya"), "must not corrupt 'Priya': {fixed}");
        assert!(fixed.contains("discuss options"));
    }

    #[test]
    fn custom_dictionary_suppresses_tier1_fixes_and_protects_terms_in_prompt() {
        use wtw_core::{DictionaryEntry, DictionaryScope};
        let mut dict = Dictionary::new();
        dict.add_entry(DictionaryEntry::new(
            "basically",
            DictionaryEntryType::Jargon,
            DictionaryScope::AllApps,
        ));
        dict.add_entry(DictionaryEntry::new(
            "Apple",
            DictionaryEntryType::Brand,
            DictionaryScope::AllApps,
        ));
        dict.add_entry(DictionaryEntry::new(
            "CLR-0219",
            DictionaryEntryType::IgnoreRule,
            DictionaryScope::AllApps,
        ));

        let (fixed, count, avoided) = apply_deterministic_pass_with_dictionary(
            "We basically need to discuss about options with Apple and we has a plan.",
            &dict,
            None,
        );
        assert!(fixed.contains("basically"), "dictionary word must stay: {fixed}");
        assert!(fixed.contains("discuss about"), "ignored rule CLR-0219 must stay: {fixed}");
        assert!(fixed.contains("we have"), "non-ignored fix must still apply: {fixed}");
        assert!(count >= 1);
        assert!(avoided >= 2, "expected >= 2 false flags avoided, got {avoided}");

        let prompt = build_polish_prompt(
            &fixed,
            "grammar",
            &["basically".into(), "Apple".into()],
        );
        assert!(prompt.contains("Apple"));
        assert!(prompt.contains("basically"));
    }
}

use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::{Duration, Instant};

use serde::Serialize;
use serde_json::{json, Value};

pub const RECOMMENDED_MODELS: &[&str] = &[
    "smollm2:360m",
    "qwen2.5:0.5b",
    "qwen2.5:1.5b",
    "llama3.2:1b",
];

#[derive(Serialize)]
pub struct LocalLlmStatus {
    pub connected: bool,
    pub endpoint: String,
    pub models: Vec<String>,
    pub recommended: Vec<&'static str>,
    pub error: Option<String>,
}

#[derive(Serialize)]
pub struct LocalPolishResult {
    pub rewritten_text: String,
    pub model: String,
    pub mode: String,
    pub elapsed_ms: u64,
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
                    let models = val
                        .get("models")
                        .and_then(Value::as_array)
                        .map(|arr| {
                            arr.iter()
                                .filter_map(|m| m.get("name").and_then(Value::as_str))
                                .map(String::from)
                                .collect::<Vec<_>>()
                        })
                        .unwrap_or_default();
                    return LocalLlmStatus {
                        connected: true,
                        endpoint: base,
                        models,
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
        recommended: RECOMMENDED_MODELS.to_vec(),
        error: last_err,
    }
}

/// Sends a strictly local rewrite prompt to Ollama (`POST /api/generate`).
pub fn polish_text(text: &str, model: &str, mode: &str) -> Result<LocalPolishResult, String> {
    let trimmed = text.trim();
    if trimmed.is_empty() {
        return Err("Text is empty.".to_string());
    }
    let instruction = match mode {
        "grammar" => "Fix all spelling, grammar, punctuation, and wrong-word-in-context errors. Keep the original meaning and tone.",
        "concise" => "Rewrite this text to be concise and direct while fixing all spelling and grammar errors. Keep the key meaning.",
        "professional" => "Rewrite this text in a clear, polite, professional tone while fixing all spelling and grammar errors.",
        "friendly" => "Rewrite this text in a warm, natural, friendly tone while fixing all spelling and grammar errors.",
        "clarity" => "Rewrite this text for maximum clarity using active voice and plain words while fixing all spelling and grammar errors.",
        _ => "Fix all spelling and grammar errors while preserving meaning.",
    };
    let prompt = format!(
        "{instruction}\nReturn ONLY the revised text with no explanations, quotes, or preamble.\n\nText:\n{trimmed}\n\nRevised:"
    );

    let payload = json!({
        "model": model,
        "prompt": prompt,
        "stream": false,
        "options": {
            "temperature": if mode == "grammar" { 0.1 } else { 0.35 }
        }
    });
    let payload_str = serde_json::to_string(&payload).map_err(|e| e.to_string())?;

    let status = probe_status();
    if !status.connected {
        return Err(
            "Local Ollama server not reachable. Start it with: ollama serve && ollama pull qwen2.5:0.5b"
                .to_string(),
        );
    }

    let start = Instant::now();
    let body = http_request(
        &status.endpoint,
        "POST",
        "/api/generate",
        Some(&payload_str),
        Duration::from_secs(60),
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

    let cleaned = raw.trim().trim_matches('"').trim().to_string();
    Ok(LocalPolishResult {
        rewritten_text: cleaned,
        model: model.to_string(),
        mode: mode.to_string(),
        elapsed_ms,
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
}

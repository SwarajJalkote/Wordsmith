//! Opt-in concrete HTTPS transport (`--features system-https`).
//! Uses the host OS `curl` binary with config passed over stdin (`-K -`) so API keys
//! and authorization headers never appear in process `argv` / `ps`.

use crate::provider::{ByokError, ByokHttpRequest};
use crate::router::ByokTransport;
use std::io::Write;
use std::process::{Command, Stdio};

/// Enforces `https://` (or loopback `http://127.0.0.1` / `http://localhost`) before sending.
pub fn validate_transport_url(url: &str) -> Result<(), ByokError> {
    let trimmed = url.trim();
    if trimmed.starts_with("https://")
        || trimmed.starts_with("http://127.0.0.1")
        || trimmed.starts_with("http://localhost")
    {
        Ok(())
    } else {
        Err(ByokError::InvalidEndpoint(format!(
            "refusing non-HTTPS non-loopback endpoint: {trimmed}"
        )))
    }
}

/// Formats a `curl -K -` stdin config snippet so headers (API keys) stay out of `argv`.
pub fn format_curl_config(request: &ByokHttpRequest) -> String {
    let mut cfg = String::new();
    cfg.push_str(&format!("url = \"{}\"\n", escape_curl_val(&request.url)));
    cfg.push_str("request = \"POST\"\n");
    for (k, v) in &request.headers {
        cfg.push_str(&format!("header = \"{}: {}\"\n", escape_curl_val(k), escape_curl_val(v)));
    }
    cfg
}

fn escape_curl_val(s: &str) -> String {
    s.replace('\\', "\\\\").replace('"', "\\\"").replace('\n', " ").replace('\r', " ")
}

/// Concrete HTTPS transport backed by host `curl` with a configurable timeout.
pub struct OsHttpsTransport {
    pub timeout_secs: u64,
}

impl Default for OsHttpsTransport {
    fn default() -> Self {
        Self { timeout_secs: 30 }
    }
}

impl ByokTransport for OsHttpsTransport {
    fn send(&self, request: &ByokHttpRequest) -> Result<String, ByokError> {
        validate_transport_url(&request.url)?;
        let config = format_curl_config(request);

        let mut child = Command::new("curl")
            .args([
                "--silent",
                "--show-error",
                "--fail-with-body",
                "--max-time",
                &self.timeout_secs.to_string(),
                "--config",
                "-",
                "--data-binary",
                &request.body_json,
            ])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()
            .map_err(|e| ByokError::Transport(format!("failed to invoke curl: {e}")))?;

        if let Some(mut stdin) = child.stdin.take() {
            stdin
                .write_all(config.as_bytes())
                .map_err(|e| ByokError::Transport(format!("failed writing curl config: {e}")))?;
        }

        let output = child
            .wait_with_output()
            .map_err(|e| ByokError::Transport(format!("curl failed: {e}")))?;

        if !output.status.success() {
            let err_txt = String::from_utf8_lossy(&output.stderr);
            return Err(ByokError::Transport(format!(
                "curl exited with {}: {}",
                output.status,
                err_txt.trim()
            )));
        }

        String::from_utf8(output.stdout)
            .map_err(|e| ByokError::ParseError(format!("non-UTF8 response: {e}")))
    }
}

use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{self, BufRead, BufReader, Write};
use wtw_core::{Diagnostic, Engine, Severity};

/// Minimal, zero-extra-dependency LSP server state wrapping `wtw-core`.
pub struct LspServer {
    engine: Engine,
    documents: HashMap<String, String>,
    packs: Vec<String>,
    shutdown_requested: bool,
}

impl LspServer {
    pub fn new(packs: Vec<String>) -> wtw_core::Result<Self> {
        Ok(Self {
            engine: Engine::new()?,
            documents: HashMap::new(),
            packs,
            shutdown_requested: false,
        })
    }

    pub fn should_exit(&self) -> bool {
        self.shutdown_requested
    }

    /// Processes a single JSON-RPC 2.0 message and returns zero or more outbound messages.
    pub fn handle_message(&mut self, msg: &Value) -> Vec<Value> {
        let method = msg.get("method").and_then(Value::as_str).unwrap_or("");
        let id = msg.get("id").cloned();
        let params = msg.get("params").unwrap_or(&Value::Null);

        match method {
            "initialize" => {
                vec![json!({
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": {
                        "capabilities": {
                            "textDocumentSync": 1,
                            "codeActionProvider": true
                        },
                        "serverInfo": {
                            "name": "wtw-lsp",
                            "version": env!("CARGO_PKG_VERSION")
                        }
                    }
                })]
            }
            "initialized" => Vec::new(),
            "shutdown" => {
                self.shutdown_requested = true;
                vec![json!({ "jsonrpc": "2.0", "id": id, "result": Value::Null })]
            }
            "exit" => {
                self.shutdown_requested = true;
                Vec::new()
            }
            "textDocument/didOpen" => {
                if let (Some(uri), Some(text)) = (
                    params.pointer("/textDocument/uri").and_then(Value::as_str),
                    params.pointer("/textDocument/text").and_then(Value::as_str),
                ) {
                    self.documents.insert(uri.to_string(), text.to_string());
                    return vec![self.publish_diagnostics(uri, text)];
                }
                Vec::new()
            }
            "textDocument/didChange" => {
                if let (Some(uri), Some(text)) = (
                    params.pointer("/textDocument/uri").and_then(Value::as_str),
                    params
                        .pointer("/contentChanges/0/text")
                        .and_then(Value::as_str),
                ) {
                    self.documents.insert(uri.to_string(), text.to_string());
                    return vec![self.publish_diagnostics(uri, text)];
                }
                Vec::new()
            }
            "textDocument/didClose" => {
                if let Some(uri) = params.pointer("/textDocument/uri").and_then(Value::as_str) {
                    self.documents.remove(uri);
                    return vec![json!({
                        "jsonrpc": "2.0",
                        "method": "textDocument/publishDiagnostics",
                        "params": { "uri": uri, "diagnostics": [] }
                    })];
                }
                Vec::new()
            }
            "textDocument/codeAction" => {
                let uri = params
                    .pointer("/textDocument/uri")
                    .and_then(Value::as_str)
                    .unwrap_or("");
                let actions = self
                    .documents
                    .get(uri)
                    .cloned()
                    .map(|text| self.code_actions(uri, &text))
                    .unwrap_or_default();
                vec![json!({
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": actions
                })]
            }
            _ => {
                if let Some(req_id) = id {
                    vec![json!({
                        "jsonrpc": "2.0",
                        "id": req_id,
                        "result": Value::Null
                    })]
                } else {
                    Vec::new()
                }
            }
        }
    }

    fn publish_diagnostics(&mut self, uri: &str, text: &str) -> Value {
        let pack_refs: Vec<&str> = self.packs.iter().map(String::as_str).collect();
        let result = self.engine.lint(text, &pack_refs);
        let diags: Vec<Value> = result
            .diagnostics
            .iter()
            .map(|d| diagnostic_to_lsp(d, text))
            .collect();
        json!({
            "jsonrpc": "2.0",
            "method": "textDocument/publishDiagnostics",
            "params": {
                "uri": uri,
                "diagnostics": diags
            }
        })
    }

    fn code_actions(&mut self, uri: &str, text: &str) -> Vec<Value> {
        let pack_refs: Vec<&str> = self.packs.iter().map(String::as_str).collect();
        let result = self.engine.lint(text, &pack_refs);
        result
            .diagnostics
            .iter()
            .filter_map(|d| {
                let replacement = d.replacement.as_ref()?;
                let range = span_to_lsp_range(d, text);
                Some(json!({
                    "title": format!("Replace '{}' with '{}'", d.matched_text, replacement),
                    "kind": "quickfix",
                    "edit": {
                        "changes": {
                            uri: [{
                                "range": range,
                                "newText": replacement
                            }]
                        }
                    }
                }))
            })
            .collect()
    }
}

fn diagnostic_to_lsp(d: &Diagnostic, text: &str) -> Value {
    let severity = match d.severity {
        Severity::Error => 1,
        Severity::Warning => 2,
        Severity::Info => 3,
    };
    json!({
        "range": span_to_lsp_range(d, text),
        "severity": severity,
        "code": d.rule_id,
        "source": "wordsmith",
        "message": d.message
    })
}

fn span_to_lsp_range(d: &Diagnostic, text: &str) -> Value {
    let start_line = d.span.line.saturating_sub(1);
    let start_char = d.span.column.saturating_sub(1);
    let matched_slice = text.get(d.span.byte_start..d.span.byte_end).unwrap_or("");
    let newlines = matched_slice.matches('\n').count();
    let end_line = start_line + newlines;
    let end_char = if newlines == 0 {
        start_char + matched_slice.chars().count()
    } else {
        matched_slice
            .rsplit('\n')
            .next()
            .map(|s| s.chars().count())
            .unwrap_or(0)
    };
    json!({
        "start": { "line": start_line, "character": start_char },
        "end": { "line": end_line, "character": end_char }
    })
}

/// Reads a single LSP framed message (`Content-Length: N\r\n\r\n<body>`).
pub fn read_message<R: BufRead>(reader: &mut R) -> io::Result<Option<Value>> {
    let mut content_length: Option<usize> = None;
    loop {
        let mut line = String::new();
        let bytes = reader.read_line(&mut line)?;
        if bytes == 0 {
            return Ok(None);
        }
        let trimmed = line.trim();
        if trimmed.is_empty() {
            break;
        }
        if let Some(val) = trimmed.strip_prefix("Content-Length:") {
            content_length = val.trim().parse::<usize>().ok();
        }
    }
    let Some(len) = content_length else {
        return Ok(None);
    };
    let mut buf = vec![0u8; len];
    reader.read_exact(&mut buf)?;
    let value = serde_json::from_slice(&buf)
        .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
    Ok(Some(value))
}

/// Writes a single LSP framed message.
pub fn write_message<W: Write>(writer: &mut W, msg: &Value) -> io::Result<()> {
    let body = serde_json::to_vec(msg)?;
    write!(writer, "Content-Length: {}\r\n\r\n", body.len())?;
    writer.write_all(&body)?;
    writer.flush()
}

pub fn run_stdio() -> Result<(), Box<dyn std::error::Error>> {
    let stdin = io::stdin();
    let stdout = io::stdout();
    let mut reader = BufReader::new(stdin.lock());
    let mut writer = stdout.lock();
    let mut server = LspServer::new(vec!["general".into(), "tech-docs".into()])?;

    while let Some(msg) = read_message(&mut reader)? {
        let method = msg.get("method").and_then(Value::as_str).unwrap_or("");
        for outbound in server.handle_message(&msg) {
            write_message(&mut writer, &outbound)?;
        }
        if method == "exit" {
            break;
        }
    }
    Ok(())
}

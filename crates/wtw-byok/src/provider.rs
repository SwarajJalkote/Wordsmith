use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use thiserror::Error;

#[derive(Debug, Error, PartialEq)]
pub enum ByokError {
    #[error("BYOK cloud suggestions are disabled (opt-in required).")]
    Disabled,
    #[error("App '{0}' is blocked by privacy policy (HardBlocked, Shielded, or password field).")]
    PrivacyBlocked(String),
    #[error("App '{0}' is not in the explicit BYOK allowlist.")]
    AppNotAllowlisted(String),
    #[error("Missing API key for provider '{0}' in OS credential store.")]
    MissingApiKey(String),
    #[error("Request cancelled before completion.")]
    Cancelled,
    #[error("Input exceeds token/character budget ({actual} > {limit}).")]
    BudgetExceeded { actual: usize, limit: usize },
    #[error("Daily BYOK spend cap reached (${spent:.4} / ${cap:.4}).")]
    SpendCapExceeded { spent: f64, cap: f64 },
    #[error("Invalid custom endpoint URL: {0}")]
    InvalidEndpoint(String),
    #[error("Transport error: {0}")]
    Transport(String),
    #[error("Failed to parse provider response: {0}")]
    ParseError(String),
}

/// Fast, low-cost BYOK cloud AI providers supported by Wordsmith.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ByokProvider {
    GeminiFlashLite,
    OpenAiMini,
    ClaudeHaiku,
    Groq,
    OpenAiCompatible,
}

impl ByokProvider {
    pub fn as_str(self) -> &'static str {
        match self {
            ByokProvider::GeminiFlashLite => "gemini_flash_lite",
            ByokProvider::OpenAiMini => "openai_mini",
            ByokProvider::ClaudeHaiku => "claude_haiku",
            ByokProvider::Groq => "groq",
            ByokProvider::OpenAiCompatible => "openai_compatible",
        }
    }

    pub fn default_model(self) -> &'static str {
        match self {
            ByokProvider::GeminiFlashLite => "gemini-2.5-flash-lite",
            ByokProvider::OpenAiMini => "gpt-4.1-nano",
            ByokProvider::ClaudeHaiku => "claude-3-5-haiku-latest",
            ByokProvider::Groq => "llama-3.1-8b-instant",
            ByokProvider::OpenAiCompatible => "default",
        }
    }

    /// Reference low-cost pricing estimates (USD per 1M tokens) used for spend-cap tracking.
    pub fn default_pricing_per_1m(self) -> (f64, f64) {
        match self {
            ByokProvider::GeminiFlashLite => (0.10, 0.40),
            ByokProvider::OpenAiMini => (0.10, 0.40),
            ByokProvider::ClaudeHaiku => (0.80, 4.00),
            ByokProvider::Groq => (0.05, 0.08),
            ByokProvider::OpenAiCompatible => (0.10, 0.40),
        }
    }
}

/// Concrete HTTP request payload built locally and handed to a host `ByokTransport`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ByokHttpRequest {
    pub url: String,
    pub headers: Vec<(String, String)>,
    pub body_json: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ByokParsedResponse {
    pub text: String,
    pub input_tokens: u64,
    pub output_tokens: u64,
}

/// Builds a provider-specific HTTP request for fast, concise writing suggestions.
pub fn build_request(
    provider: ByokProvider,
    model: Option<&str>,
    custom_base_url: Option<&str>,
    api_key: &str,
    prompt: &str,
    max_output_tokens: u32,
) -> Result<ByokHttpRequest, ByokError> {
    let model = model
        .filter(|m| !m.trim().is_empty())
        .unwrap_or_else(|| provider.default_model());

    match provider {
        ByokProvider::GeminiFlashLite => {
            let url = format!(
                "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
            );
            let body = json!({
                "contents": [{ "parts": [{ "text": prompt }] }],
                "generationConfig": {
                    "temperature": 0.0,
                    "maxOutputTokens": max_output_tokens
                }
            });
            Ok(ByokHttpRequest {
                url,
                headers: vec![
                    ("Content-Type".into(), "application/json".into()),
                    ("x-goog-api-key".into(), api_key.into()),
                ],
                body_json: body.to_string(),
            })
        }
        ByokProvider::OpenAiMini | ByokProvider::Groq | ByokProvider::OpenAiCompatible => {
            let base = match provider {
                ByokProvider::OpenAiMini => "https://api.openai.com/v1",
                ByokProvider::Groq => "https://api.groq.com/openai/v1",
                ByokProvider::OpenAiCompatible => {
                    let b = custom_base_url
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                        .ok_or_else(|| {
                            ByokError::InvalidEndpoint("custom_base_url is required".into())
                        })?;
                    if !b.starts_with("https://") && !b.starts_with("http://127.0.0.1") && !b.starts_with("http://localhost") {
                        return Err(ByokError::InvalidEndpoint(
                            "endpoint must use https:// (or loopback http://)".into(),
                        ));
                    }
                    b.trim_end_matches('/')
                }
                _ => unreachable!(),
            };
            let url = format!("{base}/chat/completions");
            let body = json!({
                "model": model,
                "messages": [{ "role": "user", "content": prompt }],
                "temperature": 0.0,
                "max_tokens": max_output_tokens
            });
            Ok(ByokHttpRequest {
                url,
                headers: vec![
                    ("Content-Type".into(), "application/json".into()),
                    ("Authorization".into(), format!("Bearer {api_key}")),
                ],
                body_json: body.to_string(),
            })
        }
        ByokProvider::ClaudeHaiku => {
            let body = json!({
                "model": model,
                "max_tokens": max_output_tokens,
                "temperature": 0.0,
                "messages": [{ "role": "user", "content": prompt }]
            });
            Ok(ByokHttpRequest {
                url: "https://api.anthropic.com/v1/messages".into(),
                headers: vec![
                    ("Content-Type".into(), "application/json".into()),
                    ("x-api-key".into(), api_key.into()),
                    ("anthropic-version".into(), "2023-06-01".into()),
                ],
                body_json: body.to_string(),
            })
        }
    }
}

/// Extracts suggestion text and token usage from provider JSON responses.
pub fn parse_response(provider: ByokProvider, raw_json: &str) -> Result<ByokParsedResponse, ByokError> {
    let val: Value =
        serde_json::from_str(raw_json).map_err(|e| ByokError::ParseError(e.to_string()))?;

    match provider {
        ByokProvider::GeminiFlashLite => {
            let text = val
                .pointer("/candidates/0/content/parts/0/text")
                .and_then(Value::as_str)
                .ok_or_else(|| ByokError::ParseError("missing Gemini candidate text".into()))?;
            let input_tokens = val
                .pointer("/usageMetadata/promptTokenCount")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            let output_tokens = val
                .pointer("/usageMetadata/candidatesTokenCount")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            Ok(ByokParsedResponse {
                text: text.trim().to_string(),
                input_tokens,
                output_tokens,
            })
        }
        ByokProvider::OpenAiMini | ByokProvider::Groq | ByokProvider::OpenAiCompatible => {
            let text = val
                .pointer("/choices/0/message/content")
                .and_then(Value::as_str)
                .ok_or_else(|| ByokError::ParseError("missing OpenAI choice content".into()))?;
            let input_tokens = val
                .pointer("/usage/prompt_tokens")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            let output_tokens = val
                .pointer("/usage/completion_tokens")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            Ok(ByokParsedResponse {
                text: text.trim().to_string(),
                input_tokens,
                output_tokens,
            })
        }
        ByokProvider::ClaudeHaiku => {
            let text = val
                .pointer("/content/0/text")
                .and_then(Value::as_str)
                .ok_or_else(|| ByokError::ParseError("missing Anthropic content text".into()))?;
            let input_tokens = val
                .pointer("/usage/input_tokens")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            let output_tokens = val
                .pointer("/usage/output_tokens")
                .and_then(Value::as_u64)
                .unwrap_or(0);
            Ok(ByokParsedResponse {
                text: text.trim().to_string(),
                input_tokens,
                output_tokens,
            })
        }
    }
}

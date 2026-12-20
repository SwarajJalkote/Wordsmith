use thiserror::Error;

/// Errors produced by the `wtw-core` engine, pack loader, and config store.
#[derive(Debug, Error)]
pub enum CoreError {
    #[error("failed to parse TOML: {0}")]
    TomlParse(#[from] toml::de::Error),

    #[error("failed to serialize TOML: {0}")]
    TomlSerialize(#[from] toml::ser::Error),

    #[error("failed to serialize/parse JSON: {0}")]
    Json(#[from] serde_json::Error),

    #[error("invalid regex in rule '{rule_id}': {source}")]
    RegexCompile {
        rule_id: String,
        #[source]
        source: regex::Error,
    },

    #[error("invalid rule pack: {0}")]
    InvalidPack(String),

    #[error("pack not found: {0}")]
    PackNotFound(String),

    #[error("I/O error: {0}")]
    Io(#[from] std::io::Error),
}

pub type Result<T> = std::result::Result<T, CoreError>;

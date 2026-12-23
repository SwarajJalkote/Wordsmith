pub mod builtin;
pub mod config;
pub mod dictionary;
pub mod engine;
pub mod error;
pub mod lang;
pub mod mask;
pub mod pack;
pub mod spellcheck;
pub mod telemetry;
pub mod types;

pub use config::{
    AppPrivacyMode, AppRoutingDecision, EngineMode, MacosConfig, OverlayConfig, PrivacyConfig,
    RoutingConfig, SlmConfig,
};
pub use dictionary::{
    Dictionary, DictionaryDocument, DictionaryEntry, DictionaryEntryType, DictionaryScope,
};
pub use engine::Engine;
pub use error::{CoreError, Result};
pub use lang::{count_words_multilingual, detect_language, Language};
pub use pack::{embedded_packs, CompiledPack, CompiledRule, PackFile, PackMeta, RuleDef};
pub use spellcheck::SpellChecker;
pub use telemetry::{
    current_day_epoch, DailyCategoryBucket, TelemetrySnapshot, TelemetryStore, MAX_LATENCY_SAMPLES,
    WEEKLY_BUCKET_DAYS,
};
pub use types::{Category, Diagnostic, LintResult, PackSummary, RuleSummary, Severity, Span, TextIndex};

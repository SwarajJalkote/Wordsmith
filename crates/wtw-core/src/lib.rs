pub mod builtin;
pub mod config;
pub mod dictionary;
pub mod engine;
pub mod error;
pub mod mask;
pub mod pack;
pub mod telemetry;
pub mod types;

pub use config::{
    AppPrivacyMode, AppRoutingDecision, EngineMode, MacosConfig, OverlayConfig, PrivacyConfig,
    RoutingConfig, SlmConfig,
};
pub use dictionary::Dictionary;
pub use engine::Engine;
pub use error::{CoreError, Result};
pub use pack::{embedded_packs, CompiledPack, CompiledRule, PackFile, PackMeta, RuleDef};
pub use telemetry::TelemetryStore;
pub use types::{Category, Diagnostic, LintResult, PackSummary, RuleSummary, Severity, Span, TextIndex};

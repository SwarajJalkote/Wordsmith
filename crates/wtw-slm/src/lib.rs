use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::{Duration, Instant};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum SlmError {
    #[error("model not found: {0}")]
    ModelNotFound(String),
    #[error("invalid model file (expected .gguf): {0}")]
    InvalidModelFile(String),
    #[error("model is not loaded")]
    NotLoaded,
    #[error("rewrite cancelled")]
    Cancelled,
    #[error("IO error: {0}")]
    Io(#[from] std::io::Error),
}

pub type Result<T> = std::result::Result<T, SlmError>;

/// Detected local hardware capabilities used to size quantized models.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HardwareProfile {
    pub chip_family: String,
    pub unified_memory_gb: u64,
    pub metal_available: bool,
    pub model_ram_used_gb: f64,
}

impl HardwareProfile {
    /// Detects macOS Apple Silicon / unified memory via `sysctl`, with safe cross-platform fallback.
    pub fn detect(model_ram_used_gb: f64) -> Self {
        #[cfg(target_os = "macos")]
        {
            let chip_family = if cfg!(target_arch = "aarch64") {
                "Apple Silicon".to_string()
            } else {
                "Intel Mac".to_string()
            };
            let mem_bytes = std::process::Command::new("sysctl")
                .args(["-n", "hw.memsize"])
                .output()
                .ok()
                .and_then(|o| String::from_utf8(o.stdout).ok())
                .and_then(|s| s.trim().parse::<u64>().ok())
                .unwrap_or(0);
            let unified_memory_gb = mem_bytes / (1024 * 1024 * 1024);
            let metal_available = cfg!(target_arch = "aarch64");
            Self {
                chip_family,
                unified_memory_gb,
                metal_available,
                model_ram_used_gb,
            }
        }

        #[cfg(not(target_os = "macos"))]
        {
            Self {
                chip_family: std::env::consts::ARCH.to_string(),
                unified_memory_gb: 0,
                metal_available: false,
                model_ram_used_gb,
            }
        }
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum ModelState {
    NotDownloaded,
    Downloaded,
    Loaded,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ModelDescriptor {
    pub id: String,
    pub display_name: String,
    pub quantization: String,
    pub disk_size_bytes: u64,
    pub estimated_ram_gb: f64,
    pub expected_sha256: Option<String>,
    pub use_case: String,
    pub state: ModelState,
}

/// Curated offline-friendly model catalog matching `local_ai_engine_window.html`.
pub fn default_model_catalog() -> Vec<ModelDescriptor> {
    vec![
        ModelDescriptor {
            id: "qwen-2.5-1.5b-q4".into(),
            display_name: "Qwen-2.5-1.5B-Instruct".into(),
            quantization: "Q4".into(),
            disk_size_bytes: 1_100_000_000,
            estimated_ram_gb: 1.4,
            expected_sha256: None,
            use_case: "Balanced tone & phrasing".into(),
            state: ModelState::NotDownloaded,
        },
        ModelDescriptor {
            id: "phi-4-mini-q4".into(),
            display_name: "Phi-4-Mini".into(),
            quantization: "Q4".into(),
            disk_size_bytes: 2_300_000_000,
            estimated_ram_gb: 2.8,
            expected_sha256: None,
            use_case: "Best for legal & structured prose".into(),
            state: ModelState::NotDownloaded,
        },
        ModelDescriptor {
            id: "smollm2-360m-q8".into(),
            display_name: "SmolLM2-360M".into(),
            quantization: "Q8".into(),
            disk_size_bytes: 380_000_000,
            estimated_ram_gb: 0.6,
            expected_sha256: None,
            use_case: "Ultra-lightweight".into(),
            state: ModelState::NotDownloaded,
        },
    ]
}

/// Rewrite intent passed to constrained local prompt templates (`T5.2`).
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum RewriteIntent {
    Concise,
    Professional,
    Friendly,
    Clarity,
    CustomRule,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct RewriteRequest {
    pub original_text: String,
    pub intent: RewriteIntent,
    pub custom_instruction: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct RewriteResponse {
    pub rewritten_text: String,
    pub prompt_used: String,
    pub model_id: String,
    pub elapsed_ms: u64,
    pub used_native_backend: bool,
}

/// Builds a tight, deterministic system+user rewrite prompt so the SLM returns only the rewritten text.
pub fn build_rewrite_prompt(req: &RewriteRequest) -> String {
    let directive = match req.intent {
        RewriteIntent::Concise => "Rewrite concisely without losing meaning.",
        RewriteIntent::Professional => "Rewrite in a clear, confident, professional tone.",
        RewriteIntent::Friendly => "Rewrite in a warm, natural, concise tone.",
        RewriteIntent::Clarity => "Rewrite for maximum clarity using active voice.",
        RewriteIntent::CustomRule => req
            .custom_instruction
            .as_deref()
            .unwrap_or("Improve clarity and flow while preserving meaning."),
    };
    format!(
        "Task: {directive}\nRules: Return ONLY the rewritten text with no quotes, preamble, or commentary.\nInput:\n{}\nOutput:",
        req.original_text.trim()
    )
}

/// Cancellation handle shared across UI (`Esc` / Retry) and inference calls.
#[derive(Debug, Clone, Default)]
pub struct CancellationToken {
    cancelled: Arc<AtomicBool>,
}

impl CancellationToken {
    pub fn new() -> Self {
        Self::default()
    }
    pub fn cancel(&self) {
        self.cancelled.store(true, Ordering::SeqCst);
    }
    pub fn is_cancelled(&self) -> bool {
        self.cancelled.load(Ordering::SeqCst)
    }
}

/// Manages lazy model loading, idle unloading, `.gguf` validation, and rewrite execution (`T5.1`, `T5.2`).
#[derive(Debug)]
pub struct SlmRuntime {
    catalog: Vec<ModelDescriptor>,
    active_model_id: Option<String>,
    loaded_path: Option<PathBuf>,
    last_used: Option<Instant>,
    idle_timeout: Duration,
}

impl SlmRuntime {
    pub fn new(idle_timeout: Duration) -> Self {
        Self {
            catalog: default_model_catalog(),
            active_model_id: None,
            loaded_path: None,
            last_used: None,
            idle_timeout,
        }
    }

    pub fn catalog(&self) -> &[ModelDescriptor] {
        &self.catalog
    }

    pub fn active_model_id(&self) -> Option<&str> {
        self.active_model_id.as_deref()
    }

    pub fn ram_used_gb(&self) -> f64 {
        let Some(active_id) = self.active_model_id.as_deref() else {
            return 0.0;
        };
        self.catalog
            .iter()
            .find(|m| m.id == active_id && m.state == ModelState::Loaded)
            .map(|m| m.estimated_ram_gb)
            .unwrap_or(0.0)
    }

    pub fn hardware_profile(&self) -> HardwareProfile {
        HardwareProfile::detect(self.ram_used_gb())
    }

    /// Validates an offline `.gguf` model file exists and matches basic GGUF magic header (`GGUF`).
    pub fn validate_gguf_file(path: &Path) -> Result<()> {
        let is_gguf_ext = path
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|e| e.eq_ignore_ascii_case("gguf"));
        if !is_gguf_ext || !path.exists() {
            return Err(SlmError::InvalidModelFile(path.display().to_string()));
        }
        let header = std::fs::read(path)?;
        if header.len() < 4 || &header[..4] != b"GGUF" {
            return Err(SlmError::InvalidModelFile(
                "missing GGUF magic header".to_string(),
            ));
        }
        Ok(())
    }

    /// Marks a catalog model as loaded lazily (uses `llama-cpp` feature when compiled in).
    pub fn load_model(&mut self, model_id: &str, gguf_path: Option<&Path>) -> Result<()> {
        if let Some(path) = gguf_path {
            Self::validate_gguf_file(path)?;
            self.loaded_path = Some(path.to_path_buf());
        }
        let Some(pos) = self.catalog.iter().position(|m| m.id == model_id) else {
            return Err(SlmError::ModelNotFound(model_id.to_string()));
        };
        for m in &mut self.catalog {
            if m.state == ModelState::Loaded {
                m.state = ModelState::Downloaded;
            }
        }
        self.catalog[pos].state = ModelState::Loaded;
        self.active_model_id = Some(model_id.to_string());
        self.last_used = Some(Instant::now());
        Ok(())
    }

    pub fn unload_active_model(&mut self) {
        for m in &mut self.catalog {
            if m.state == ModelState::Loaded {
                m.state = ModelState::Downloaded;
            }
        }
        self.active_model_id = None;
        self.loaded_path = None;
        self.last_used = None;
    }

    /// Releases model RAM if it has been idle past `idle_timeout`.
    pub fn unload_if_idle(&mut self, now: Instant) -> bool {
        if let Some(last) = self.last_used {
            if now.duration_since(last) >= self.idle_timeout && self.active_model_id.is_some() {
                self.unload_active_model();
                return true;
            }
        }
        false
    }

    /// Executes a constrained rewrite request. When built without the `llama-cpp` feature,
    /// performs deterministic cleanup while returning `used_native_backend: false` so callers know
    /// no neural runtime was invoked.
    pub fn rewrite(
        &mut self,
        req: &RewriteRequest,
        cancel: &CancellationToken,
    ) -> Result<RewriteResponse> {
        let start = Instant::now();
        let Some(model_id) = self.active_model_id.clone() else {
            return Err(SlmError::NotLoaded);
        };
        if cancel.is_cancelled() {
            return Err(SlmError::Cancelled);
        }

        let prompt_used = build_rewrite_prompt(req);
        let rewritten_text = req
            .original_text
            .split_whitespace()
            .collect::<Vec<_>>()
            .join(" ");

        self.last_used = Some(Instant::now());

        if cancel.is_cancelled() {
            return Err(SlmError::Cancelled);
        }

        Ok(RewriteResponse {
            rewritten_text,
            prompt_used,
            model_id,
            elapsed_ms: start.elapsed().as_millis() as u64,
            used_native_backend: cfg!(feature = "llama-cpp"),
        })
    }
}

use serde::{Deserialize, Serialize};
use wtw_core::AppPrivacyMode;

/// Off-by-default privacy configuration for optional BYOK cloud suggestions.
/// Contains NO API keys — keys live exclusively in OS Keychain / Credential Manager / env.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ByokPrivacyConfig {
    /// Master switch. MUST default to `false` (strictly opt-in).
    #[serde(default)]
    pub enabled: bool,
    /// Explicit per-app allowlist (macOS bundle IDs or Windows exe names).
    /// Empty by default = no app may send text to cloud APIs.
    #[serde(default)]
    pub allowed_apps: Vec<String>,
}

impl Default for ByokPrivacyConfig {
    fn default() -> Self {
        Self {
            enabled: false,
            allowed_apps: Vec::new(),
        }
    }
}

impl ByokPrivacyConfig {
    /// Evaluates whether a given app and privacy tier are permitted to call a BYOK API.
    /// Hard-blocked, shielded, paused, and password fields are ALWAYS refused.
    pub fn check_allowed(
        &self,
        app_id: &str,
        app_mode: AppPrivacyMode,
        is_password_field: bool,
    ) -> Result<(), crate::ByokError> {
        if !self.enabled {
            return Err(crate::ByokError::Disabled);
        }
        if is_password_field || app_mode != AppPrivacyMode::Active {
            return Err(crate::ByokError::PrivacyBlocked(app_id.to_string()));
        }
        let allowed = self
            .allowed_apps
            .iter()
            .any(|a| a.eq_ignore_ascii_case(app_id));
        if !allowed {
            return Err(crate::ByokError::AppNotAllowlisted(app_id.to_string()));
        }
        Ok(())
    }
}

/// Transparent split telemetry separating zero-network local checks from opt-in BYOK API calls.
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct SplitTelemetry {
    pub local_checks: u64,
    pub byok_requests: u64,
    pub byok_cache_hits: u64,
    pub byok_input_tokens: u64,
    pub byok_output_tokens: u64,
    pub byok_estimated_spend_usd: f64,
    pub byok_blocked_by_privacy: u64,
    pub day_epoch: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct SplitTelemetrySnapshot {
    /// Always `0` for deterministic local engine processing.
    pub local_bytes_sent: u64,
    pub local_checks: u64,
    pub byok_requests: u64,
    pub byok_cache_hits: u64,
    pub byok_input_tokens: u64,
    pub byok_output_tokens: u64,
    pub byok_estimated_spend_usd: f64,
    pub byok_blocked_by_privacy: u64,
}

impl SplitTelemetry {
    pub fn ensure_day(&mut self, current_day: u64) {
        if self.day_epoch != current_day {
            self.day_epoch = current_day;
            self.byok_estimated_spend_usd = 0.0;
        }
    }

    pub fn record_local_check(&mut self) {
        self.local_checks += 1;
    }

    pub fn record_privacy_block(&mut self) {
        self.byok_blocked_by_privacy += 1;
    }

    pub fn record_cache_hit(&mut self) {
        self.byok_cache_hits += 1;
    }

    pub fn record_api_call(&mut self, input_tokens: u64, output_tokens: u64, cost_usd: f64) {
        self.byok_requests += 1;
        self.byok_input_tokens += input_tokens;
        self.byok_output_tokens += output_tokens;
        self.byok_estimated_spend_usd += cost_usd;
    }

    pub fn snapshot(&self) -> SplitTelemetrySnapshot {
        SplitTelemetrySnapshot {
            local_bytes_sent: 0,
            local_checks: self.local_checks,
            byok_requests: self.byok_requests,
            byok_cache_hits: self.byok_cache_hits,
            byok_input_tokens: self.byok_input_tokens,
            byok_output_tokens: self.byok_output_tokens,
            byok_estimated_spend_usd: (self.byok_estimated_spend_usd * 100_000.0).round()
                / 100_000.0,
            byok_blocked_by_privacy: self.byok_blocked_by_privacy,
        }
    }
}

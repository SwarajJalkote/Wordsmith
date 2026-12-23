use crate::privacy::{ByokPrivacyConfig, SplitTelemetry};
use crate::provider::{
    build_request, parse_response, ByokError, ByokHttpRequest, ByokProvider,
};
use crate::secrets::SecretStore;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use wtw_core::{current_day_epoch, AppPrivacyMode};

/// Injectable HTTP transport so `wtw-byok` keeps zero network dependencies by default.
pub trait ByokTransport: Send + Sync {
    fn send(&self, request: &ByokHttpRequest) -> Result<String, ByokError>;
}

/// Cooperative cancellation handle shared with UI/background callers.
#[derive(Clone, Default)]
pub struct CancelFlag(Arc<AtomicBool>);

impl CancelFlag {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn cancel(&self) {
        self.0.store(true, Ordering::SeqCst);
    }

    pub fn is_cancelled(&self) -> bool {
        self.0.load(Ordering::SeqCst)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ByokBudgetConfig {
    pub max_input_chars: usize,
    pub max_output_tokens: u32,
    pub daily_spend_cap_usd: f64,
    pub max_cache_entries: usize,
}

impl Default for ByokBudgetConfig {
    fn default() -> Self {
        Self {
            max_input_chars: 2_000,
            max_output_tokens: 256,
            daily_spend_cap_usd: 0.25,
            max_cache_entries: 128,
        }
    }
}

#[derive(Debug, Clone)]
pub struct ByokSuggestionRequest {
    pub provider: ByokProvider,
    pub model: Option<String>,
    pub custom_base_url: Option<String>,
    pub mode: String,
    pub text: String,
    pub app_id: String,
    pub app_mode: AppPrivacyMode,
    pub is_password_field: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct ByokSuggestionResult {
    pub suggestion: String,
    pub provider: ByokProvider,
    pub model: String,
    pub cache_hit: bool,
    pub input_tokens: u64,
    pub output_tokens: u64,
    pub estimated_cost_usd: f64,
}

/// Bounded in-memory FIFO cache keyed by `(provider, model, mode, text)`.
#[derive(Default)]
struct ResponseCache {
    map: HashMap<String, ByokSuggestionResult>,
    order: VecDeque<String>,
}

impl ResponseCache {
    fn get(&self, key: &str) -> Option<ByokSuggestionResult> {
        self.map.get(key).cloned()
    }

    fn insert(&mut self, key: String, value: ByokSuggestionResult, max_entries: usize) {
        if max_entries == 0 {
            return;
        }
        if !self.map.contains_key(&key) {
            if self.order.len() >= max_entries {
                if let Some(evicted) = self.order.pop_front() {
                    self.map.remove(&evicted);
                }
            }
            self.order.push_back(key.clone());
        }
        self.map.insert(key, value);
    }
}

/// Cost-efficient hybrid router enforcing privacy allowlists, cancellation,
/// response caching, token/character budgets, and daily spend caps.
pub struct ByokRouter {
    pub privacy: ByokPrivacyConfig,
    pub budget: ByokBudgetConfig,
    pub telemetry: SplitTelemetry,
    cache: ResponseCache,
}

impl ByokRouter {
    pub fn new(privacy: ByokPrivacyConfig, budget: ByokBudgetConfig) -> Self {
        Self {
            privacy,
            budget,
            telemetry: SplitTelemetry::default(),
            cache: ResponseCache::default(),
        }
    }

    pub fn execute(
        &mut self,
        req: &ByokSuggestionRequest,
        secrets: &dyn SecretStore,
        transport: &dyn ByokTransport,
        cancel: &CancelFlag,
    ) -> Result<ByokSuggestionResult, ByokError> {
        self.telemetry.ensure_day(current_day_epoch());

        if let Err(err) =
            self.privacy
                .check_allowed(&req.app_id, req.app_mode, req.is_password_field)
        {
            if matches!(
                err,
                ByokError::PrivacyBlocked(_) | ByokError::AppNotAllowlisted(_)
            ) {
                self.telemetry.record_privacy_block();
            }
            return Err(err);
        }

        if cancel.is_cancelled() {
            return Err(ByokError::Cancelled);
        }

        let input_chars = req.text.chars().count();
        if input_chars > self.budget.max_input_chars {
            return Err(ByokError::BudgetExceeded {
                actual: input_chars,
                limit: self.budget.max_input_chars,
            });
        }

        let model = req
            .model
            .as_deref()
            .filter(|m| !m.trim().is_empty())
            .unwrap_or_else(|| req.provider.default_model())
            .to_string();

        let cache_key = format!("{}|{}|{}|{}", req.provider.as_str(), model, req.mode, req.text);
        if let Some(mut cached) = self.cache.get(&cache_key) {
            cached.cache_hit = true;
            cached.estimated_cost_usd = 0.0;
            self.telemetry.record_cache_hit();
            return Ok(cached);
        }

        if self.telemetry.byok_estimated_spend_usd >= self.budget.daily_spend_cap_usd {
            return Err(ByokError::SpendCapExceeded {
                spent: self.telemetry.byok_estimated_spend_usd,
                cap: self.budget.daily_spend_cap_usd,
            });
        }

        let api_key = secrets
            .get_key(req.provider)
            .ok_or_else(|| ByokError::MissingApiKey(req.provider.as_str().to_string()))?;

        let prompt = format!(
            "Improve this text (mode: {}). Return only the revised text.\n\n{}",
            req.mode, req.text
        );
        let http_req = build_request(
            req.provider,
            Some(&model),
            req.custom_base_url.as_deref(),
            &api_key,
            &prompt,
            self.budget.max_output_tokens,
        )?;

        if cancel.is_cancelled() {
            return Err(ByokError::Cancelled);
        }

        let raw_body = transport.send(&http_req)?;
        if cancel.is_cancelled() {
            return Err(ByokError::Cancelled);
        }

        let parsed = parse_response(req.provider, &raw_body)?;
        let (in_rate, out_rate) = req.provider.default_pricing_per_1m();
        let cost_usd = (parsed.input_tokens as f64 / 1_000_000.0) * in_rate
            + (parsed.output_tokens as f64 / 1_000_000.0) * out_rate;

        self.telemetry
            .record_api_call(parsed.input_tokens, parsed.output_tokens, cost_usd);

        let result = ByokSuggestionResult {
            suggestion: parsed.text,
            provider: req.provider,
            model,
            cache_hit: false,
            input_tokens: parsed.input_tokens,
            output_tokens: parsed.output_tokens,
            estimated_cost_usd: cost_usd,
        };
        self.cache
            .insert(cache_key, result.clone(), self.budget.max_cache_entries);
        Ok(result)
    }
}

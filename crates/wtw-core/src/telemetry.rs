use crate::error::Result;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
use std::path::Path;

/// Local-only statistics stored on-device with zero network transmission.
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TelemetryStore {
    pub day_epoch: u64,
    pub words_checked_today: u64,
    pub total_lint_us: u64,
    pub lint_runs_today: u64,
    #[serde(default)]
    pub rule_hits: BTreeMap<String, u64>,
}

impl TelemetryStore {
    pub fn new() -> Self {
        Self {
            day_epoch: current_day_epoch(),
            ..Self::default()
        }
    }

    pub fn load_or_new(path: &Path) -> Result<Self> {
        if !path.exists() {
            return Ok(Self::new());
        }
        let raw = std::fs::read_to_string(path)?;
        let mut store: Self = serde_json::from_str(&raw)?;
        store.roll_day_if_needed();
        Ok(store)
    }

    pub fn save(&self, path: &Path) -> Result<()> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let json = serde_json::to_string_pretty(self)?;
        std::fs::write(path, json)?;
        Ok(())
    }

    /// Records a single lint pass locally.
    pub fn record_lint<'a, I>(&mut self, word_count: usize, latency_us: u64, rule_ids: I)
    where
        I: IntoIterator<Item = &'a str>,
    {
        self.roll_day_if_needed();
        self.words_checked_today += word_count as u64;
        self.total_lint_us += latency_us;
        self.lint_runs_today += 1;
        for rule_id in rule_ids {
            *self.rule_hits.entry(rule_id.to_string()).or_insert(0) += 1;
        }
    }

    /// Average latency in milliseconds (rounded to nearest ms, minimum 1ms if runs > 0).
    pub fn avg_latency_ms(&self) -> u64 {
        if self.lint_runs_today == 0 {
            return 0;
        }
        let avg_us = self.total_lint_us / self.lint_runs_today;
        (avg_us / 1000).max(1)
    }

    pub fn hit_count(&self, rule_id: &str) -> u64 {
        self.rule_hits.get(rule_id).copied().unwrap_or(0)
    }

    fn roll_day_if_needed(&mut self) {
        let today = current_day_epoch();
        if self.day_epoch != today {
            self.day_epoch = today;
            self.words_checked_today = 0;
            self.total_lint_us = 0;
            self.lint_runs_today = 0;
        }
    }
}

fn current_day_epoch() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs() / 86_400)
        .unwrap_or(0)
}

use crate::error::Result;
use crate::types::Category;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, VecDeque};
use std::path::Path;

pub const MAX_LATENCY_SAMPLES: usize = 256;
pub const WEEKLY_BUCKET_DAYS: usize = 7;

/// Per-day issue counts broken down by category for the Overview stacked bar chart.
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct DailyCategoryBucket {
    pub day_epoch: u64,
    #[serde(default)]
    pub grammar: u64,
    #[serde(default)]
    pub clarity: u64,
    #[serde(default)]
    pub style: u64,
}

impl DailyCategoryBucket {
    pub fn record(&mut self, category: Category) {
        match category {
            Category::Grammar => self.grammar = self.grammar.saturating_add(1),
            Category::Clarity => self.clarity = self.clarity.saturating_add(1),
            Category::Style => self.style = self.style.saturating_add(1),
        }
    }
}

/// Overview dashboard snapshot derived strictly from local on-device telemetry.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct TelemetrySnapshot {
    pub words_checked_today: u64,
    pub words_checked_yesterday: u64,
    pub suggestions_shown: u64,
    pub suggestions_accepted: u64,
    pub avg_latency_ms: u64,
    pub p99_latency_ms: u64,
    pub bytes_sent: u64,
    pub weekly_issues: Vec<DailyCategoryBucket>,
    pub top_rules: Vec<(String, u64)>,
    pub suggested_dictionary_words: Vec<String>,
}

/// Local-only statistics stored on-device with zero network transmission.
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct TelemetryStore {
    pub day_epoch: u64,
    pub words_checked_today: u64,
    #[serde(default)]
    pub words_checked_yesterday: u64,
    pub total_lint_us: u64,
    pub lint_runs_today: u64,
    #[serde(default)]
    pub suggestions_shown: u64,
    #[serde(default)]
    pub suggestions_accepted: u64,
    #[serde(default)]
    pub latency_samples_us: VecDeque<u64>,
    #[serde(default)]
    pub daily_buckets: Vec<DailyCategoryBucket>,
    #[serde(default)]
    pub rule_hits: BTreeMap<String, u64>,
    #[serde(default)]
    pub dismissed_terms: BTreeMap<String, u64>,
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

    /// Records a single lint pass locally (backward-compatible helper).
    pub fn record_lint<'a, I>(&mut self, word_count: usize, latency_us: u64, rule_ids: I)
    where
        I: IntoIterator<Item = &'a str>,
    {
        self.roll_day_if_needed();
        self.words_checked_today = self.words_checked_today.saturating_add(word_count as u64);
        self.total_lint_us = self.total_lint_us.saturating_add(latency_us);
        self.lint_runs_today = self.lint_runs_today.saturating_add(1);
        self.push_latency_sample(latency_us);
        for rule_id in rule_ids {
            *self.rule_hits.entry(rule_id.to_string()).or_insert(0) += 1;
        }
    }

    /// Records a lint pass along with category counts for the 7-day Overview chart.
    pub fn record_lint_with_categories<'a, I>(
        &mut self,
        word_count: usize,
        latency_us: u64,
        items: I,
    ) where
        I: IntoIterator<Item = (&'a str, Category)>,
    {
        self.roll_day_if_needed();
        self.words_checked_today = self.words_checked_today.saturating_add(word_count as u64);
        self.total_lint_us = self.total_lint_us.saturating_add(latency_us);
        self.lint_runs_today = self.lint_runs_today.saturating_add(1);
        self.push_latency_sample(latency_us);

        let today = self.day_epoch;
        let mut grammar_delta = 0u64;
        let mut clarity_delta = 0u64;
        let mut style_delta = 0u64;
        for (rule_id, category) in items {
            *self.rule_hits.entry(rule_id.to_string()).or_insert(0) += 1;
            match category {
                Category::Grammar => grammar_delta += 1,
                Category::Clarity => clarity_delta += 1,
                Category::Style => style_delta += 1,
            }
        }
        let bucket = self.ensure_bucket_mut(today);
        bucket.grammar = bucket.grammar.saturating_add(grammar_delta);
        bucket.clarity = bucket.clarity.saturating_add(clarity_delta);
        bucket.style = bucket.style.saturating_add(style_delta);
    }

    pub fn record_suggestion_shown(&mut self, count: u64) {
        self.roll_day_if_needed();
        self.suggestions_shown = self.suggestions_shown.saturating_add(count);
    }

    pub fn record_suggestion_accepted(&mut self, count: u64) {
        self.roll_day_if_needed();
        self.suggestions_accepted = self.suggestions_accepted.saturating_add(count);
    }

    /// Tracks dismissed/ignored words to surface `"Suggested from your writing"`.
    pub fn record_dismissed_term(&mut self, term: &str) {
        let trimmed = term.trim();
        if trimmed.is_empty() {
            return;
        }
        *self.dismissed_terms.entry(trimmed.to_string()).or_insert(0) += 1;
    }

    /// Average latency in milliseconds (rounded up to minimum 1ms if runs > 0).
    pub fn avg_latency_ms(&self) -> u64 {
        if self.lint_runs_today == 0 {
            return 0;
        }
        let avg_us = self.total_lint_us / self.lint_runs_today;
        (avg_us / 1000).max(1)
    }

    /// Rolling p99 latency in milliseconds across the ring buffer.
    pub fn p99_latency_ms(&self) -> u64 {
        if self.latency_samples_us.is_empty() {
            return 0;
        }
        let mut sorted: Vec<u64> = self.latency_samples_us.iter().copied().collect();
        sorted.sort_unstable();
        let idx = (((sorted.len() as f64) * 0.99).ceil() as usize).saturating_sub(1);
        let clamped = idx.min(sorted.len() - 1);
        (sorted[clamped] / 1000).max(1)
    }

    /// Ratio of accepted suggestions to shown suggestions (`0.0` when none shown).
    pub fn acceptance_rate(&self) -> f64 {
        if self.suggestions_shown == 0 {
            return 0.0;
        }
        (self.suggestions_accepted as f64 / self.suggestions_shown as f64).clamp(0.0, 1.0)
    }

    pub fn hit_count(&self, rule_id: &str) -> u64 {
        self.rule_hits.get(rule_id).copied().unwrap_or(0)
    }

    /// Returns exactly 7 consecutive daily buckets ending at `self.day_epoch`.
    pub fn weekly_buckets(&self) -> Vec<DailyCategoryBucket> {
        let end = self.day_epoch;
        let start = end.saturating_sub((WEEKLY_BUCKET_DAYS - 1) as u64);
        (start..=end)
            .map(|day| {
                self.daily_buckets
                    .iter()
                    .find(|b| b.day_epoch == day)
                    .cloned()
                    .unwrap_or(DailyCategoryBucket {
                        day_epoch: day,
                        grammar: 0,
                        clarity: 0,
                        style: 0,
                    })
            })
            .collect()
    }

    /// Top `limit` rules ranked by total hit count descending.
    pub fn top_rules(&self, limit: usize) -> Vec<(String, u64)> {
        let mut entries: Vec<(String, u64)> = self
            .rule_hits
            .iter()
            .map(|(k, &v)| (k.clone(), v))
            .collect();
        entries.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp(&b.0)));
        entries.truncate(limit);
        entries
    }

    /// Returns repeatedly dismissed terms eligible for quick dictionary addition.
    pub fn suggested_dictionary_words(&self, min_dismissals: u64, limit: usize) -> Vec<String> {
        let mut entries: Vec<(&String, &u64)> = self
            .dismissed_terms
            .iter()
            .filter(|(_, &count)| count >= min_dismissals)
            .collect();
        entries.sort_by(|a, b| b.1.cmp(a.1).then_with(|| a.0.cmp(b.0)));
        entries
            .into_iter()
            .take(limit)
            .map(|(term, _)| term.clone())
            .collect()
    }

    /// Builds a zero-network Overview dashboard snapshot.
    pub fn snapshot(&self, top_rules_limit: usize) -> TelemetrySnapshot {
        TelemetrySnapshot {
            words_checked_today: self.words_checked_today,
            words_checked_yesterday: self.words_checked_yesterday,
            suggestions_shown: self.suggestions_shown,
            suggestions_accepted: self.suggestions_accepted,
            avg_latency_ms: self.avg_latency_ms(),
            p99_latency_ms: self.p99_latency_ms(),
            bytes_sent: 0,
            weekly_issues: self.weekly_buckets(),
            top_rules: self.top_rules(top_rules_limit),
            suggested_dictionary_words: self.suggested_dictionary_words(2, 5),
        }
    }

    /// Advances `day_epoch` if the calendar day has changed (exposed for deterministic tests).
    pub fn roll_day_to(&mut self, target_day_epoch: u64) {
        if target_day_epoch <= self.day_epoch {
            return;
        }
        if target_day_epoch == self.day_epoch + 1 {
            self.words_checked_yesterday = self.words_checked_today;
        } else {
            self.words_checked_yesterday = 0;
        }
        self.day_epoch = target_day_epoch;
        self.words_checked_today = 0;
        self.total_lint_us = 0;
        self.lint_runs_today = 0;
        self.prune_old_buckets();
    }

    fn push_latency_sample(&mut self, latency_us: u64) {
        if self.latency_samples_us.len() >= MAX_LATENCY_SAMPLES {
            self.latency_samples_us.pop_front();
        }
        self.latency_samples_us.push_back(latency_us);
    }

    fn ensure_bucket_mut(&mut self, day: u64) -> &mut DailyCategoryBucket {
        if let Some(pos) = self.daily_buckets.iter().position(|b| b.day_epoch == day) {
            return &mut self.daily_buckets[pos];
        }
        self.daily_buckets.push(DailyCategoryBucket {
            day_epoch: day,
            grammar: 0,
            clarity: 0,
            style: 0,
        });
        self.prune_old_buckets();
        self.daily_buckets
            .iter_mut()
            .find(|b| b.day_epoch == day)
            .expect("bucket just inserted")
    }

    fn prune_old_buckets(&mut self) {
        let min_day = self.day_epoch.saturating_sub((WEEKLY_BUCKET_DAYS - 1) as u64);
        self.daily_buckets.retain(|b| b.day_epoch >= min_day);
        self.daily_buckets.sort_by_key(|b| b.day_epoch);
    }

    fn roll_day_if_needed(&mut self) {
        let today = current_day_epoch();
        if self.day_epoch != today {
            self.roll_day_to(today);
        }
    }
}

pub fn current_day_epoch() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs() / 86_400)
        .unwrap_or(0)
}

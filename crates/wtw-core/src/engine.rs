use crate::builtin::run_builtin_checks;
use crate::config::{AppPrivacyMode, MacosConfig};
use crate::dictionary::Dictionary;
use crate::error::{CoreError, Result};
use crate::lang::{count_words_multilingual, detect_language, Language};
use crate::mask::ExclusionMask;
use crate::pack::{embedded_packs, expand_replacement, format_template, CompiledPack};
use crate::telemetry::TelemetryStore;
use crate::types::{Diagnostic, LintResult, PackSummary, RuleSummary, TextIndex};
use std::cmp::Reverse;
use std::collections::{HashMap, HashSet};
use std::path::Path;
use std::time::Instant;

/// Sub-10ms deterministic writing linter engine.
#[derive(Debug, Clone)]
pub struct Engine {
    packs: HashMap<String, CompiledPack>,
    pack_order: Vec<String>,
    disabled_packs: HashSet<String>,
    disabled_rules: HashSet<String>,
    dictionary: Dictionary,
    telemetry: TelemetryStore,
}

impl Engine {
    /// Initializes an engine preloaded with all embedded domain rule packs.
    pub fn new() -> Result<Self> {
        let packs = embedded_packs()?;
        Ok(Self::from_packs(packs))
    }

    /// Initializes an engine from an explicit set of compiled packs.
    pub fn from_packs(packs: Vec<CompiledPack>) -> Self {
        let mut map = HashMap::with_capacity(packs.len());
        let mut order = Vec::with_capacity(packs.len());
        for pack in packs {
            order.push(pack.id.clone());
            map.insert(pack.id.clone(), pack);
        }
        Self {
            packs: map,
            pack_order: order,
            disabled_packs: HashSet::new(),
            disabled_rules: HashSet::new(),
            dictionary: Dictionary::new(),
            telemetry: TelemetryStore::new(),
        }
    }

    /// Applies persisted disabled packs/rules from `MacosConfig`.
    pub fn apply_config(&mut self, config: &MacosConfig) {
        self.disabled_packs = config.disabled_packs.iter().cloned().collect();
        self.disabled_rules = config.disabled_rules.iter().cloned().collect();
    }

    pub fn set_dictionary(&mut self, dictionary: Dictionary) {
        self.dictionary = dictionary;
    }

    pub fn dictionary(&self) -> &Dictionary {
        &self.dictionary
    }

    pub fn dictionary_mut(&mut self) -> &mut Dictionary {
        &mut self.dictionary
    }

    pub fn telemetry(&self) -> &TelemetryStore {
        &self.telemetry
    }

    pub fn set_telemetry(&mut self, telemetry: TelemetryStore) {
        self.telemetry = telemetry;
    }

    /// Registers or replaces a compiled rule pack from TOML text.
    pub fn import_pack_toml(&mut self, toml_str: &str, source: impl Into<String>) -> Result<String> {
        let pack = CompiledPack::from_toml_str(toml_str, source)?;
        let id = pack.id.clone();
        if !self.packs.contains_key(&id) {
            self.pack_order.push(id.clone());
        }
        self.packs.insert(id.clone(), pack);
        Ok(id)
    }

    /// Registers or replaces a compiled rule pack from disk.
    pub fn import_pack_file(&mut self, path: &Path) -> Result<String> {
        let pack = CompiledPack::from_file(path)?;
        let id = pack.id.clone();
        if !self.packs.contains_key(&id) {
            self.pack_order.push(id.clone());
        }
        self.packs.insert(id.clone(), pack);
        Ok(id)
    }

    pub fn set_pack_enabled(&mut self, pack_id: &str, enabled: bool) -> Result<()> {
        if !self.packs.contains_key(pack_id) {
            return Err(CoreError::PackNotFound(pack_id.to_string()));
        }
        if enabled {
            self.disabled_packs.remove(pack_id);
        } else {
            self.disabled_packs.insert(pack_id.to_string());
        }
        Ok(())
    }

    pub fn set_rule_enabled(&mut self, rule_id: &str, enabled: bool) {
        if enabled {
            self.disabled_rules.remove(rule_id);
        } else {
            self.disabled_rules.insert(rule_id.to_string());
        }
    }

    pub fn list_packs(&self) -> Vec<PackSummary> {
        self.pack_order
            .iter()
            .filter_map(|id| self.packs.get(id))
            .map(|p| PackSummary {
                id: p.id.clone(),
                name: p.meta.name.clone(),
                domain: p.meta.domain.clone(),
                version: p.meta.version.clone(),
                description: p.meta.description.clone(),
                always_on: p.meta.always_on,
                enabled: !self.disabled_packs.contains(&p.id),
                rule_count: p.rules.len(),
                source: p.source.clone(),
            })
            .collect()
    }

    pub fn list_rules(&self, pack_id: &str) -> Result<Vec<RuleSummary>> {
        let pack = self
            .packs
            .get(pack_id)
            .ok_or_else(|| CoreError::PackNotFound(pack_id.to_string()))?;

        Ok(pack
            .rules
            .iter()
            .map(|r| RuleSummary {
                id: r.def.id.clone(),
                name: r.def.name.clone(),
                pack_id: pack.id.clone(),
                category: r.def.category,
                severity: r.def.severity,
                message: r.def.message.clone(),
                enabled: !self.disabled_rules.contains(&r.def.id),
                hit_count: self.telemetry.hit_count(&r.def.id),
            })
            .collect())
    }

    /// Lints `text` using the requested `pack_ids` (filtering out globally disabled packs/rules).
    pub fn lint(&mut self, text: &str, pack_ids: &[&str]) -> LintResult {
        self.lint_with_context(text, pack_ids, None)
    }

    /// Lints `text` with optional app `bundle_id` context for scoped dictionary & rule ignores.
    pub fn lint_with_context(
        &mut self,
        text: &str,
        pack_ids: &[&str],
        bundle_id: Option<&str>,
    ) -> LintResult {
        let start = Instant::now();
        let word_count = count_words_multilingual(text);

        let mut active_packs = Vec::new();
        let mut seen = HashSet::new();
        for &id in pack_ids {
            if self.packs.contains_key(id)
                && !self.disabled_packs.contains(id)
                && seen.insert(id.to_string())
            {
                active_packs.push(id.to_string());
            }
        }

        if text.is_empty() || active_packs.is_empty() {
            let latency_us = start.elapsed().as_micros() as u64;
            return LintResult {
                diagnostics: Vec::new(),
                latency_us,
                word_count,
                active_packs,
            };
        }

        let index = TextIndex::new(text);
        let mask = ExclusionMask::build(text);
        let mut raw_diags = Vec::new();
        let mut false_flags_avoided = 0u64;

        if active_packs.iter().any(|id| id == "general") {
            for diag in run_builtin_checks(text, &index, &mask, &self.disabled_rules) {
                if self.dictionary.contains_for_app(&diag.matched_text, bundle_id)
                    || self
                        .dictionary
                        .is_rule_ignored(&diag.rule_id, &diag.rule_name, bundle_id)
                {
                    false_flags_avoided += 1;
                    continue;
                }
                raw_diags.push(diag);
            }
        }

        for pack_id in &active_packs {
            let Some(pack) = self.packs.get(pack_id) else {
                continue;
            };
            let matches = pack.regex_set.matches(text);
            if !matches.matched_any() {
                continue;
            }
            for rule_idx in matches.iter() {
                let rule = &pack.rules[rule_idx];
                if self.disabled_rules.contains(&rule.def.id) {
                    continue;
                }
                if self
                    .dictionary
                    .is_rule_ignored(&rule.def.id, &rule.def.name, bundle_id)
                {
                    false_flags_avoided += 1;
                    continue;
                }
                for caps in rule.regex.captures_iter(text) {
                    let Some(m) = caps.get(0) else {
                        continue;
                    };
                    if m.start() == m.end() {
                        continue;
                    }
                    if !rule.def.check_code && mask.overlaps(m.start(), m.end()) {
                        continue;
                    }
                    let matched = m.as_str();
                    if self.dictionary.contains_for_app(matched, bundle_id) {
                        false_flags_avoided += 1;
                        continue;
                    }

                    let replacement = rule
                        .def
                        .replacement
                        .as_deref()
                        .map(|tpl| expand_replacement(tpl, matched, &caps));

                    let suggestions = rule
                        .def
                        .suggestions
                        .iter()
                        .map(|s| format_template(s, matched, &caps))
                        .collect();

                    raw_diags.push(Diagnostic {
                        rule_id: rule.def.id.clone(),
                        rule_name: rule.def.name.clone(),
                        pack_id: pack.id.clone(),
                        category: rule.def.category,
                        severity: rule.def.severity,
                        span: index.span(m.start(), m.end()),
                        matched_text: matched.to_string(),
                        message: format_template(&rule.def.message, matched, &caps),
                        replacement,
                        suggestions,
                        slm_prompt: rule.def.slm_prompt.clone(),
                    });
                }
            }
        }

        if false_flags_avoided > 0 {
            self.dictionary
                .record_false_flag_avoided(false_flags_avoided);
        }

        let diagnostics = resolve_overlaps(raw_diags);

        let latency_us = start.elapsed().as_micros() as u64;
        self.telemetry.record_lint_with_categories(
            word_count,
            latency_us,
            diagnostics.iter().map(|d| (d.rule_id.as_str(), d.category)),
        );

        LintResult {
            diagnostics,
            latency_us,
            word_count,
            active_packs,
        }
    }

    /// Resolves routing + privacy guardrails for `bundle_id`, then lints `text` if active.
    pub fn lint_for_app(
        &mut self,
        text: &str,
        bundle_id: &str,
        config: &MacosConfig,
    ) -> LintResult {
        if config.master_enabled == Some(false) {
            return LintResult {
                diagnostics: Vec::new(),
                latency_us: 0,
                word_count: 0,
                active_packs: Vec::new(),
            };
        }

        let decision = config.resolve_for_app(bundle_id);
        if decision.mode != AppPrivacyMode::Active {
            return LintResult {
                diagnostics: Vec::new(),
                latency_us: 0,
                word_count: 0,
                active_packs: Vec::new(),
            };
        }

        let pack_refs: Vec<&str> = decision.packs.iter().map(String::as_str).collect();
        self.lint_with_context(text, &pack_refs, Some(bundle_id))
    }

    /// Detects the language of `text` (unless overridden by `config.language`) and routes
    /// to the matching base language pack (`general`, `es-general`, `zh-general`, `hi-general`,
    /// or `fr-general`). Returns `(Language, LintResult)`.
    pub fn lint_auto_language(
        &mut self,
        text: &str,
        bundle_id: Option<&str>,
        config: &MacosConfig,
    ) -> (Language, LintResult) {
        let lang = config
            .language
            .as_deref()
            .and_then(Language::from_code)
            .unwrap_or_else(|| detect_language(text));

        let pack_id = lang.default_pack_id();
        let result = self.lint_with_context(text, &[pack_id], bundle_id);
        (lang, result)
    }
}

/// Sorts diagnostics by start position, severity, and span length, dropping overlapping lower-priority hits.
fn resolve_overlaps(mut diags: Vec<Diagnostic>) -> Vec<Diagnostic> {
    diags.sort_by_key(|d| {
        (
            d.span.byte_start,
            Reverse(d.severity),
            Reverse(d.span.byte_end.saturating_sub(d.span.byte_start)),
        )
    });

    let mut accepted: Vec<Diagnostic> = Vec::with_capacity(diags.len());
    let mut last_end = 0usize;

    for diag in diags {
        if diag.span.byte_start >= last_end {
            last_end = diag.span.byte_end;
            accepted.push(diag);
        }
    }

    accepted
}

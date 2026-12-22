use crate::error::Result;
use serde::{Deserialize, Serialize};
use std::path::Path;

/// Classification for a custom dictionary entry (`dictionary.toml`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DictionaryEntryType {
    #[default]
    Jargon,
    Name,
    Brand,
    IgnoreRule,
}

impl DictionaryEntryType {
    pub fn as_str(self) -> &'static str {
        match self {
            DictionaryEntryType::Jargon => "jargon",
            DictionaryEntryType::Name => "name",
            DictionaryEntryType::Brand => "brand",
            DictionaryEntryType::IgnoreRule => "ignore_rule",
        }
    }
}

/// Scope controlling where a dictionary entry applies.
/// Serialized cleanly as `"all_apps"` or a macOS bundle ID string (e.g. `"md.obsidian"`).
#[derive(Debug, Clone, Default, PartialEq, Eq, Hash)]
pub enum DictionaryScope {
    #[default]
    AllApps,
    App(String),
}

impl DictionaryScope {
    pub fn as_str(&self) -> &str {
        match self {
            DictionaryScope::AllApps => "all_apps",
            DictionaryScope::App(bundle_id) => bundle_id.as_str(),
        }
    }

    pub fn matches_app(&self, bundle_id: Option<&str>) -> bool {
        match self {
            DictionaryScope::AllApps => true,
            DictionaryScope::App(scoped_id) => bundle_id
                .map(|id| id.eq_ignore_ascii_case(scoped_id))
                .unwrap_or(false),
        }
    }
}

impl Serialize for DictionaryScope {
    fn serialize<S>(&self, serializer: S) -> std::result::Result<S::Ok, S::Error>
    where
        S: serde::Serializer,
    {
        serializer.serialize_str(self.as_str())
    }
}

impl<'de> Deserialize<'de> for DictionaryScope {
    fn deserialize<D>(deserializer: D) -> std::result::Result<Self, D::Error>
    where
        D: serde::Deserializer<'de>,
    {
        let raw = String::deserialize(deserializer)?;
        let trimmed = raw.trim();
        if trimmed.is_empty() || trimmed.eq_ignore_ascii_case("all_apps") {
            Ok(DictionaryScope::AllApps)
        } else {
            Ok(DictionaryScope::App(trimmed.to_string()))
        }
    }
}

/// Single structured entry persisted in `~/.config/wordsmith/dictionary.toml`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DictionaryEntry {
    pub id: String,
    pub word: String,
    #[serde(default)]
    pub entry_type: DictionaryEntryType,
    #[serde(default)]
    pub scope: DictionaryScope,
    #[serde(default = "today_iso_date")]
    pub added_at: String,
}

impl DictionaryEntry {
    pub fn new(
        word: impl Into<String>,
        entry_type: DictionaryEntryType,
        scope: DictionaryScope,
    ) -> Self {
        let word = word.into().trim().to_string();
        let slug = make_entry_id(&word, entry_type, &scope);
        Self {
            id: slug,
            word,
            entry_type,
            scope,
            added_at: today_iso_date(),
        }
    }
}

/// TOML document persisted at `~/.config/wordsmith/dictionary.toml`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct DictionaryDocument {
    #[serde(default)]
    pub false_flags_avoided: u64,
    #[serde(default)]
    pub entries: Vec<DictionaryEntry>,
}

/// Case-insensitive personal dictionary with typed entries, per-app scoping,
/// TOML/plain-text import & export, and false-flag avoidance accounting.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Dictionary {
    entries: Vec<DictionaryEntry>,
    false_flags_avoided: u64,
}

impl Dictionary {
    pub fn new() -> Self {
        Self::default()
    }

    /// Loads `dictionary.toml` (or falls back to legacy newline-delimited `.txt` format).
    /// Returns an empty dictionary if `path` does not exist yet.
    pub fn load_or_empty(path: &Path) -> Result<Self> {
        if !path.exists() {
            return Ok(Self::new());
        }
        let raw = std::fs::read_to_string(path)?;
        let is_toml = path
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|e| e.eq_ignore_ascii_case("toml"));

        if is_toml || raw.contains("[[entries]]") || raw.contains("false_flags_avoided") {
            let doc: DictionaryDocument = toml::from_str(&raw)?;
            Ok(Self {
                entries: doc.entries,
                false_flags_avoided: doc.false_flags_avoided,
            })
        } else {
            let mut dict = Self::new();
            dict.import_plain_text(&raw);
            Ok(dict)
        }
    }

    /// Persists the dictionary as structured `dictionary.toml`.
    pub fn save(&self, path: &Path) -> Result<()> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let content = self.export_toml()?;
        std::fs::write(path, content)?;
        Ok(())
    }

    /// Serializes the dictionary into TOML format.
    pub fn export_toml(&self) -> Result<String> {
        let mut sorted_entries = self.entries.clone();
        sorted_entries.sort_by(|a, b| {
            a.word
                .to_ascii_lowercase()
                .cmp(&b.word.to_ascii_lowercase())
                .then_with(|| a.scope.as_str().cmp(b.scope.as_str()))
        });
        let doc = DictionaryDocument {
            false_flags_avoided: self.false_flags_avoided,
            entries: sorted_entries,
        };
        Ok(toml::to_string_pretty(&doc)?)
    }

    /// Merges entries from a TOML dictionary string. Returns the count of newly inserted entries.
    pub fn import_toml(&mut self, raw: &str) -> Result<usize> {
        let doc: DictionaryDocument = toml::from_str(raw)?;
        let mut added = 0usize;
        for entry in doc.entries {
            if self.add_entry(entry) {
                added += 1;
            }
        }
        self.false_flags_avoided = self.false_flags_avoided.saturating_add(doc.false_flags_avoided);
        Ok(added)
    }

    /// Exports non-rule words as a sorted newline-delimited list.
    pub fn export_plain_text(&self) -> String {
        let mut content = String::from("# Wordsmith custom dictionary (one entry per line)\n");
        for word in self.list() {
            content.push_str(&word);
            content.push('\n');
        }
        content
    }

    /// Imports words from newline-delimited text (`#` comments ignored).
    /// Returns the count of newly inserted entries.
    pub fn import_plain_text(&mut self, raw: &str) -> usize {
        let mut added = 0usize;
        for line in raw.lines() {
            let trimmed = line.trim();
            if !trimmed.is_empty() && !trimmed.starts_with('#') && self.add(trimmed) {
                added += 1;
            }
        }
        added
    }

    /// Adds a global `Jargon` word (backward-compatible helper).
    pub fn add(&mut self, word: &str) -> bool {
        let normalized = word.trim();
        if normalized.is_empty() {
            return false;
        }
        self.add_entry(DictionaryEntry::new(
            normalized,
            DictionaryEntryType::Jargon,
            DictionaryScope::AllApps,
        ))
    }

    /// Adds a structured entry unless an equivalent `(word, entry_type, scope)` already exists.
    pub fn add_entry(&mut self, mut entry: DictionaryEntry) -> bool {
        entry.word = entry.word.trim().to_string();
        if entry.word.is_empty() {
            return false;
        }
        if entry.id.trim().is_empty() {
            entry.id = make_entry_id(&entry.word, entry.entry_type, &entry.scope);
        }
        if entry.added_at.trim().is_empty() {
            entry.added_at = today_iso_date();
        }
        let exists = self.entries.iter().any(|existing| {
            existing.word.eq_ignore_ascii_case(&entry.word)
                && existing.entry_type == entry.entry_type
                && existing.scope == entry.scope
        });
        if exists {
            return false;
        }
        self.entries.push(entry);
        true
    }

    /// Removes all entries matching `word` case-insensitively.
    pub fn remove(&mut self, word: &str) -> bool {
        let target = word.trim();
        let before = self.entries.len();
        self.entries.retain(|e| !e.word.eq_ignore_ascii_case(target));
        self.entries.len() < before
    }

    /// Removes the entry with the given `id`.
    pub fn remove_by_id(&mut self, id: &str) -> bool {
        let before = self.entries.len();
        self.entries.retain(|e| e.id != id);
        self.entries.len() < before
    }

    /// Checks whether `word` is suppressed globally (`AllApps` scope).
    pub fn contains(&self, word: &str) -> bool {
        self.contains_for_app(word, None)
    }

    /// Checks whether `word` is suppressed for the given `bundle_id` (including `AllApps`).
    pub fn contains_for_app(&self, word: &str, bundle_id: Option<&str>) -> bool {
        let target = word.trim();
        if target.is_empty() {
            return false;
        }
        self.entries.iter().any(|entry| {
            entry.entry_type != DictionaryEntryType::IgnoreRule
                && entry.scope.matches_app(bundle_id)
                && entry.word.eq_ignore_ascii_case(target)
        })
    }

    /// Checks whether a rule (by ID or slug/name) is explicitly ignored for `bundle_id`.
    pub fn is_rule_ignored(&self, rule_id: &str, rule_name: &str, bundle_id: Option<&str>) -> bool {
        self.entries.iter().any(|entry| {
            entry.entry_type == DictionaryEntryType::IgnoreRule
                && entry.scope.matches_app(bundle_id)
                && (entry.word.eq_ignore_ascii_case(rule_id)
                    || entry.word.eq_ignore_ascii_case(rule_name))
        })
    }

    pub fn entries(&self) -> &[DictionaryEntry] {
        &self.entries
    }

    pub fn false_flags_avoided(&self) -> u64 {
        self.false_flags_avoided
    }

    pub fn record_false_flag_avoided(&mut self, count: u64) {
        self.false_flags_avoided = self.false_flags_avoided.saturating_add(count);
    }

    /// Lists all unique normalized non-rule words sorted alphabetically.
    pub fn list(&self) -> Vec<String> {
        let mut out: Vec<String> = self
            .entries
            .iter()
            .filter(|e| e.entry_type != DictionaryEntryType::IgnoreRule)
            .map(|e| e.word.to_ascii_lowercase())
            .collect();
        out.sort_unstable();
        out.dedup();
        out
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }
}

fn make_entry_id(word: &str, entry_type: DictionaryEntryType, scope: &DictionaryScope) -> String {
    let mut slug = String::new();
    for ch in word.chars() {
        if ch.is_ascii_alphanumeric() {
            slug.push(ch.to_ascii_lowercase());
        } else if !slug.ends_with('-') {
            slug.push('-');
        }
    }
    let slug = slug.trim_matches('-');
    let scope_part = match scope {
        DictionaryScope::AllApps => "all".to_string(),
        DictionaryScope::App(bundle_id) => bundle_id
            .chars()
            .map(|c| {
                if c.is_ascii_alphanumeric() {
                    c.to_ascii_lowercase()
                } else {
                    '-'
                }
            })
            .collect(),
    };
    format!("{}-{}-{}", entry_type.as_str(), scope_part, slug)
}

/// Returns the current UTC date as `YYYY-MM-DD` without external date crates.
fn today_iso_date() -> String {
    let days = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| (d.as_secs() / 86_400) as i64)
        .unwrap_or(0);
    // Howard Hinnant's civil_from_days algorithm.
    let z = days + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365;
    let y = yoe as i64 + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = if m <= 2 { y + 1 } else { y };
    format!("{year:04}-{m:02}-{d:02}")
}

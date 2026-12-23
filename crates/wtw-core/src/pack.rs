use crate::error::{CoreError, Result};
use crate::types::{Category, Severity};
use regex::{Captures, Regex, RegexSet};
use serde::{Deserialize, Serialize};
use std::path::Path;

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct PackFile {
    pub pack: PackMeta,
    #[serde(default)]
    pub rules: Vec<RuleDef>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct PackMeta {
    pub id: Option<String>,
    pub name: String,
    #[serde(default = "default_domain")]
    pub domain: String,
    #[serde(default = "default_version")]
    pub version: String,
    #[serde(default)]
    pub description: String,
    #[serde(default)]
    pub always_on: bool,
}

fn default_domain() -> String {
    "general".to_string()
}

fn default_version() -> String {
    "0.1.0".to_string()
}

fn default_category() -> Category {
    Category::Clarity
}

fn default_severity() -> Severity {
    Severity::Warning
}

#[derive(Debug, Clone, Deserialize, Serialize)]
pub struct RuleDef {
    pub id: String,
    pub name: String,
    #[serde(default = "default_category")]
    pub category: Category,
    #[serde(default = "default_severity")]
    pub severity: Severity,
    pub pattern: String,
    #[serde(default)]
    pub case_insensitive: bool,
    #[serde(default)]
    pub check_code: bool,
    pub message: String,
    #[serde(default)]
    pub replacement: Option<String>,
    #[serde(default)]
    pub suggestions: Vec<String>,
    #[serde(default)]
    pub slm_prompt: Option<String>,
}

#[derive(Debug, Clone)]
pub struct CompiledRule {
    pub def: RuleDef,
    pub regex: Regex,
}

#[derive(Debug, Clone)]
pub struct CompiledPack {
    pub id: String,
    pub meta: PackMeta,
    pub source: String,
    pub rules: Vec<CompiledRule>,
    pub regex_set: RegexSet,
}

impl CompiledPack {
    /// Parses and compiles a TOML rule pack string.
    pub fn from_toml_str(toml_str: &str, source: impl Into<String>) -> Result<Self> {
        let parsed: PackFile = toml::from_str(toml_str)?;
        let pack_id = parsed
            .pack
            .id
            .clone()
            .unwrap_or_else(|| slugify(&parsed.pack.name));

        if pack_id.is_empty() {
            return Err(CoreError::InvalidPack("pack id/name must not be empty".into()));
        }

        let mut compiled_rules = Vec::with_capacity(parsed.rules.len());
        let mut patterns = Vec::with_capacity(parsed.rules.len());

        for rule in parsed.rules {
            if rule.id.trim().is_empty() {
                return Err(CoreError::InvalidPack("rule id must not be empty".into()));
            }
            let effective_pattern = if rule.case_insensitive {
                format!("(?i:{})", rule.pattern)
            } else {
                rule.pattern.clone()
            };
            let regex = Regex::new(&effective_pattern).map_err(|source| CoreError::RegexCompile {
                rule_id: rule.id.clone(),
                source,
            })?;
            patterns.push(effective_pattern);
            compiled_rules.push(CompiledRule { def: rule, regex });
        }

        let regex_set = RegexSet::new(&patterns).map_err(|source| CoreError::RegexCompile {
            rule_id: pack_id.clone(),
            source,
        })?;

        Ok(Self {
            id: pack_id,
            meta: parsed.pack,
            source: source.into(),
            rules: compiled_rules,
            regex_set,
        })
    }

    /// Loads and compiles a TOML rule pack from disk.
    pub fn from_file(path: &Path) -> Result<Self> {
        let content = std::fs::read_to_string(path)?;
        let source = path
            .file_name()
            .and_then(|s| s.to_str())
            .unwrap_or("custom.toml")
            .to_string();
        Self::from_toml_str(&content, source)
    }
}

/// Returns the built-in domain packs embedded into the binary.
pub fn embedded_packs() -> Result<Vec<CompiledPack>> {
    const BUILTINS: &[(&str, &str)] = &[
        ("general/base.toml", include_str!("../../../packs/general/base.toml")),
        (
            "chat-and-prompts/concise.toml",
            include_str!("../../../packs/chat-and-prompts/concise.toml"),
        ),
        (
            "tech-docs/clarity.toml",
            include_str!("../../../packs/tech-docs/clarity.toml"),
        ),
        (
            "prompt-optimizer/prompts.toml",
            include_str!("../../../packs/prompt-optimizer/prompts.toml"),
        ),
        ("legal/contracts.toml", include_str!("../../../packs/legal/contracts.toml")),
        (
            "academic/writing.toml",
            include_str!("../../../packs/academic/writing.toml"),
        ),
        (
            "professional-email/formal.toml",
            include_str!("../../../packs/professional-email/formal.toml"),
        ),
        ("es/base.toml", include_str!("../../../packs/es/base.toml")),
        ("zh/base.toml", include_str!("../../../packs/zh/base.toml")),
        ("hi/base.toml", include_str!("../../../packs/hi/base.toml")),
        ("fr/base.toml", include_str!("../../../packs/fr/base.toml")),
    ];

    let mut packs = Vec::with_capacity(BUILTINS.len());
    for &(source, raw) in BUILTINS {
        packs.push(CompiledPack::from_toml_str(raw, source)?);
    }
    Ok(packs)
}

/// Expands `{match}`, `{1}`, `{2}` placeholders inside messages and suggestions.
pub fn format_template(template: &str, matched: &str, caps: &Captures<'_>) -> String {
    let mut out = template.replace("{match}", matched);
    for idx in 1..caps.len() {
        let placeholder = format!("{{{idx}}}");
        if out.contains(&placeholder) {
            let value = caps.get(idx).map(|m| m.as_str()).unwrap_or("");
            out = out.replace(&placeholder, value);
        }
    }
    out
}

/// Expands `$1`, `$2` regex replacements and preserves leading uppercase when appropriate.
pub fn expand_replacement(template: &str, matched: &str, caps: &Captures<'_>) -> String {
    let mut expanded = String::new();
    caps.expand(template, &mut expanded);
    preserve_leading_case(matched, &expanded)
}

/// Capitalizes the first character of `replacement` if `original` starts with an uppercase letter.
pub fn preserve_leading_case(original: &str, replacement: &str) -> String {
    let Some(orig_first) = original.chars().next() else {
        return replacement.to_string();
    };
    let Some(rep_first) = replacement.chars().next() else {
        return replacement.to_string();
    };
    if orig_first.is_uppercase() && rep_first.is_lowercase() {
        let mut out = String::with_capacity(replacement.len());
        for ch in rep_first.to_uppercase() {
            out.push(ch);
        }
        out.push_str(&replacement[rep_first.len_utf8()..]);
        out
    } else {
        replacement.to_string()
    }
}

fn slugify(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut prev_dash = false;
    for ch in input.chars() {
        if ch.is_ascii_alphanumeric() {
            out.push(ch.to_ascii_lowercase());
            prev_dash = false;
        } else if !prev_dash && !out.is_empty() {
            out.push('-');
            prev_dash = true;
        }
    }
    while out.ends_with('-') {
        out.pop();
    }
    out
}

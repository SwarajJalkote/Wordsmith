use serde::{Deserialize, Serialize};

/// Severity level for a diagnostic, ordered from lowest to highest priority.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Severity {
    Info,
    Warning,
    Error,
}

impl Severity {
    pub fn as_str(self) -> &'static str {
        match self {
            Severity::Error => "error",
            Severity::Warning => "warning",
            Severity::Info => "info",
        }
    }
}

/// User-facing issue category matching the macOS overlay styling.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Category {
    Grammar,
    Clarity,
    Style,
}

impl Category {
    pub fn as_str(self) -> &'static str {
        match self {
            Category::Grammar => "Grammar",
            Category::Clarity => "Clarity",
            Category::Style => "Style",
        }
    }
}

/// Source span containing UTF-8 byte offsets, UTF-16 code unit offsets (for macOS AX / NSRange),
/// and 1-based line/column coordinates (for CLI / LSP).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Span {
    pub byte_start: usize,
    pub byte_end: usize,
    pub utf16_start: usize,
    pub utf16_end: usize,
    pub line: usize,
    pub column: usize,
}

/// Single diagnostic produced by a deterministic rule.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Diagnostic {
    pub rule_id: String,
    pub rule_name: String,
    pub pack_id: String,
    pub category: Category,
    pub severity: Severity,
    pub span: Span,
    pub matched_text: String,
    pub message: String,
    pub replacement: Option<String>,
    pub suggestions: Vec<String>,
    pub slm_prompt: Option<String>,
}

/// Summary metadata for a loaded rule pack.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PackSummary {
    pub id: String,
    pub name: String,
    pub domain: String,
    pub version: String,
    pub description: String,
    pub always_on: bool,
    pub enabled: bool,
    pub rule_count: usize,
    pub source: String,
}

/// Summary metadata for an individual rule within a pack.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RuleSummary {
    pub id: String,
    pub name: String,
    pub pack_id: String,
    pub category: Category,
    pub severity: Severity,
    pub message: String,
    pub enabled: bool,
    pub hit_count: u64,
}

/// Result returned from linting a text buffer.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LintResult {
    pub diagnostics: Vec<Diagnostic>,
    pub latency_us: u64,
    pub word_count: usize,
    pub active_packs: Vec<String>,
}

const CHECKPOINT_STRIDE: usize = 256;

/// Fast index mapping UTF-8 byte offsets to UTF-16 code-unit offsets and 1-based line/column.
#[derive(Debug, Clone)]
pub struct TextIndex<'a> {
    text: &'a str,
    line_starts: Vec<usize>,
    /// Stores `(byte_offset, utf16_offset)` every `CHECKPOINT_STRIDE` bytes on char boundaries.
    utf16_checkpoints: Vec<(usize, usize)>,
}

impl<'a> TextIndex<'a> {
    /// Builds an index in a single linear pass over `text`.
    pub fn new(text: &'a str) -> Self {
        let mut line_starts = vec![0];
        let mut utf16_checkpoints = vec![(0, 0)];
        let mut utf16_acc = 0usize;
        let mut next_checkpoint = CHECKPOINT_STRIDE;

        for (byte_idx, ch) in text.char_indices() {
            if byte_idx >= next_checkpoint {
                utf16_checkpoints.push((byte_idx, utf16_acc));
                next_checkpoint = byte_idx + CHECKPOINT_STRIDE;
            }
            if ch == '\n' {
                line_starts.push(byte_idx + 1);
            }
            utf16_acc += ch.len_utf16();
        }

        Self {
            text,
            line_starts,
            utf16_checkpoints,
        }
    }

    /// Converts a valid UTF-8 char-boundary byte offset into a UTF-16 code unit offset.
    pub fn utf16_offset(&self, byte_offset: usize) -> usize {
        let clamped = byte_offset.min(self.text.len());
        let idx = match self
            .utf16_checkpoints
            .binary_search_by_key(&clamped, |&(b, _)| b)
        {
            Ok(i) => return self.utf16_checkpoints[i].1,
            Err(i) => i.saturating_sub(1),
        };
        let (start_byte, start_utf16) = self.utf16_checkpoints[idx];
        let mut utf16 = start_utf16;
        for ch in self.text[start_byte..clamped].chars() {
            utf16 += ch.len_utf16();
        }
        utf16
    }

    /// Returns 1-based `(line, column)` where `column` is counted in Unicode scalar values.
    pub fn line_col(&self, byte_offset: usize) -> (usize, usize) {
        let clamped = byte_offset.min(self.text.len());
        let line_idx = match self.line_starts.binary_search(&clamped) {
            Ok(i) => i,
            Err(i) => i.saturating_sub(1),
        };
        let line_start = self.line_starts[line_idx];
        let col = self.text[line_start..clamped].chars().count() + 1;
        (line_idx + 1, col)
    }

    /// Constructs a full `Span` for `[byte_start, byte_end)`.
    pub fn span(&self, byte_start: usize, byte_end: usize) -> Span {
        let (line, column) = self.line_col(byte_start);
        Span {
            byte_start,
            byte_end,
            utf16_start: self.utf16_offset(byte_start),
            utf16_end: self.utf16_offset(byte_end),
            line,
            column,
        }
    }
}

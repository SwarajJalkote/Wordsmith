use regex::Regex;
use std::sync::OnceLock;

/// Byte-offset mask covering fenced code blocks, inline code spans, and URLs.
#[derive(Debug, Clone, Default)]
pub struct ExclusionMask {
    ranges: Vec<(usize, usize)>,
}

fn fenced_code_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"(?ms)^```[^\n]*\n.*?^```").expect("valid fenced code regex"))
}

fn inline_code_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"`[^`\n]+`").expect("valid inline code regex"))
}

fn url_re() -> &'static Regex {
    static RE: OnceLock<Regex> = OnceLock::new();
    RE.get_or_init(|| Regex::new(r"https?://[^\s)\]>]+").expect("valid url regex"))
}

impl ExclusionMask {
    /// Builds sorted, merged exclusion intervals for `text`.
    pub fn build(text: &str) -> Self {
        let mut raw = Vec::new();
        for re in [fenced_code_re(), inline_code_re(), url_re()] {
            for m in re.find_iter(text) {
                raw.push((m.start(), m.end()));
            }
        }
        raw.sort_unstable_by_key(|&(start, end)| (start, end));

        let mut merged: Vec<(usize, usize)> = Vec::with_capacity(raw.len());
        for (start, end) in raw {
            if let Some(last) = merged.last_mut() {
                if start <= last.1 {
                    last.1 = last.1.max(end);
                    continue;
                }
            }
            merged.push((start, end));
        }

        Self { ranges: merged }
    }

    /// Returns `true` if `[byte_start, byte_end)` overlaps any masked region.
    pub fn overlaps(&self, byte_start: usize, byte_end: usize) -> bool {
        if self.ranges.is_empty() {
            return false;
        }
        let idx = self.ranges.partition_point(|&(_, end)| end <= byte_start);
        if let Some(&(start, end)) = self.ranges.get(idx) {
            start < byte_end && end > byte_start
        } else {
            false
        }
    }
}

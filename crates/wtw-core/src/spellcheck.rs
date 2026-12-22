use std::collections::{HashMap, HashSet};
use std::sync::OnceLock;

const EMBEDDED_EN_WORDS: &str = include_str!("../data/en_common.txt");
const MAX_INDEX_DELETE_DEPTH: usize = 2;
const MAX_SUGGESTIONS: usize = 3;

/// Fast offline SymSpell (delete-index) + Damerau-Levenshtein spellchecker.
/// Catches arbitrary typos (e.g. `thans`, `thaks`, `thnaks`, `thakns` -> `thanks`)
/// without maintaining 1-to-1 typo mappings.
pub struct SpellChecker {
    /// Core high-frequency words mapped to frequency rank (lower = more common).
    core_ranks: HashMap<String, usize>,
    /// Extended valid words (e.g. host `/usr/share/dict/words` when available) to cut false positives.
    extra_valid: HashSet<String>,
    /// Delete-index mapping deleted-character signatures to candidate core words.
    deletes: HashMap<String, Vec<String>>,
}

impl SpellChecker {
    pub fn global() -> &'static Self {
        static CHECKER: OnceLock<SpellChecker> = OnceLock::new();
        CHECKER.get_or_init(|| Self::build(true))
    }

    /// Builds a spellchecker from the embedded English core list, optionally loading
    /// the host OS dictionary (`/usr/share/dict/words`) as extra valid-only words.
    pub fn build(include_system_dict: bool) -> Self {
        let mut core_ranks: HashMap<String, usize> = HashMap::new();
        let mut deletes: HashMap<String, Vec<String>> = HashMap::new();

        for (line_idx, raw) in EMBEDDED_EN_WORDS.lines().enumerate() {
            let word = raw.trim().to_ascii_lowercase();
            if word.is_empty() || word.starts_with('#') {
                continue;
            }
            if core_ranks.contains_key(&word) {
                continue;
            }
            core_ranks.insert(word.clone(), line_idx);

            // Build SymSpell delete signatures for words of length >= 3 (skip contractions with ').
            if word.len() >= 3 && !word.contains('\'') && word.is_ascii() {
                let mut seen = HashSet::new();
                collect_deletes(&word, MAX_INDEX_DELETE_DEPTH, &mut seen);
                for sig in seen {
                    deletes.entry(sig).or_default().push(word.clone());
                }
            }
        }

        let mut extra_valid = HashSet::new();
        if include_system_dict {
            if let Ok(raw) = std::fs::read_to_string("/usr/share/dict/words") {
                for line in raw.lines() {
                    let w = line.trim().to_ascii_lowercase();
                    if w.len() >= 2 && w.bytes().all(|b| b.is_ascii_alphabetic()) {
                        extra_valid.insert(w);
                    }
                }
            }
        }

        Self {
            core_ranks,
            extra_valid,
            deletes,
        }
    }

    /// Returns `true` if `word` (case-insensitive) is recognized as valid.
    pub fn is_valid(&self, word: &str) -> bool {
        let lower = word.to_ascii_lowercase();
        self.core_ranks.contains_key(&lower) || self.extra_valid.contains(&lower)
    }

    /// Suggests up to `MAX_SUGGESTIONS` corrections for a misspelled word using
    /// SymSpell candidate lookup ranked by `(damerau_levenshtein_distance, frequency_rank)`.
    pub fn suggest(&self, word: &str) -> Vec<String> {
        let lower = word.to_ascii_lowercase();
        if lower.len() < 3 || !lower.is_ascii() || lower.contains('\'') {
            return Vec::new();
        }
        if self.is_valid(&lower) {
            return Vec::new();
        }

        // Use edit distance 1 for very short words (3..=4) and 2 for longer words (>= 5).
        let max_dist = if lower.len() <= 4 { 1 } else { 2 };

        let mut query_deletes = HashSet::new();
        query_deletes.insert(lower.clone());
        collect_deletes(&lower, max_dist, &mut query_deletes);

        let mut candidate_set = HashSet::new();
        if self.core_ranks.contains_key(&lower) {
            candidate_set.insert(lower.clone());
        }
        for sig in &query_deletes {
            if let Some(words) = self.deletes.get(sig) {
                for w in words {
                    candidate_set.insert(w.clone());
                }
            }
        }

        let mut scored: Vec<(usize, usize, usize, String)> = Vec::new();
        for cand in candidate_set {
            let len_diff = cand.len().abs_diff(lower.len());
            if len_diff > max_dist {
                continue;
            }
            let dist = damerau_levenshtein(&lower, &cand);
            if dist == 0 || dist > max_dist {
                continue;
            }
            let rank = self.core_ranks.get(&cand).copied().unwrap_or(usize::MAX);
            scored.push((dist, rank, len_diff, cand));
        }

        scored.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1)).then_with(|| a.2.cmp(&b.2)).then_with(|| a.3.cmp(&b.3)));
        scored.truncate(MAX_SUGGESTIONS);
        scored.into_iter().map(|(_, _, _, w)| w).collect()
    }
}

fn collect_deletes(word: &str, max_depth: usize, out: &mut HashSet<String>) {
    if max_depth == 0 || word.len() <= 1 {
        return;
    }
    let bytes = word.as_bytes();
    for i in 0..bytes.len() {
        let mut deleted = String::with_capacity(bytes.len() - 1);
        deleted.push_str(&word[..i]);
        deleted.push_str(&word[i + 1..]);
        if out.insert(deleted.clone()) && max_depth > 1 {
            collect_deletes(&deleted, max_depth - 1, out);
        }
    }
}

/// Optimal String Alignment (restricted Damerau-Levenshtein) distance covering
/// insertions, deletions, substitutions, and adjacent transpositions (`thakns` <-> `thanks`).
pub fn damerau_levenshtein(a: &str, b: &str) -> usize {
    let ab = a.as_bytes();
    let bb = b.as_bytes();
    let n = ab.len();
    let m = bb.len();
    if n == 0 {
        return m;
    }
    if m == 0 {
        return n;
    }

    let mut d = vec![vec![0usize; m + 1]; n + 1];
    for (i, row) in d.iter_mut().enumerate() {
        row[0] = i;
    }
    for (j, cell) in d[0].iter_mut().enumerate() {
        *cell = j;
    }

    for i in 1..=n {
        for j in 1..=m {
            let cost = usize::from(ab[i - 1] != bb[j - 1]);
            let mut best = (d[i - 1][j] + 1)
                .min(d[i][j - 1] + 1)
                .min(d[i - 1][j - 1] + cost);
            if i > 1 && j > 1 && ab[i - 1] == bb[j - 2] && ab[i - 2] == bb[j - 1] {
                best = best.min(d[i - 2][j - 2] + 1);
            }
            d[i][j] = best;
        }
    }
    d[n][m]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn catches_all_variants_of_thanks_without_one_to_one_map() {
        let checker = SpellChecker::build(false);
        for typo in ["thans", "thaks", "thnaks", "thakns", "thankz", "thnks"] {
            let sugg = checker.suggest(typo);
            assert!(
                sugg.iter().any(|s| s == "thanks"),
                "expected 'thanks' for '{typo}', got {sugg:?}"
            );
        }
    }

    #[test]
    fn catches_common_transpositions_and_typos() {
        let checker = SpellChecker::build(false);
        assert_eq!(checker.suggest("recieve").first().map(String::as_str), Some("receive"));
        assert_eq!(checker.suggest("calender").first().map(String::as_str), Some("calendar"));
        assert_eq!(checker.suggest("teh").first().map(String::as_str), Some("the"));
        assert_eq!(checker.suggest("helllo").first().map(String::as_str), Some("hello"));
    }

    #[test]
    fn damerau_levenshtein_counts_transposition_as_one() {
        assert_eq!(damerau_levenshtein("thakns", "thanks"), 1);
        assert_eq!(damerau_levenshtein("teh", "the"), 1);
        assert_eq!(damerau_levenshtein("thans", "thanks"), 1);
    }
}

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

    /// Recovers a common English core word corrupted by a contiguous keyboard-mash insertion
    /// (e.g. `roaasdasdasddmap` -> `roadmap`, `projezxczxcct` -> `project`, `docuasdfment` -> `document`).
    /// Returns `None` for valid words, camelCase/ALLCAPS identifiers, non-ASCII text, or ambiguous hits.
    pub fn recover_keyboard_mash(&self, word: &str) -> Option<String> {
        if word.len() < 7 || !word.is_ascii() {
            return None;
        }
        let bytes = word.as_bytes();
        if !bytes.iter().all(|b| b.is_ascii_alphabetic()) {
            return None;
        }
        // Skip camelCase / ALLCAPS identifiers; allow lowercase or simple Titlecase only.
        if bytes[1..].iter().any(|b| b.is_ascii_uppercase()) {
            return None;
        }

        let lower = word.to_ascii_lowercase();
        if self.is_valid(&lower) {
            return None;
        }

        let n = lower.len();
        let mut best: Option<(usize, usize, String)> = None; // (removed_len, rank, candidate)

        for i in 0..n {
            for j in (i + 3)..=n {
                let mid = &lower[i..j];
                if !is_keyboard_mash_slice(mid) {
                    continue;
                }
                let removed = j - i;
                if n - removed < 4 {
                    continue;
                }
                let mut cand = String::with_capacity(n - removed);
                cand.push_str(&lower[..i]);
                cand.push_str(&lower[j..]);

                if let Some(&rank) = self.core_ranks.get(&cand) {
                    let replace = match &best {
                        None => true,
                        Some((best_removed, best_rank, _)) => {
                            removed > *best_removed || (removed == *best_removed && rank < *best_rank)
                        }
                    };
                    if replace {
                        best = Some((removed, rank, cand));
                    }
                }
            }
        }

        best.map(|(_, _, cand)| {
            if bytes[0].is_ascii_uppercase() {
                let mut out = String::with_capacity(cand.len());
                out.push(cand.as_bytes()[0].to_ascii_uppercase() as char);
                out.push_str(&cand[1..]);
                out
            } else {
                cand
            }
        })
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

fn is_keyboard_mash_slice(mid: &str) -> bool {
    let b = mid.as_bytes();
    if b.len() < 3 {
        return false;
    }

    // 1. 3+ identical consecutive chars (e.g. "aaa", "zzz", "sss").
    if b.windows(3).any(|w| w[0] == w[1] && w[1] == w[2]) {
        return true;
    }

    // 2. Repeated 2..=4 char pattern back-to-back (e.g. "asdasd", "zxczxc", "qweqwe").
    for pat_len in 2..=4 {
        if b.len() >= pat_len * 2 {
            for start in 0..=(b.len() - pat_len * 2) {
                if b[start..start + pat_len] == b[start + pat_len..start + pat_len * 2] {
                    return true;
                }
            }
        }
    }

    // 3. Contiguous run of >= 4 letters confined to one QWERTY row with >= 3 distinct keys.
    if b.len() >= 4 {
        const ROWS: &[&[u8]] = &[b"qwertyuiop", b"asdfghjkl", b"zxcvbnm"];
        for row in ROWS {
            if b.iter().all(|c| row.contains(c)) {
                let mut distinct = 0u32;
                for &c in b {
                    distinct |= 1u32 << (c - b'a');
                }
                if distinct.count_ones() >= 3 {
                    return true;
                }
            }
        }
    }

    false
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

    #[test]
    fn recovers_keyboard_mashed_core_words_without_touching_valid_or_code() {
        let checker = SpellChecker::build(false);
        assert_eq!(checker.recover_keyboard_mash("roaasdasdasddmap").as_deref(), Some("roadmap"));
        assert_eq!(checker.recover_keyboard_mash("projezxczxcct").as_deref(), Some("project"));
        assert_eq!(checker.recover_keyboard_mash("docuasdfment").as_deref(), Some("document"));
        assert_eq!(checker.recover_keyboard_mash("schqweredule").as_deref(), Some("schedule"));
        assert_eq!(checker.recover_keyboard_mash("Projezxczxcct").as_deref(), Some("Project"));

        // Must never alter valid words or identifiers.
        for safe in ["roadmap", "logs", "Priya", "get_user_profile", "getUserProfile", "SQLCipher", "Apple"] {
            assert_eq!(checker.recover_keyboard_mash(safe), None, "must not alter {safe}");
        }
    }
}

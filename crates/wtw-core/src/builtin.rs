use crate::mask::ExclusionMask;
use crate::pack::preserve_leading_case;
use crate::spellcheck::SpellChecker;
use crate::types::{Category, Diagnostic, Severity, TextIndex};
use std::collections::{HashMap, HashSet};
use std::sync::OnceLock;

const BUILTIN_PACK_ID: &str = "general";

fn common_typos() -> &'static HashMap<&'static str, &'static str> {
    static TYPOS: OnceLock<HashMap<&'static str, &'static str>> = OnceLock::new();
    TYPOS.get_or_init(|| {
        HashMap::from([
            ("accomodate", "accommodate"),
            ("acheive", "achieve"),
            ("adress", "address"),
            ("alot", "a lot"),
            ("arent", "aren't"),
            ("arguement", "argument"),
            ("becuase", "because"),
            ("begining", "beginning"),
            ("beleive", "believe"),
            ("calender", "calendar"),
            ("cant", "can't"),
            ("commited", "committed"),
            ("concious", "conscious"),
            ("definately", "definitely"),
            ("didnt", "didn't"),
            ("doesnt", "doesn't"),
            ("dont", "don't"),
            ("embarass", "embarrass"),
            ("enviroment", "environment"),
            ("existance", "existence"),
            ("explaination", "explanation"),
            ("foriegn", "foreign"),
            ("goverment", "government"),
            ("happend", "happened"),
            ("hasnt", "hasn't"),
            ("havent", "haven't"),
            ("immediatly", "immediately"),
            ("independant", "independent"),
            ("isnt", "isn't"),
            ("langauge", "language"),
            ("maintainance", "maintenance"),
            ("neccessary", "necessary"),
            ("occured", "occurred"),
            ("occurence", "occurrence"),
            ("persistant", "persistent"),
            ("priviledge", "privilege"),
            ("publically", "publicly"),
            ("realy", "really"),
            ("recieve", "receive"),
            ("refered", "referred"),
            ("relevent", "relevant"),
            ("seperate", "separate"),
            ("successfull", "successful"),
            ("teh", "the"),
            ("tommorow", "tomorrow"),
            ("truely", "truly"),
            ("untill", "until"),
            ("wasnt", "wasn't"),
            ("werent", "weren't"),
            ("wierd", "weird"),
            ("wont", "won't"),
            ("writting", "writing"),
        ])
    })
}

/// Runs fast deterministic Rust-native checks (repeated consecutive words and common typos)
/// when the `general` pack is active.
pub fn run_builtin_checks(
    text: &str,
    index: &TextIndex<'_>,
    mask: &ExclusionMask,
    disabled_rules: &HashSet<String>,
) -> Vec<Diagnostic> {
    let mut diags = Vec::new();
    let check_repeated = !disabled_rules.contains("CLR-0310");
    let check_typos = !disabled_rules.contains("GRM-0101");
    let check_spell = !disabled_rules.contains("GRM-0102");

    if !check_repeated && !check_typos && !check_spell {
        return diags;
    }

    let typos = common_typos();
    let spellchecker = SpellChecker::global();
    let mut prev_word: Option<(usize, usize, &str)> = None;
    let mut word_start: Option<usize> = None;
    let mut at_sentence_start = true;

    for (idx, ch) in text.char_indices() {
        let is_word_char = ch.is_alphabetic() || ch == '\'';
        if is_word_char {
            if word_start.is_none() {
                word_start = Some(idx);
            }
        } else if let Some(start) = word_start.take() {
            let word = &text[start..idx];
            if !mask.overlaps(start, idx) {
                inspect_word(
                    text,
                    start,
                    idx,
                    word,
                    at_sentence_start,
                    &mut prev_word,
                    check_repeated,
                    check_typos,
                    check_spell,
                    typos,
                    spellchecker,
                    index,
                    &mut diags,
                );
            } else {
                prev_word = None;
            }
            if ch == '.' || ch == '!' || ch == '?' || ch == '\n' {
                at_sentence_start = true;
            } else if !ch.is_whitespace() {
                at_sentence_start = false;
            } else {
                at_sentence_start = false;
            }
            if !ch.is_whitespace() {
                prev_word = None;
            }
        } else if ch == '.' || ch == '!' || ch == '?' || ch == '\n' {
            at_sentence_start = true;
            prev_word = None;
        } else if !ch.is_whitespace() {
            prev_word = None;
        }
    }

    if let Some(start) = word_start {
        let end = text.len();
        let word = &text[start..end];
        if !mask.overlaps(start, end) {
            inspect_word(
                text,
                start,
                end,
                word,
                at_sentence_start,
                &mut prev_word,
                check_repeated,
                check_typos,
                check_spell,
                typos,
                spellchecker,
                index,
                &mut diags,
            );
        }
    }

    diags
}

#[allow(clippy::too_many_arguments)]
fn inspect_word<'a>(
    text: &'a str,
    start: usize,
    end: usize,
    word: &'a str,
    at_sentence_start: bool,
    prev_word: &mut Option<(usize, usize, &'a str)>,
    check_repeated: bool,
    check_typos: bool,
    check_spell: bool,
    typos: &HashMap<&'static str, &'static str>,
    spellchecker: &SpellChecker,
    index: &TextIndex<'_>,
    diags: &mut Vec<Diagnostic>,
) {
    let lower = word.to_ascii_lowercase();
    let mut flagged_typo = false;

    if check_typos {
        if let Some(&correction) = typos.get(lower.as_str()) {
            let fixed = preserve_leading_case(word, correction);
            diags.push(Diagnostic {
                rule_id: "GRM-0101".to_string(),
                rule_name: "common-typo".to_string(),
                pack_id: BUILTIN_PACK_ID.to_string(),
                category: Category::Grammar,
                severity: Severity::Error,
                span: index.span(start, end),
                matched_text: word.to_string(),
                message: format!("Possible typo: '{word}' → '{fixed}'."),
                replacement: Some(fixed.clone()),
                suggestions: vec![format!("Replace with '{fixed}'")],
                slm_prompt: None,
            });
            flagged_typo = true;
        }
    }

    // SymSpell edit-distance spellchecker: catches arbitrary misspellings (e.g. thans/thaks/thnaks -> thanks).
    if check_spell && !flagged_typo {
        let is_all_caps = word.len() >= 2 && word.chars().all(|c| !c.is_alphabetic() || c.is_uppercase());
        let is_mid_sentence_proper = !at_sentence_start
            && word.chars().next().is_some_and(|c| c.is_uppercase());
        let has_neighbor_ident = text[..start].ends_with(|c: char| c.is_ascii_digit() || c == '_')
            || text[end..].starts_with(|c: char| c.is_ascii_digit() || c == '_');
        if word.len() >= 3 && !is_all_caps && !is_mid_sentence_proper && !has_neighbor_ident {
            let suggestions = spellchecker.suggest(word);
            if let Some(best) = suggestions.first() {
                let fixed = preserve_leading_case(word, best);
                let alt_list: Vec<String> = suggestions
                    .iter()
                    .map(|s| preserve_leading_case(word, s))
                    .collect();
                diags.push(Diagnostic {
                    rule_id: "GRM-0102".to_string(),
                    rule_name: "spellcheck".to_string(),
                    pack_id: BUILTIN_PACK_ID.to_string(),
                    category: Category::Grammar,
                    severity: Severity::Error,
                    span: index.span(start, end),
                    matched_text: word.to_string(),
                    message: format!("Possible misspelling: '{word}' → '{fixed}'."),
                    replacement: Some(fixed),
                    suggestions: alt_list,
                    slm_prompt: None,
                });
            }
        }
    }

    if check_repeated {
        if let Some((prev_start, prev_end, prev_str)) = *prev_word {
            // Only flag when separated strictly by horizontal spaces (not newlines/punctuation).
            let between = &text[prev_end..start];
            if !between.is_empty()
                && !between.contains('\n')
                && word.len() >= 2
                && prev_str.eq_ignore_ascii_case(word)
            {
                let full_match = &text[prev_start..end];
                if lower == "very" {
                    diags.push(Diagnostic {
                        rule_id: "CLR-0310".to_string(),
                        rule_name: "repeated-intensifier".to_string(),
                        pack_id: BUILTIN_PACK_ID.to_string(),
                        category: Category::Clarity,
                        severity: Severity::Warning,
                        span: index.span(prev_start, end),
                        matched_text: full_match.to_string(),
                        message: "Intensifier repeated. One stronger word reads cleaner."
                            .to_string(),
                        replacement: Some(preserve_leading_case(prev_str, "extremely")),
                        suggestions: vec![
                            "Replace with 'extremely'".to_string(),
                            format!("Remove repeated '{word}'"),
                        ],
                        slm_prompt: None,
                    });
                } else {
                    diags.push(Diagnostic {
                        rule_id: "CLR-0310".to_string(),
                        rule_name: "repeated-word".to_string(),
                        pack_id: BUILTIN_PACK_ID.to_string(),
                        category: Category::Clarity,
                        severity: Severity::Warning,
                        span: index.span(prev_start, end),
                        matched_text: full_match.to_string(),
                        message: format!("Repeated word '{word}'."),
                        replacement: Some(prev_str.to_string()),
                        suggestions: vec![format!("Keep a single '{prev_str}'")],
                        slm_prompt: None,
                    });
                }
            }
        }
    }

    *prev_word = Some((start, end, word));
}

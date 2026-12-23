use serde::{Deserialize, Serialize};

/// Top 5 supported languages for offline detection and rule-pack routing.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Language {
    #[default]
    En,
    Es,
    Zh,
    Hi,
    Fr,
}

impl Language {
    pub const ALL: &'static [Language] = &[
        Language::En,
        Language::Es,
        Language::Zh,
        Language::Hi,
        Language::Fr,
    ];

    pub fn code(self) -> &'static str {
        match self {
            Language::En => "en",
            Language::Es => "es",
            Language::Zh => "zh",
            Language::Hi => "hi",
            Language::Fr => "fr",
        }
    }

    pub fn display_name(self) -> &'static str {
        match self {
            Language::En => "English",
            Language::Es => "Spanish",
            Language::Zh => "Mandarin Chinese",
            Language::Hi => "Hindi",
            Language::Fr => "French",
        }
    }

    pub fn default_pack_id(self) -> &'static str {
        match self {
            Language::En => "general",
            Language::Es => "es-general",
            Language::Zh => "zh-general",
            Language::Hi => "hi-general",
            Language::Fr => "fr-general",
        }
    }

    /// Parses BCP-47 tags like `"en"`, `"en-US"`, `"es_MX"`, `"zh-CN"`, `"hi-IN"`, `"fr-FR"`.
    pub fn from_code(raw: &str) -> Option<Self> {
        let lower = raw.trim().to_ascii_lowercase();
        let primary = lower
            .split(|c| c == '-' || c == '_')
            .next()
            .unwrap_or("");
        match primary {
            "en" | "english" => Some(Language::En),
            "es" | "spanish" | "español" => Some(Language::Es),
            "zh" | "chinese" | "cmn" => Some(Language::Zh),
            "hi" | "hindi" => Some(Language::Hi),
            "fr" | "french" | "français" => Some(Language::Fr),
            _ => None,
        }
    }
}

/// Fast, zero-dependency offline language detector supporting `en`, `es`, `zh`, `hi`, and `fr`.
pub fn detect_language(text: &str) -> Language {
    let mut devanagari = 0usize;
    let mut cjk = 0usize;
    let mut latin = 0usize;
    let mut es_marks = 0usize;
    let mut fr_marks = 0usize;

    for ch in text.chars() {
        match ch {
            '\u{0900}'..='\u{097F}' => devanagari += 1,
            '\u{3400}'..='\u{4DBF}'
            | '\u{4E00}'..='\u{9FFF}'
            | '\u{F900}'..='\u{FAFF}'
            | '\u{3000}'..='\u{303F}' => cjk += 1,
            'ñ' | 'Ñ' | '¿' | '¡' => {
                es_marks += 3;
                latin += 1;
            }
            'ç' | 'Ç' | 'œ' | 'Œ' | 'ê' | 'Ê' | 'ë' | 'Ë' | 'à' | 'À' | 'â' | 'Â' | 'ù' | 'Ù'
            | 'û' | 'Û' | '«' | '»' => {
                fr_marks += 2;
                latin += 1;
            }
            'á' | 'Á' | 'é' | 'É' | 'í' | 'Í' | 'ó' | 'Ó' | 'ú' | 'Ú' | 'ü' | 'Ü' => {
                // Acute accents appear in both Spanish and French; slight bias via stopwords below.
                latin += 1;
            }
            c if c.is_ascii_alphabetic() => latin += 1,
            _ => {}
        }
    }

    // Script-dominant checks first (zero ambiguity for Devanagari / CJK).
    if devanagari > 0 && devanagari * 2 >= latin && devanagari >= cjk {
        return Language::Hi;
    }
    if cjk > 0 && cjk * 2 >= latin && cjk > devanagari {
        return Language::Zh;
    }

    let mut es_score = es_marks;
    let mut fr_score = fr_marks;

    const ES_STOPWORDS: &[&str] = &[
        "el", "la", "los", "las", "un", "una", "que", "por", "para", "con", "pero", "muy", "está",
        "están", "tengo", "puede", "hola", "gracias", "más", "también", "sobre", "había", "habia",
    ];
    const FR_STOPWORDS: &[&str] = &[
        "le", "les", "des", "une", "est", "sont", "pour", "avec", "dans", "très", "tres", "mais",
        "nous", "vous", "bonjour", "merci", "pas", "être", "etre", "cette", "plus", "sur",
    ];

    for token in text.split(|c: char| !c.is_alphabetic()) {
        if token.is_empty() {
            continue;
        }
        let lower = token.to_lowercase();
        if ES_STOPWORDS.contains(&lower.as_str()) {
            es_score += 2;
        }
        if FR_STOPWORDS.contains(&lower.as_str()) {
            fr_score += 2;
        }
    }

    if es_score >= 2 && es_score > fr_score {
        Language::Es
    } else if fr_score >= 2 && fr_score > es_score {
        Language::Fr
    } else {
        Language::En
    }
}

/// Script-aware word/token counter for Latin, Devanagari, and CJK text.
/// Whitespace-separated non-CJK words count as 1 each; each CJK ideograph counts as 1 token.
pub fn count_words_multilingual(text: &str) -> usize {
    let mut count = 0usize;
    let mut in_word = false;

    for ch in text.chars() {
        if is_cjk_ideograph(ch) {
            if in_word {
                count += 1;
                in_word = false;
            }
            count += 1;
        } else if ch.is_alphanumeric() || is_devanagari_letter_or_mark(ch) || ch == '\'' || ch == '’' {
            in_word = true;
        } else if in_word {
            count += 1;
            in_word = false;
        }
    }
    if in_word {
        count += 1;
    }
    count
}

#[inline]
fn is_cjk_ideograph(ch: char) -> bool {
    matches!(
        ch,
        '\u{3400}'..='\u{4DBF}' | '\u{4E00}'..='\u{9FFF}' | '\u{F900}'..='\u{FAFF}'
    )
}

#[inline]
fn is_devanagari_letter_or_mark(ch: char) -> bool {
    matches!(ch, '\u{0900}'..='\u{0963}' | '\u{0966}'..='\u{097F}')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn detects_top_five_languages() {
        assert_eq!(detect_language("Please review the launch roadmap on Thursday."), Language::En);
        assert_eq!(detect_language("Hola, gracias por enviar el plan para mañana."), Language::Es);
        assert_eq!(detect_language("非常非常感谢你发送这个计划，请确认时间。"), Language::Zh);
        assert_eq!(detect_language("कृपया इस योजना की समीक्षा करें और हमें बताएं।"), Language::Hi);
        assert_eq!(detect_language("Bonjour, merci pour votre message très utile."), Language::Fr);
    }

    #[test]
    fn counts_words_across_scripts() {
        assert_eq!(count_words_multilingual("hello world!"), 2);
        assert_eq!(count_words_multilingual("你好世界"), 4);
        assert_eq!(count_words_multilingual("API 文档很有用"), 6); // API + 5 CJK chars
        assert_eq!(count_words_multilingual("यह एक परीक्षण है।"), 4);
        assert_eq!(count_words_multilingual("C'est très bien."), 3);
    }

    #[test]
    fn parses_bcp47_codes() {
        assert_eq!(Language::from_code("en-US"), Some(Language::En));
        assert_eq!(Language::from_code("es_MX"), Some(Language::Es));
        assert_eq!(Language::from_code("zh-CN"), Some(Language::Zh));
        assert_eq!(Language::from_code("hi-IN"), Some(Language::Hi));
        assert_eq!(Language::from_code("fr-CA"), Some(Language::Fr));
        assert_eq!(Language::from_code("xx-YY"), None);
    }
}

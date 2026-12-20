use crate::error::Result;
use std::collections::HashSet;
use std::path::Path;

/// Case-insensitive personal dictionary / ignored-terms list.
#[derive(Debug, Clone, Default)]
pub struct Dictionary {
    words: HashSet<String>,
}

impl Dictionary {
    pub fn new() -> Self {
        Self::default()
    }

    /// Loads words from a newline-delimited file (`#` comments ignored).
    /// Returns an empty dictionary if the file does not exist yet.
    pub fn load_or_empty(path: &Path) -> Result<Self> {
        if !path.exists() {
            return Ok(Self::new());
        }
        let raw = std::fs::read_to_string(path)?;
        let mut dict = Self::new();
        for line in raw.lines() {
            let trimmed = line.trim();
            if !trimmed.is_empty() && !trimmed.starts_with('#') {
                dict.add(trimmed);
            }
        }
        Ok(dict)
    }

    /// Persists the dictionary sorted alphabetically to `path`.
    pub fn save(&self, path: &Path) -> Result<()> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let mut sorted: Vec<&str> = self.words.iter().map(String::as_str).collect();
        sorted.sort_unstable();
        let mut content = String::from("# What'sTheWord custom dictionary (one entry per line)\n");
        for word in sorted {
            content.push_str(word);
            content.push('\n');
        }
        std::fs::write(path, content)?;
        Ok(())
    }

    pub fn add(&mut self, word: &str) -> bool {
        let normalized = word.trim().to_ascii_lowercase();
        if normalized.is_empty() {
            return false;
        }
        self.words.insert(normalized)
    }

    pub fn remove(&mut self, word: &str) -> bool {
        self.words.remove(&word.trim().to_ascii_lowercase())
    }

    pub fn contains(&self, word: &str) -> bool {
        self.words.contains(&word.trim().to_ascii_lowercase())
    }

    pub fn list(&self) -> Vec<String> {
        let mut out: Vec<String> = self.words.iter().cloned().collect();
        out.sort_unstable();
        out
    }
}

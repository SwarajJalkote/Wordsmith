use crate::error::Result;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AppPrivacyMode {
    Active,
    Paused,
    ShieldedPaused,
    HardBlocked,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AppRoutingDecision {
    pub bundle_id: String,
    pub mode: AppPrivacyMode,
    pub packs: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct OverlayConfig {
    #[serde(default = "default_debounce_ms")]
    pub debounce_ms: u64,
    #[serde(default = "default_true")]
    pub show_floating_pill: bool,
    #[serde(default = "default_accept_shortcut")]
    pub accept_fix_shortcut: String,
    #[serde(default = "default_rewrite_shortcut")]
    pub rewrite_with_slm_shortcut: String,
}

impl Default for OverlayConfig {
    fn default() -> Self {
        Self {
            debounce_ms: default_debounce_ms(),
            show_floating_pill: true,
            accept_fix_shortcut: default_accept_shortcut(),
            rewrite_with_slm_shortcut: default_rewrite_shortcut(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct PrivacyConfig {
    #[serde(default = "default_hard_blocked")]
    pub hard_blocked_bundle_ids: Vec<String>,
    #[serde(default = "default_shielded")]
    pub shielded_bundle_ids: Vec<String>,
    #[serde(default)]
    pub ignored_bundle_ids: Vec<String>,
    #[serde(default)]
    pub enabled_shielded_bundle_ids: Vec<String>,
}

impl Default for PrivacyConfig {
    fn default() -> Self {
        Self {
            hard_blocked_bundle_ids: default_hard_blocked(),
            shielded_bundle_ids: default_shielded(),
            ignored_bundle_ids: Vec::new(),
            enabled_shielded_bundle_ids: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct RoutingConfig {
    #[serde(default = "default_packs")]
    pub default_packs: Vec<String>,
    #[serde(default = "default_app_routes")]
    pub apps: BTreeMap<String, Vec<String>>,
}

impl Default for RoutingConfig {
    fn default() -> Self {
        Self {
            default_packs: default_packs(),
            apps: default_app_routes(),
        }
    }
}

#[derive(Debug, Clone, Copy, Default, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum EngineMode {
    #[default]
    DeterministicOnly,
    HybridLocalAi,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, Default)]
pub struct SlmConfig {
    #[serde(default)]
    pub mode: EngineMode,
    #[serde(default)]
    pub active_model_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, Default)]
pub struct MacosConfig {
    #[serde(default)]
    pub master_enabled: Option<bool>,
    /// Optional manual language override (`"en"`, `"es"`, `"zh"`, `"hi"`, `"fr"`).
    /// When `None`, `Engine::lint_auto_language` auto-detects the buffer language offline.
    #[serde(default)]
    pub language: Option<String>,
    #[serde(default)]
    pub overlay: OverlayConfig,
    #[serde(default)]
    pub privacy: PrivacyConfig,
    #[serde(default)]
    pub routing: RoutingConfig,
    #[serde(default)]
    pub slm: SlmConfig,
    #[serde(default)]
    pub disabled_packs: Vec<String>,
    #[serde(default)]
    pub disabled_rules: Vec<String>,
}

impl MacosConfig {
    pub fn default_config_dir() -> Option<PathBuf> {
        std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".config/wordsmith"))
    }

    /// Returns the default Windows configuration directory (`%APPDATA%\Wordsmith`).
    pub fn default_windows_config_dir() -> Option<PathBuf> {
        std::env::var_os("APPDATA").map(|dir| PathBuf::from(dir).join("Wordsmith"))
    }

    /// Returns default privacy tiers, shortcuts, and process routing tailored for Windows 11.
    /// Shares the same serialized TOML schema (`windows.toml`) as `macos.toml`.
    pub fn windows_default() -> Self {
        Self {
            master_enabled: Some(true),
            language: None,
            overlay: OverlayConfig {
                debounce_ms: default_debounce_ms(),
                show_floating_pill: true,
                accept_fix_shortcut: "Ctrl+Space".to_string(),
                rewrite_with_slm_shortcut: "Ctrl+Shift+K".to_string(),
            },
            privacy: PrivacyConfig {
                hard_blocked_bundle_ids: default_windows_hard_blocked(),
                shielded_bundle_ids: default_windows_shielded(),
                ignored_bundle_ids: Vec::new(),
                enabled_shielded_bundle_ids: Vec::new(),
            },
            routing: RoutingConfig {
                default_packs: default_packs(),
                apps: default_windows_app_routes(),
            },
            slm: SlmConfig::default(),
            disabled_packs: Vec::new(),
            disabled_rules: Vec::new(),
        }
    }

    pub fn linux_default() -> Self {
        Self {
            master_enabled: Some(true),
            language: None,
            overlay: OverlayConfig {
                debounce_ms: default_debounce_ms(),
                show_floating_pill: true,
                accept_fix_shortcut: "Ctrl+Space".to_string(),
                rewrite_with_slm_shortcut: "Ctrl+Shift+K".to_string(),
            },
            privacy: PrivacyConfig {
                hard_blocked_bundle_ids: default_linux_hard_blocked(),
                shielded_bundle_ids: default_linux_shielded(),
                ignored_bundle_ids: Vec::new(),
                enabled_shielded_bundle_ids: Vec::new(),
            },
            routing: RoutingConfig {
                default_packs: default_packs(),
                apps: default_linux_app_routes(),
            },
            slm: SlmConfig::default(),
            disabled_packs: Vec::new(),
            disabled_rules: Vec::new(),
        }
    }

    pub fn load_or_default(path: &Path) -> Result<Self> {
        if !path.exists() {
            return Ok(Self::default());
        }
        let raw = std::fs::read_to_string(path)?;
        Ok(toml::from_str(&raw)?)
    }

    pub fn save(&self, path: &Path) -> Result<()> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let content = toml::to_string_pretty(self)?;
        std::fs::write(path, content)?;
        Ok(())
    }

    /// Resolves privacy status and ordered rule pack IDs for a frontmost macOS bundle ID.
    pub fn resolve_for_app(&self, bundle_id: &str) -> AppRoutingDecision {
        if self
            .privacy
            .hard_blocked_bundle_ids
            .iter()
            .any(|b| b.eq_ignore_ascii_case(bundle_id))
        {
            return AppRoutingDecision {
                bundle_id: bundle_id.to_string(),
                mode: AppPrivacyMode::HardBlocked,
                packs: Vec::new(),
            };
        }

        let is_shielded = self
            .privacy
            .shielded_bundle_ids
            .iter()
            .any(|b| b.eq_ignore_ascii_case(bundle_id));
        let shielded_opted_in = self
            .privacy
            .enabled_shielded_bundle_ids
            .iter()
            .any(|b| b.eq_ignore_ascii_case(bundle_id));

        if is_shielded && !shielded_opted_in {
            return AppRoutingDecision {
                bundle_id: bundle_id.to_string(),
                mode: AppPrivacyMode::ShieldedPaused,
                packs: Vec::new(),
            };
        }

        if self
            .privacy
            .ignored_bundle_ids
            .iter()
            .any(|b| b.eq_ignore_ascii_case(bundle_id))
        {
            return AppRoutingDecision {
                bundle_id: bundle_id.to_string(),
                mode: AppPrivacyMode::Paused,
                packs: Vec::new(),
            };
        }

        let mut packs = self
            .routing
            .apps
            .get(bundle_id)
            .cloned()
            .unwrap_or_else(|| self.routing.default_packs.clone());

        // Deduplicate while preserving order.
        let mut seen = HashSet::new();
        packs.retain(|id| seen.insert(id.clone()));

        AppRoutingDecision {
            bundle_id: bundle_id.to_string(),
            mode: AppPrivacyMode::Active,
            packs,
        }
    }
}

fn default_debounce_ms() -> u64 {
    250
}

fn default_true() -> bool {
    true
}

fn default_accept_shortcut() -> String {
    "Ctrl+Space".to_string()
}

fn default_rewrite_shortcut() -> String {
    "Cmd+Shift+K".to_string()
}

fn default_hard_blocked() -> Vec<String> {
    vec![
        "com.1password.1password".into(),
        "com.agilebits.onepassword7".into(),
        "com.bitwarden.desktop".into(),
        "com.apple.keychainaccess".into(),
        "org.keepassxc.keepassxc".into(),
    ]
}

fn default_shielded() -> Vec<String> {
    vec![
        "com.apple.Terminal".into(),
        "com.googlecode.iterm2".into(),
        "dev.warp.Warp-Stable".into(),
        "com.mitchellh.ghostty".into(),
    ]
}

fn default_packs() -> Vec<String> {
    vec!["general".into()]
}

fn default_app_routes() -> BTreeMap<String, Vec<String>> {
    BTreeMap::from([
        (
            "com.tinyspeck.slackmacgap".into(),
            vec!["general".into(), "chat-and-prompts".into()],
        ),
        (
            "com.apple.MobileSMS".into(),
            vec!["general".into(), "chat-and-prompts".into()],
        ),
        (
            "com.apple.mail".into(),
            vec!["general".into(), "professional-email".into()],
        ),
        (
            "md.obsidian".into(),
            vec!["general".into(), "tech-docs".into()],
        ),
        (
            "com.openai.chat".into(),
            vec!["general".into(), "prompt-optimizer".into()],
        ),
        (
            "com.anthropic.claudefordesktop".into(),
            vec!["general".into(), "prompt-optimizer".into()],
        ),
        (
            "com.microsoft.Word".into(),
            vec!["general".into(), "legal".into()],
        ),
    ])
}

fn default_linux_hard_blocked() -> Vec<String> {
    vec![
        "1password".to_string(),
        "bitwarden".to_string(),
        "keepassxc".to_string(),
        "org.keepassxc.KeePassXC".to_string(),
        "org.gnome.seahorse".to_string(),
    ]
}

fn default_linux_shielded() -> Vec<String> {
    vec![
        "gnome-terminal".to_string(),
        "org.gnome.Terminal".to_string(),
        "konsole".to_string(),
        "alacritty".to_string(),
        "kitty".to_string(),
        "wezterm".to_string(),
        "foot".to_string(),
        "xterm".to_string(),
    ]
}

fn default_linux_app_routes() -> BTreeMap<String, Vec<String>> {
    let mut map = BTreeMap::new();
    map.insert(
        "slack".to_string(),
        vec!["general".to_string(), "chat-and-prompts".to_string()],
    );
    map.insert(
        "discord".to_string(),
        vec!["general".to_string(), "chat-and-prompts".to_string()],
    );
    map.insert(
        "thunderbird".to_string(),
        vec!["general".to_string(), "professional-email".to_string()],
    );
    map.insert(
        "obsidian".to_string(),
        vec!["general".to_string(), "tech-docs".to_string()],
    );
    map.insert(
        "code".to_string(),
        vec!["general".to_string(), "tech-docs".to_string()],
    );
    map
}

fn default_windows_hard_blocked() -> Vec<String> {
    vec![
        "1Password.exe".into(),
        "Bitwarden.exe".into(),
        "KeePassXC.exe".into(),
        "KeePass.exe".into(),
        "CredentialUIBroker.exe".into(),
    ]
}

fn default_windows_shielded() -> Vec<String> {
    vec![
        "WindowsTerminal.exe".into(),
        "wt.exe".into(),
        "powershell.exe".into(),
        "pwsh.exe".into(),
        "cmd.exe".into(),
        "conhost.exe".into(),
    ]
}

fn default_windows_app_routes() -> BTreeMap<String, Vec<String>> {
    BTreeMap::from([
        (
            "slack.exe".into(),
            vec!["general".into(), "chat-and-prompts".into()],
        ),
        (
            "ms-teams.exe".into(),
            vec!["general".into(), "chat-and-prompts".into()],
        ),
        (
            "outlook.exe".into(),
            vec!["general".into(), "professional-email".into()],
        ),
        (
            "olk.exe".into(),
            vec!["general".into(), "professional-email".into()],
        ),
        (
            "Obsidian.exe".into(),
            vec!["general".into(), "tech-docs".into()],
        ),
        (
            "ChatGPT.exe".into(),
            vec!["general".into(), "prompt-optimizer".into()],
        ),
        (
            "Claude.exe".into(),
            vec!["general".into(), "prompt-optimizer".into()],
        ),
        (
            "WINWORD.EXE".into(),
            vec!["general".into(), "legal".into()],
        ),
    ])
}

use crate::provider::ByokProvider;
use std::collections::HashMap;
use std::sync::Mutex;

/// Service name used by macOS Keychain (`security`) and Windows Credential Manager.
pub const CREDENTIAL_SERVICE_NAME: &str = "com.wordsmith.byok";

/// Returns the deterministic credential account name for a provider.
/// API keys are NEVER written to `macos.toml`, `windows.toml`, or `stats.json`.
pub fn credential_account_name(provider: ByokProvider) -> String {
    format!("api-key:{}", provider.as_str())
}

/// Abstract OS credential store (macOS Keychain / Windows Credential Manager / env / memory).
pub trait SecretStore: Send + Sync {
    fn get_key(&self, provider: ByokProvider) -> Option<String>;
    fn set_key(&self, provider: ByokProvider, key: String);
    fn delete_key(&self, provider: ByokProvider);
}

/// Safe in-memory secret store used by unit tests and ephemeral sandbox sessions.
#[derive(Default)]
pub struct InMemorySecretStore {
    keys: Mutex<HashMap<ByokProvider, String>>,
}

impl InMemorySecretStore {
    pub fn new() -> Self {
        Self::default()
    }
}

impl SecretStore for InMemorySecretStore {
    fn get_key(&self, provider: ByokProvider) -> Option<String> {
        self.keys.lock().ok()?.get(&provider).cloned()
    }

    fn set_key(&self, provider: ByokProvider, key: String) {
        if let Ok(mut map) = self.keys.lock() {
            map.insert(provider, key);
        }
    }

    fn delete_key(&self, provider: ByokProvider) {
        if let Ok(mut map) = self.keys.lock() {
            map.remove(&provider);
        }
    }
}

/// Read-only environment variable secret store (no disk writes).
pub struct EnvSecretStore;

impl EnvSecretStore {
    pub fn env_var_for(provider: ByokProvider) -> &'static str {
        match provider {
            ByokProvider::GeminiFlashLite => "WTW_GEMINI_API_KEY",
            ByokProvider::OpenAiMini => "WTW_OPENAI_API_KEY",
            ByokProvider::ClaudeHaiku => "WTW_ANTHROPIC_API_KEY",
            ByokProvider::Groq => "WTW_GROQ_API_KEY",
            ByokProvider::OpenAiCompatible => "WTW_CUSTOM_AI_API_KEY",
        }
    }
}

impl SecretStore for EnvSecretStore {
    fn get_key(&self, provider: ByokProvider) -> Option<String> {
        std::env::var(Self::env_var_for(provider))
            .ok()
            .filter(|v| !v.trim().is_empty())
    }

    fn set_key(&self, _provider: ByokProvider, _key: String) {
        // Intentionally read-only: secrets must be managed via OS Keychain / env.
    }

    fn delete_key(&self, _provider: ByokProvider) {}
}

/// OS Keychain / Credential Manager secret store (zero external crates).
/// - macOS: delegates to `/usr/bin/security` generic passwords under `CREDENTIAL_SERVICE_NAME`.
/// - Windows: Credential Manager integration hook (`cmdkey` / DPAPI vault; read/write pending Windows CI).
/// - Other OSes: safe no-op returning `None` (never falls back to plaintext disk storage).
pub struct OsKeychainSecretStore;

impl OsKeychainSecretStore {
    pub fn new() -> Self {
        Self
    }
}

impl Default for OsKeychainSecretStore {
    fn default() -> Self {
        Self::new()
    }
}

impl SecretStore for OsKeychainSecretStore {
    fn get_key(&self, provider: ByokProvider) -> Option<String> {
        #[cfg(target_os = "macos")]
        {
            let account = credential_account_name(provider);
            let out = std::process::Command::new("/usr/bin/security")
                .args([
                    "find-generic-password",
                    "-s",
                    CREDENTIAL_SERVICE_NAME,
                    "-a",
                    &account,
                    "-w",
                ])
                .output()
                .ok()?;
            if !out.status.success() {
                return None;
            }
            let val = String::from_utf8(out.stdout).ok()?.trim().to_string();
            return (!val.is_empty()).then_some(val);
        }
        #[cfg(not(target_os = "macos"))]
        {
            let _ = provider;
            None
        }
    }

    fn set_key(&self, provider: ByokProvider, key: String) {
        #[cfg(target_os = "macos")]
        {
            let account = credential_account_name(provider);
            let _ = std::process::Command::new("/usr/bin/security")
                .args([
                    "add-generic-password",
                    "-U",
                    "-s",
                    CREDENTIAL_SERVICE_NAME,
                    "-a",
                    &account,
                    "-w",
                    key.trim(),
                ])
                .status();
        }
        #[cfg(not(target_os = "macos"))]
        {
            let _ = (provider, key);
        }
    }

    fn delete_key(&self, provider: ByokProvider) {
        #[cfg(target_os = "macos")]
        {
            let account = credential_account_name(provider);
            let _ = std::process::Command::new("/usr/bin/security")
                .args([
                    "delete-generic-password",
                    "-s",
                    CREDENTIAL_SERVICE_NAME,
                    "-a",
                    &account,
                ])
                .status();
        }
        #[cfg(not(target_os = "macos"))]
        {
            let _ = provider;
        }
    }
}

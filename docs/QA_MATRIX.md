# Wordsmith — Cross-App QA Matrix & Privacy Verification (`T7.1`)

| Host App | Bundle ID | Expected Tier | Primary Input Path | Fallback Path | Automated Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Apple Notes | `com.apple.Notes` | Active (`general`) | `AXUIElementSetAttributeValue` | — | Manual QA |
| Apple Mail | `com.apple.mail` | Active (`general`, `professional-email`) | `AXUIElementSetAttributeValue` | — | Manual QA |
| TextEdit | `com.apple.TextEdit` | Active (`general`) | `AXUIElementSetAttributeValue` | — | Manual QA |
| Slack | `com.tinyspeck.slackmacgap` | Active (`general`, `chat-and-prompts`) | `AXUIElementSetAttributeValue` | Clipboard-preserving paste | `core_tests`, `Phase3DaemonTests` |
| Messages | `com.apple.MobileSMS` | Active (`general`, `chat-and-prompts`) | `AXUIElementSetAttributeValue` | — | Manual QA |
| Obsidian | `md.obsidian` | Active (`general`, `tech-docs`) | `AXUIElementSetAttributeValue` | Clipboard-preserving paste | `core_tests`, `Phase4SettingsTests` |
| ChatGPT | `com.openai.chat` | Active (`general`, `prompt-optimizer`) | — | Clipboard-preserving paste | Manual QA |
| Claude Desktop | `com.anthropic.claudefordesktop` | Active (`general`, `prompt-optimizer`) | — | Clipboard-preserving paste | Manual QA |
| 1Password | `com.1password.1password` | **Hard-Blocked** | **Never read / Never write** | Disabled | `core_tests`, `ffi_tests`, `Phase3DaemonTests`, `test-ffi-swift.sh` |
| Bitwarden | `com.bitwarden.desktop` | **Hard-Blocked** | **Never read / Never write** | Disabled | `core_tests` |
| Terminal / iTerm2 | `com.apple.Terminal` / `com.googlecode.iterm2` | **Shielded (Paused)** | Disabled unless opted in | Disabled | `core_tests`, `Phase3DaemonTests`, `Phase4SettingsTests` |
| Any `AXSecureTextField` | *(any app)* | **Auto-Paused** | **Never read / Never write** | Disabled | `Phase3DaemonTests` |

## Zero-Network Invariant
- `wtw-core`, `wtw-ffi`, `wtw-cli`, `wtw-lsp`, `wtw-wasm`, and the macOS checker perform **zero outbound network requests**.
- `TelemetrySnapshot.bytes_sent` is enforced as `0` across Rust, FFI, and Swift tests.

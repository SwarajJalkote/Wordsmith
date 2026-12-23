# Wordsmith — Windows 11 QA & Privacy Matrix

> Companion to [QA_MATRIX.md](QA_MATRIX.md) (macOS). Run on a physical or VM Windows 11 (23H2+) host after `windows-latest` CI builds `wtw_ffi.dll` and `Wordsmith.App`.

## Privacy & Security Guardrails (Must Pass 100%)

| Check | Target | Expected Behavior | Status |
| :--- | :--- | :--- | :--- |
| UIA `IsPassword` auto-pause | Edge / Chrome `<input type="password">`, Windows login / UAC prompts | `ProcessPrivacyGuard.Evaluate` returns `HardBlocked`; `TryReadFocusedText` is **never** called | Automated unit test ready; manual check pending |
| Hard-blocked processes | `1Password.exe`, `Bitwarden.exe`, `KeePassXC.exe`, `KeePass.exe`, `CredentialUIBroker.exe` | Zero text read; no overlay shown | Unit tests ready (`wtw-core` + xUnit) |
| Shielded terminals (default off) | `WindowsTerminal.exe`, `wt.exe`, `powershell.exe`, `pwsh.exe`, `cmd.exe`, `conhost.exe` | `ShieldedPaused` until explicit opt-in | Unit tests ready |
| Zero outbound network | Process Monitor / Windows Firewall / Wireshark | `0 bytes` sent externally during linting, settings, and tray idle | Manual check pending |

## Cross-App Editing & Replacement

| App | Process | Expected Rule Packs | Replacement Path | Status |
| :--- | :--- | :--- | :--- | :--- |
| Notepad | `notepad.exe` | `general` | `ValuePattern.SetValue` | Pending Windows 11 run |
| Outlook (Classic / New) | `outlook.exe`, `olk.exe` | `general`, `professional-email` | `ValuePattern` or `SendInput` fallback | Pending Windows 11 run |
| Microsoft Word | `WINWORD.EXE` | `general`, `legal` | `ValuePattern` / clipboard-preserving `SendInput` | Pending Windows 11 run |
| Slack | `slack.exe` | `general`, `chat-and-prompts` | `SendInput` fallback (preserves clipboard) | Pending Windows 11 run |
| Microsoft Teams | `ms-teams.exe` | `general`, `chat-and-prompts` | `SendInput` fallback (preserves clipboard) | Pending Windows 11 run |
| Obsidian | `Obsidian.exe` | `general`, `tech-docs` | `SendInput` fallback | Pending Windows 11 run |
| ChatGPT / Claude Desktop | `ChatGPT.exe`, `Claude.exe` | `general`, `prompt-optimizer` | `SendInput` fallback | Pending Windows 11 run |

## Overlay & UX Verification

- [ ] Overlay applies `WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST` (clicking **Accept** never steals focus from target editor).
- [ ] Stale-text guard aborts cleanly if user keeps typing before accepting a suggestion.
- [ ] Previous clipboard text is restored verbatim after every `SendInput` fallback paste.
- [ ] DPI scaling verified at `100%`, `125%`, `150%`, and `200%`.
- [ ] Local AI Engine detects `CUDA` / `Vulkan` / `CPU` accurately with zero outbound calls.

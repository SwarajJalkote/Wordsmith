# What'sTheWord

> **A zero-telemetry, sub-10ms local writing linter with a native macOS system-wide overlay.**

[![License: MIT OR Apache-2.0](https://img.shields.io/badge/license-MIT%20%2F%20Apache--2.0-blue.svg)](#license)
[![Platform: macOS](https://img.shields.io/badge/platform-macOS%20(Apple%20Silicon%20%2F%20Intel)-lightgrey.svg)](#)
[![Core: Rust](https://img.shields.io/badge/core-Rust-orange.svg)](#tech-stack)
[![Privacy: 100% Local](https://img.shields.io/badge/privacy-100%25%20local-green.svg)](#privacy-guardrails)

**What'sTheWord** (`whats_the_word`) is an open-source, local-first alternative to cloud writing assistants like Grammarly Desktop. It runs directly on your machine across *any* macOS application—Docs, Slack, iMessage, Mail, browsers, and AI chat prompts—combining deterministic Rust-based grammar/style linting with optional, on-device Small Language Models (SLMs).

No subscriptions. No cloud keystroke logging. No Electron bloat.


<img width="1440" height="1024" alt="image" src="https://github.com/user-attachments/assets/a8d2c48c-c2f6-48b0-aae7-893dcf31c7a2" />

---

## Why What'sTheWord?

- **100% Local & Private:** Your text never leaves your device. The core daemon compiles with zero outbound network permissions.
- **Sub-10ms Latency:** Powered by a Rust deterministic engine, linting runs on every typing pause without lag.
- **System-Wide macOS Overlay:** Works natively across macOS apps, browsers, and Electron apps without stealing cursor focus.
- **Domain-Specific Rule Packs:** Automatically switches writing rules based on the app you are using (e.g., concise clarity in Slack/iMessage, technical style in Obsidian, formal tone in Mail).
- **Optional On-Device AI:** Trigger a local, Metal-accelerated SLM (`llama.cpp`) on demand to tighten prompts, shift tone, or rewrite clunky sentences offline.

---

## Architecture Overview

What'sTheWord separates its cross-platform Rust linting core from a lightweight, native macOS Accessibility & Overlay daemon:

1. **Tier 1 — Deterministic Engine (Rust → Native + WASM):**
   Tokenizes text and executes fast AST, regex, and dictionary checks (spelling, passive voice, weak verbs, jargon, and domain style guides) in `<5ms`.
2. **Tier 2 — Semantic Engine (Optional Local SLM):**
   Runs quantized 4-bit models (e.g., Qwen-2.5-1.5B / Phi-4-mini) on Apple Silicon via Metal (`llama.cpp`) when you invoke an on-demand rewrite shortcut.
3. **Tier 3 — Native macOS Overlay Daemon (Swift + AppKit):**
   - **Zero-Keylogger Observation:** Uses macOS Accessibility APIs (`AXUIElement` & `AXObserver`) to read the focused text field after a short typing debounce (~250ms).
   - **Non-Focus-Stealing UI:** Renders a floating status pill and suggestion popover via a native `NSPanel` (`.nonactivatingPanel`, `.floating`) so clicking fixes never interrupts your typing.
   - **Reliable Text Replacement:** Uses direct Accessibility range replacement (`kAXSelectedTextRangeAttribute`), with an atomic clipboard-preserving fallback for Electron and Chromium web apps.
   - **App-Aware Routing:** Reads the frontmost application's bundle ID to automatically activate the right domain rule packs.

### Privacy Guardrails
- Automatically pauses whenever the focused field is a password input (`AXSecureTextField`).
- Built-in app blocklist (e.g., Terminal, iTerm2, 1Password, Bitwarden).
- Zero telemetry, zero analytics, and zero cloud dependencies.

---

## Tech Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Core Engine** | Rust | Sub-10ms linting, memory safety, single core for native + CLI + WASM. |
| **Rust ↔ Swift Bridge** | `UniFFI` | Safe, auto-generated Swift bindings for the Rust engine. |
| **macOS Overlay App** | Swift + AppKit + SwiftUI | Native Accessibility integration, non-activating `NSPanel`, ~25MB RAM footprint. |
| **Rule Packs** | TOML | Human-readable, community-contributable domain style guides. |
| **Local AI Runtime** | `llama-cpp-2` (Metal) | Fast, offline sentence rewrites on Apple Silicon. |
| **Editor Integration** | `tower-lsp` (Rust) | Language Server Protocol support for VS Code, Neovim, Zed, and Helix. |

---

## Repository Structure

```text
whats_the_word/
├── Cargo.toml                 # Rust workspace definition
├── README.md
├── crates/
│   ├── wtw-core/              # Tokenizer, AST, rule runner, diff engine
│   ├── wtw-ffi/               # UniFFI bridge exporting Swift/C bindings
│   ├── wtw-lsp/               # Language Server Protocol binary
│   ├── wtw-cli/               # CLI for terminal & CI/CD linting
│   ├── wtw-wasm/              # WebAssembly bindings for browser/web
│   └── wtw-slm/               # Optional local LLM bridge (llama.cpp + Metal)
├── apps/
│   └── macos/                 # Native macOS Menu Bar & Overlay App (Swift)
│       ├── Accessibility/     # AXObserver, focus tracking, text read/replace
│       ├── Overlay/           # Non-activating NSPanel pill, popover, underlines
│       ├── ContextRouter/     # Bundle ID -> rule pack mapping & blocklist
│       └── App/               # Menu bar UI, onboarding permissions, settings
├── packs/                     # Community-maintained domain rule packs
│   ├── general/               # Typos, grammar, repetition (always-on base)
│   ├── chat-and-prompts/      # Clarity & conciseness for Slack, iMessage, AI prompts
│   ├── tech-docs/             # Developer documentation style guide
│   ├── academic/              # Weasel words, hedging, citation checks
│   └── legal/                 # Ambiguous phrasing, defined-term checks
└── extensions/
    ├── vscode/                # Thin VS Code client wrapping wtw-lsp
    └── browser/               # Optional Chrome/Safari DOM-underline helper
```

---

## Configuration & Examples

### 1. macOS App-Aware Routing (`~/.config/whats_the_word/macos.toml`)

```toml
[overlay]
debounce_ms = 250
show_floating_pill = true
accept_fix_shortcut = "Ctrl+Space"
rewrite_with_slm_shortcut = "Cmd+Shift+K"

[privacy]
# Automatically paused on AXSecureTextField regardless of this list
ignored_bundle_ids = [
    "com.apple.Terminal",
    "com.googlecode.iterm2",
    "com.1password.1password",
    "com.bitwarden.desktop"
]

[routing]
default_packs = ["general"]

[routing.apps]
"com.tinyspeck.slackmacgap" = ["general", "chat-and-prompts"]
"com.apple.MobileSMS"       = ["general", "chat-and-prompts"]
"com.apple.mail"            = ["general", "professional-email"]
"md.obsidian"               = ["general", "tech-docs"]
"com.microsoft.Word"        = ["general", "legal"]
```

### 2. Domain Rule Pack (`packs/tech-docs/clarity.toml`)

```toml
[pack]
name = "tech-docs-clarity"
domain = "technical-documentation"
version = "0.1.0"

[[rules]]
id = "TD001"
name = "avoid-condescending-words"
severity = "warning"
pattern = '\b(simply|just|obviously|easily|trivial)\b'
message = "Avoid minimizing language like '{match}'. It can frustrate readers if a step fails."
suggestions = ["Remove the word", "Explain the exact prerequisite instead"]

[[rules]]
id = "TD002"
name = "prefer-active-voice-api"
severity = "info"
pattern = '\b(is returned by|are sent by|was generated by)\b'
message = "Prefer active voice in API documentation for clearer subject-action mapping."
slm_prompt = "Rewrite this technical sentence in active voice while preserving exact API terminology."
```

### 3. CLI Usage (Docs & CI/CD)

```bash
$ wtw check docs/api-auth.md --pack tech-docs

docs/api-auth.md:14:8
  warning[TD001]: Avoid minimizing language like 'simply'.
  14 | To authenticate, simply pass your bearer token in the header.
     |                  ^^^^^^
     = help: Remove the word.
```

---

## Roadmap

- [ ] **Phase 1: Core Engine & FFI Bridge**
  - Initialize Rust workspace (`wtw-core`, `wtw-cli`, `wtw-ffi`).
  - Build TOML rule parser, fast diff/span tracker, and base spelling/grammar checks.
  - Export Swift bindings via `UniFFI` and ship `general` + `chat-and-prompts` packs.
- [ ] **Phase 2: Native macOS Overlay MVP**
  - Swift menu bar app with Accessibility permission onboarding.
  - `AXObserver` text reading + debounced linting against `wtw-ffi`.
  - Non-activating `NSPanel` floating pill + click/keyboard-to-fix popover.
  - Reliable replacement across native macOS and Electron/Chromium apps.
- [ ] **Phase 3: On-Device SLM & Inline Polish**
  - Integrate `wtw-slm` (Metal-accelerated `llama.cpp`) for on-demand rewrites (`Cmd+Shift+K`).
  - Add inline bounding-box underlines where supported by the host app.
- [ ] **Phase 4: Ecosystem & Community Packs**
  - Ship `wtw-lsp` for code editors and `wtw-wasm` for web/non-macOS users.
  - Launch a community registry for domain rule packs (Legal, Academic, Engineering RFCs).

---

## Contributing

Contributions are welcome—especially new **domain rule packs** (`.toml`), macOS Accessibility edge-case fixes for Electron/web apps, and Rust linting rules.

1. Fork the repository (`whats_the_word`)
2. Create your feature branch (`git checkout -b feat/my-rule-pack`)
3. Commit your changes (`git commit -m 'Add academic hedging rules'`)
4. Push to the branch and open a Pull Request

---

## License

Dual-licensed under either of:

- **MIT License** (`LICENSE-MIT`)
- **Apache License, Version 2.0** (`LICENSE-APACHE`)

at your option.

# Wordsmith

> **A zero-telemetry, sub-10ms local writing linter with a native macOS system-wide overlay.**

[![License: MIT OR Apache-2.0](https://img.shields.io/badge/license-MIT%20%2F%20Apache--2.0-blue.svg)](#license)
[![Platform: macOS | Windows 11 (Planned)](https://img.shields.io/badge/platform-macOS%20%7C%20Windows%2011%20(Planned)-lightgrey.svg)](#roadmap)
[![Core: Rust](https://img.shields.io/badge/core-Rust-orange.svg)](#tech-stack)
[![Privacy: 100% Local](https://img.shields.io/badge/privacy-100%25%20local-green.svg)](#privacy-guardrails)

**Wordsmith** (`wordsmith`) is an open-source, local-first alternative to cloud writing assistants like Grammarly Desktop. It runs directly on your machine across *any* macOS application—Docs, Slack, iMessage, Mail, browsers, and AI chat prompts—combining deterministic Rust-based grammar/style linting with optional, on-device Small Language Models (SLMs).

No subscriptions. No cloud keystroke logging. No Electron bloat.


<img width="960" height="540" alt="Wordsmith demo" src="uxpilot/videos/video-from-screens.gif" />

---

## Why Wordsmith?

- **100% Local & Private:** Your text never leaves your device. The core daemon compiles with zero outbound network permissions.
- **Sub-10ms Latency:** Powered by a Rust deterministic engine, linting runs on every typing pause without lag.
- **System-Wide macOS Overlay:** Works natively across macOS apps, browsers, and Electron apps without stealing cursor focus.
- **Domain-Specific Rule Packs:** Automatically switches writing rules based on the app you are using (e.g., concise clarity in Slack/iMessage, technical style in Obsidian, formal tone in Mail).
- **Optional On-Device AI:** Trigger a local, Metal-accelerated SLM (`llama.cpp`) on demand to tighten prompts, shift tone, or rewrite clunky sentences offline.

---

## Architecture Overview

Wordsmith separates its cross-platform Rust linting core from a lightweight, native macOS Accessibility & Overlay daemon:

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
| **Rust ↔ Swift / C Bridge** | C ABI + JSON envelope | Zero-dependency, panic-guarded `EngineHandle` (`libwtw_ffi.a` on macOS, `wtw_ffi.dll` planned on Windows). |
| **macOS Overlay App** | Swift + AppKit + SwiftUI | Native Accessibility integration, non-activating `NSPanel`, SwiftPM (`CommandLineTools`-compatible). |
| **Windows 11 App *(Planned)*** | WinUI 3 + UI Automation | `IUIAutomation`, `IsPassword` auto-pause, `WS_EX_NOACTIVATE` overlays, `wtw_ffi.dll` P/Invoke. |
| **Rule Packs** | TOML | Human-readable, domain-specific style guides (`7` embedded packs). |
| **Local AI Runtime** | `wtw-slm` (`llama-cpp` feature) | Hardware detection, `.gguf` validation, lazy load / idle unload, constrained rewrite prompts. |
| **Editor Integration** | `wtw-lsp` (JSON-RPC 2.0 / stdio) | Zero-dependency LSP server supporting diagnostics & quick-fix code actions for VS Code & editors. |

---

## Repository Structure

```text
Wordsmith/
├── Cargo.toml                 # Rust workspace (8 crates)
├── docker-compose.yml         # All-in-one local Web App + Ollama (qwen3:1.7b) + HTTPS
├── PLAN.md                    # Master development plan (Phases 0–11)
├── IMPLEMENTATION_STATUS.md   # Living status tracker
├── README.md
├── docs/
│   ├── QUICK_START.md         # Cross-device guide (localhost, macOS, Windows, Android, iOS)
│   ├── LLD.md                 # Low-level design & local DB schemas
│   ├── QA_MATRIX.md           # macOS cross-app QA & privacy matrix
│   └── QA_MATRIX_WINDOWS.md   # Windows 11 cross-app QA & privacy matrix
├── crates/
│   ├── wtw-core/              # Deterministic engine, lang detection, dictionary.toml, telemetry
│   ├── wtw-ffi/               # Thread-safe C ABI / JSON bridge (libwtw_ffi.a / .dll)
│   ├── wtw-lsp/               # Zero-dependency LSP stdio server
│   ├── wtw-cli/               # CLI for terminal, CI/CD linting, and benchmarking
│   ├── wtw-wasm/              # Browser/WASM JSON wrapper
│   ├── wtw-slm/               # Optional local SLM runtime (llama-cpp feature gated)
│   ├── wtw-byok/              # Optional, off-by-default BYOK cloud AI adapter & spend caps
│   └── wtw-sandbox/           # Local HTTP server for showcase site & full web app
├── apps/
│   ├── macos/                 # SwiftPM macOS app (WordsmithUI, WordsmithApp, Tests)
│   ├── windows/               # Windows 11 WinUI 3 + UIA scaffold (pending windows-latest CI)
│   └── website/               # Showcase (/) & interactive local web app (/app)
├── packs/                     # 11 embedded TOML packs (7 EN domain + ES, ZH, HI, FR)
│   ├── general/               # Typos, grammar, repetition (always-on base)
│   ├── chat-and-prompts/      # Casual & concise phrasing for Slack/iMessage
│   ├── tech-docs/             # Developer documentation style guide
│   ├── prompt-optimizer/      # AI prompt clarity & constraint sharpening
│   ├── academic/              # Weasel words, hedging, scholarly style
│   ├── legal/                 # Ambiguous obligations, defined-term checks
│   ├── professional-email/    # Executive / formal business communication
│   ├── es/                    # Spanish (Español)
│   ├── zh/                    # Mandarin Chinese (中文)
│   ├── hi/                    # Hindi (हिन्दी)
│   └── fr/                    # French (Français)
├── extensions/
│   ├── vscode/                # Thin VS Code client wrapping wtw-lsp
│   └── browser/               # MV3 content script helper (ignores password/card fields)
├── scripts/                   # verify-all, build-website, build-xcframework, build-windows-ffi, package-macos, package-windows, profile-bench, run-macos
├── packaging/
│   ├── homebrew/              # Homebrew formula template
│   └── winget/                # WinGet manifest template
└── .github/workflows/         # ci.yml (Rust, macOS, Windows) & website.yml (Pages deploy)
```

---

## Configuration & Examples

### 1. macOS App-Aware Routing (`~/.config/wordsmith/macos.toml`)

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

### 4. Quick Start & Verification

See **[docs/QUICK_START.md](docs/QUICK_START.md)** for full step-by-step setup on **Localhost (Docker Compose)**, **macOS**, **Windows 11**, **Android**, and **iOS / iPadOS**.

```bash
# Start full local Web App + Ollama (qwen3:1.7b) + HTTPS in one command
docker compose up

# Run full automated suite (41 Rust tests, wtw-ffi build, 29 Swift tests, live C ABI round-trip)
./scripts/verify-all.sh

# Run release latency benchmarks (0.33ms p50 @ 1,000 words | 1.65ms p50 @ 5,000 words)
./scripts/profile-bench.sh

# Launch the sandboxed macOS Writing Overlay preview (no AX permissions or disk writes)
./scripts/run-macos.sh

# Build static website bundle into dist/website/
./scripts/build-website.sh
```

---

## Roadmap

See [PLAN.md](PLAN.md) and [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md) for the full task breakdown.

- [x] **Phase 0 — Workspace Setup & Domain Packs:** Rust workspace + 7 embedded TOML rule packs.
- [x] **Phase 1 — Deterministic Core Engine (`wtw-core`, `wtw-cli`):** `dictionary.toml`, Overview `TelemetryStore`, `11/11` tests, `0.33ms` p50 @ 1,000 words.
- [x] **Phase 2 — Rust ↔ Swift Bridge (`wtw-ffi`):** Thread-safe `EngineHandle` C ABI + JSON bridge, `WtwFFIService`, live round-trip verified.
- [x] **Phase 3 — Native macOS Menu Bar & Overlay Daemon:** `AccessibilityMonitor`, `ContextRouter`, `TextReplacementEngine`, `OverlayWindowController`, interactive Menu Bar / Popover / Full Inspector / Onboarding.
- [x] **Phase 4 — Desktop Settings Window:** Shared shell + all 6 tabs (Overview, Rule Packs + Scratchpad, App Routing, Local AI Engine, Custom Dictionary, Privacy & Permissions).
- [x] **Phase 5 — Optional On-Device SLM (`wtw-slm`):** Hardware detection, `.gguf` validation, lazy load / idle unload, rewrite prompt builder, `⌘⇧K` card (`llama-cpp` feature gated).
- [x] **Phase 6 — Ecosystem Integrations:** `wtw-lsp`, VS Code extension, `wtw-wasm`, MV3 browser content script.
- [x] **Phase 7 — Verification, Profiling & Packaging:** QA matrix (`docs/QA_MATRIX.md`), `verify-all.sh`, `profile-bench.sh`, `package-macos.sh`, CI workflow, Homebrew formula.
- [ ] **Phase 8 — Windows 11 Support (`apps/windows`):** Implemented (`windows.toml`, `wtw_ffi.dll` script, P/Invoke bridge, UIA monitor + `IsPassword` guard, safe replacement, Win32 overlay/tray shell, 6-tab WinUI 3 Settings, `windows-latest` CI, MSIX/WinGet templates) — *awaiting Windows 11 / CI verification*.
- [x] **Phase 9 — Multi-Language Support (Top 5 Languages):** Offline language detection + rule packs for **English (`en`)**, **Spanish (`es`)**, **Mandarin Chinese (`zh`)**, **Hindi (`hi`)**, and **French (`fr`)** (`11` packs / `59` rules) with Unicode/script-aware tokenization & UTF-16 regression tests.
- [x] **Phase 10 — Optional BYOK Cloud AI APIs:** Zero-network-by-default `wtw-byok` crate (Gemini Flash-Lite, OpenAI mini/nano, Claude Haiku, Groq, OpenAI-compatible) with `SecretStore` trait, caching, token budgets, cancellation, spend caps, per-app allowlists, and split telemetry.
- [x] **Phase 11 — Website & Live Test Sandbox (`apps/website`):** Showcase site (`/`), Docker Compose local web app (`/app` + Ollama `qwen3:1.7b` + persistent `wtw-data` volume), static bundler (`scripts/build-website.sh`), and Pages CI (`.github/workflows/website.yml`) *(system-wide checking remains desktop-app only)*.

---

## Contributing

Contributions are welcome—especially new **domain rule packs** (`.toml`), macOS Accessibility edge-case fixes for Electron/web apps, and Rust linting rules.

1. Fork the repository (`Wordsmith`)
2. Create your feature branch (`git checkout -b feat/my-rule-pack`)
3. Commit your changes (`git commit -m 'Add academic hedging rules'`)
4. Push to the branch and open a Pull Request

---

## License

Dual-licensed under either of:

- **MIT License** (`LICENSE-MIT`)
- **Apache License, Version 2.0** (`LICENSE-APACHE`)

at your option.

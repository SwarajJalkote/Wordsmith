# Wordsmith — Master Development Plan

> **Single source of truth** mapping every HTML prototype and screenshot in `uxpilot/` to the Rust core (`crates/`), rule packs (`packs/`), and native macOS app (`apps/macos`).  
> **Companion docs:** [README.md](README.md) · **Last synced with:** commit `ea3dc86` + new `uxpilot/overview_page.html` and `uxpilot/custom-dictionary-page.html`.

---

## 1. UXPilot Reference Matrix (`uxpilot/`)

All 8 HTML prototypes and their matching visual renders in `uxpilot/screens/`:

| Surface | HTML Source | Screenshot | Dimensions | Status in Plan |
| :--- | :--- | :--- | :--- | :--- |
| Writing Overlay (Full Inspector) | [uxpilot/uxpilot_code.html](uxpilot/uxpilot_code.html) | [writing_overlay.jpg](uxpilot/screens/writing_overlay.jpg) | `1440×1024` | Expanded Issue Inspector Drawer (Phase 3) |
| Overlay Popover & Status Pill | [uxpilot/screen-overlay.html](uxpilot/screen-overlay.html) | [screen_overlay.jpg](uxpilot/screens/screen_overlay.jpg) | `1440×1024` | Default Live Overlay UX (Phase 3) |
| Menu Bar Panel (`NSPopover`) | [uxpilot/menu-bar-popup.html](uxpilot/menu-bar-popup.html) | [menu_bar_popup.jpg](uxpilot/screens/menu_bar_popup.jpg) | `1440×1024` | Native Menu Bar Popover (Phase 3) |
| Settings — Overview | [uxpilot/overview_page.html](uxpilot/overview_page.html) | [overview_page.jpg](uxpilot/screens/overview_page.jpg) | `1440×1024` | Settings Tab 1 (Phase 4) |
| Settings — Domain Rule Packs | [uxpilot/rule_packs_window.html](uxpilot/rule_packs_window.html) | [rule_packs_window.jpg](uxpilot/screens/rule_packs_window.jpg) | `1440×1024` | Settings Tab 2 (Phase 4) |
| Settings — App Routing & Privacy | [uxpilot/app_routing_window.html](uxpilot/app_routing_window.html) | [app_routing_window.jpg](uxpilot/screens/app_routing_window.jpg) | `1440×1024` | Settings Tab 3 (Phase 4) |
| Settings — Local AI Engine | [uxpilot/local_ai_engine_window.html](uxpilot/local_ai_engine_window.html) | [local_ai_engine_window.jpg](uxpilot/screens/local_ai_engine_window.jpg) | `1440×1024` | Settings Tab 4 (Phase 4 & 5) |
| Settings — Custom Dictionary | [uxpilot/custom-dictionary-page.html](uxpilot/custom-dictionary-page.html) | [custom_dictionary_page.jpg](uxpilot/screens/custom_dictionary_page.jpg) | `1440×1024` | Settings Tab 5 (Phase 4) |
| Settings — Privacy & Permissions | *(no HTML prototype yet)* | *(none yet)* | — | Settings Tab 6 (Phase 4 — reuse shared shell) |
| Accessibility Onboarding | *(no HTML prototype yet)* | *(none yet)* | — | First-run flow (Phase 3) |

---

## 2. Screen-by-Screen Spec (from `uxpilot/` HTML)

### 2.1 Writing Overlay — Full Inspector ([uxpilot/uxpilot_code.html](uxpilot/uxpilot_code.html))
- **Mocked host:** Apple Notes (`Re: Q3 launch timeline`).
- **Menu bar chip (`#menu-status`):** `[W]` indigo badge + `#10B981` dot + `Local`.
- **Inline underline CSS classes:**
  - `.err` — wavy `#DC2626`, `text-underline-offset: 4px`, `text-decoration-thickness: 1.5px` (Grammar).
  - `.clr` — dotted `#D97706`, `text-underline-offset: 4px`, `text-decoration-thickness: 2px`, `rgba(217,119,6,.06)` wash (Clarity).
- **Bidirectional selection sync (inline JS):**
  - Hover/click on either `.hl[data-issue]` or `#issue-list li` toggles `.is-hover` / `.is-active` (active card adds a `3px` `#4F46E5` left bar via `::before`).
  - Clicking an issue updates `#popover` (`300px`) with category color/label, rule code + latency (`GRM-0142 · 3ms`), message, diff (`has → have`), and repositions `top` below the target span.
- **Floating Inspector Panel (`#overlay-panel`, `360px`):**
  - Header (`#panel-header`): Logo + `100% Local · Offline` badge.
  - Summary grid (`#summary`, 3 cols): Grammar count (`2`), Clarity count (`3`), Latency (`3ms`).
  - Issue list (`#issue-list`): Sample rules `GRM-0142`, `CLR-0310`, `CLR-0087`, `CLR-0219`, `GRM-0508`.
  - Footer (`#panel-footer`): `⌘↩ Accept`, `⌥⌘A Accept all`, `Esc Close`.
- **Bottom privacy footer:** `Text never leaves this Mac. No network requests.`
- **Native macOS mapping:** Expanded **Issue Inspector Drawer** toggled by clicking the floating status pill (`#status-pill`).

### 2.2 Overlay Popover & Status Pill ([uxpilot/screen-overlay.html](uxpilot/screen-overlay.html))
- **Mocked host:** Apple Mail (`New Message`).
- **Anchored Suggestion Popover (`#popover`, `420px`, `role="dialog"`):**
  - Glassmorphic surface: `bg-white/80 backdrop-blur-2xl backdrop-saturate-150 rounded-2xl ring-1 ring-[#E5E7EB]`.
  - Dynamic caret (`#pop-caret`): Positioned using `target.getClientRects()` and clamped inside `#body-text`.
  - Header (`#pop-header`): Category + pack chip (`Clarity • Tech Docs Pack`), monospace rule slug (`wordy-phrase`), local badge (`Local • 3ms`).
  - Diff box (`#pop-diff`): Strikethrough original → `#4F46E5` badge replacement (`in order to facilitate the utilization of` → `to use`).
  - Explanation (`#pop-explain`): `Replace bureaucratic phrasing with direct active language.`
  - Actions (`#pop-actions`): `Apply ⌘↩` (primary pill), `Ignore Esc` (secondary pill), and icon button `Add to Dictionary` (`fa-book-medical`).
- **Floating Status Pill (`#status-pill`):** Bottom-right of the text field — `[W] [2] [Tech Docs]`.
- **Native macOS mapping:** Default live non-activating `NSPanel` overlay.

### 2.3 Menu Bar Popover ([uxpilot/menu-bar-popup.html](uxpilot/menu-bar-popup.html))
- **Container (`#menu-panel`, `360px`):** Anchored below `#menu-icon` (`W` badge in macOS menu bar).
- **Header (`#panel-header`):** App mark, `#power-label` (`Checking as you type` / `Paused everywhere`), `#master-toggle` switch, and `Offline • 0 bytes sent` pill.
- **Active Context Card (`#context-card`):** Frontmost app icon + name (`Slack`), live green pulse dot, `auto` badge, `#pack-dropdown` (`Casual & Concise`), and `#pause-btn` (`Pause in Slack` / `Resume in Slack`).
- **Rule Pack Switcher (`#pack-switcher`):** Radio group (`General Prose 248`, `Technical Docs 132`, `Legal Review 96`, `AI Prompt Refiner 64`).
- **Privacy Strip (`#privacy-strip`):** `Auto-paused on password fields & 1Password`.
- **Footer (`#panel-footer`):** `#stats` (`1,482 words checked locally today • Avg 4ms`), `Open Settings ⌘,`, `Quit ⌘Q`.
- **Native macOS mapping:** SwiftUI view inside `NSPopover` attached to `NSStatusItem`.

### 2.4 Shared Settings Shell (used by all 5 Settings HTML files)
- **Window (`#app-window`):** `max-w-[1320px]`, `min-h-[820px]`, rounded-xl border `#E5E7EB`.
- **Left Sidebar (`#sidebar`, `220px`, `#F3F4F6/90`):**
  - macOS traffic lights + `W` logo + `Wordsmith`.
  - Nav items (`#nav`): `Overview`, `Rule Packs`, `App Routing`, `Local AI Engine`, `Custom Dictionary`, `Privacy & Permissions`.
  - Bottom card (`#engine-card`): `Rust Engine v0.4` + pulsing `#10B981` `Local Mode Active` dot.

### 2.5 Settings — Overview ([uxpilot/overview_page.html](uxpilot/overview_page.html))
- **Header (`#page-header`):** Title `Overview` + right-aligned master `Checking` toggle switch.
- **Status Banner (`#status-banner`):** `Protected & 100% Local` ("No network requests from the checker. Password fields are never read.") + `0 bytes sent` pill.
- **4 KPI Cards (`#stats`, 4-col grid):**
  1. `Words checked today` (`1,482`, `+12% vs yesterday`)
  2. `Suggestions accepted` (`87`, `of 121 shown · 72%`)
  3. `Avg latency` (`4ms`, `p99 · 11ms`)
  4. `Active packs` (`3`, `265 rules loaded`)
- **Weekly Stacked Bar Chart (`#chart-card` / `#week-chart`):**
  - `Issues caught this week` by category (`Grammar` `#DC2626`, `Clarity` `#D97706`, `Style` `#4F46E5`) across `Mon`–`Sun`.
  - Uses Plotly in HTML prototype → implement with native **Swift Charts** (`BarMark`) on macOS.
- **Top Rules Card (`#top-rules`):**
  - Ranked list (`avoid-weasel-words 128`, `prefer-active-voice 96`, `wordy-phrase 74`, `api-name-camel-case 41`, `subject-verb-agree 29`) + `Manage packs` link.
  - `Currently watching` chip strip (`Slack`, `Apple Mail`, `Obsidian`, `1Password paused`).

### 2.6 Settings — Domain Rule Packs ([uxpilot/rule_packs_window.html](uxpilot/rule_packs_window.html))
- **Topbar (`#topbar`):** Search input (`Search rules or packs...`) + `Import TOML Pack` button.
- **Left Pack List (`#packs-list`, `340px`):** Toggleable pack cards (`Technical Docs 142`, `Legal & Contracts 88`, `Academic Writing 64`, `AI Prompt Optimizer 35`).
- **Right Detail Pane (`#pack-detail`):**
  - Header (`#detail-header`): Pack name + filename chip (`technical-docs.toml`) + severity legend (`Error` `#DC2626`, `Clarity` `#D97706`, `Style` `#4F46E5`).
  - Rule List (`#rule-list`): Monospace slug, description, weekly hit count, and per-rule toggle (`avoid-weasel-words`, `prefer-active-voice`, `no-double-negatives`, `api-name-camel-case`, `concise-steps`).
  - **Live Scratchpad (`#scratchpad`):** Mirrored `#pad-mirror` + `#pad-input` textarea with live `.mk-err` / `.mk-warn` / `.mk-info` highlights, `#pad-count` match counter, `#pad-ms` latency badge, and `#pad-matches` chips.
- **Native macOS mapping:** Live scratchpad calls `wtw-ffi` directly on every keystroke/debounce.

### 2.7 Settings — App Routing & Privacy ([uxpilot/app_routing_window.html](uxpilot/app_routing_window.html))
- **Status Banner (`#status-banner`, 2 cols):**
  - `macOS Accessibility Permission Granted` — "Reads only the focused text field of the active app."
  - `AXSecureTextField Protection: Always On` — "Never reads password fields."
- **Routing Table (`#routing-table`):** 4 columns (`Application`, `Mode`, `Assigned Rule Pack`, `Action`):
  - Active examples: `Obsidian` (`md.obsidian`), `Slack` (`com.tinyspeck.slackmacgap`), `Apple Mail` (`com.apple.mail`), `ChatGPT / Claude` (`2 apps`).
  - `Hard-Blocked` tier: `1Password` (`com.1password.1password`) — `Never Inspect` / `Locked` (cannot be enabled in UI).
  - `Shielded` tier: `Terminal / iTerm2` (`2 apps`) — paused by default, user can opt in via `Enable`.
- **Bottom Bar (`#bottom-bar`):** `Add Application Override` button + local-only persistence note.

### 2.8 Settings — Local AI Engine ([uxpilot/local_ai_engine_window.html](uxpilot/local_ai_engine_window.html))
- **Mode Selector (`#mode-selector`):** Radio cards — `Deterministic Only` (`Recommended`, `<5ms latency • 0 MB GPU`) vs. `Hybrid Local AI` (`Rust linter + On-device SLM for full-sentence rewrites • Runs on Apple Silicon`). Selecting Deterministic dims/disables `#model-list`.
- **Hardware Telemetry (`#hardware-bar`):** `Detected: Apple Silicon (16 GB Unified Memory)`, `Metal Acceleration Ready`, `Model RAM` bar (`1.4 / 16 GB`).
- **Model Catalog (`#model-list`):**
  - `Qwen-2.5-1.5B-Instruct (Q4)` — `1.1 GB disk`, `~28ms/token`, `Active` / `Loaded` / `Delete`.
  - `Phi-4-Mini (Q4)` — `2.3 GB disk`, `"Best for legal & structured prose"`, `Download (2.3 GB)` with `.dl-bar` progress bar.
  - `SmolLM2-360M (Q8)` — `380 MB disk`, `"Ultra-lightweight"`, `Download`.

### 2.9 Settings — Custom Dictionary ([uxpilot/custom-dictionary-page.html](uxpilot/custom-dictionary-page.html))
- **Header Actions:** `Import` and `Export` buttons.
- **Add Entry Form (`#add-form`):**
  - Word/phrase/rule input (`#new-word`)
  - Type selector (`#new-type`): `Jargon` (amber), `Name` (indigo), `Brand` (green), `Ignore rule` (gray).
  - Scope selector: `All apps`, `Slack`, `Apple Mail`, `Obsidian` (populated dynamically from installed/configured apps).
  - Submit button: `Add Word`.
- **Search & Table (`#dict-card`):** `#dict-search`, `#dict-count`, columns `Word`, `Type`, `Scope`, `Added`, delete action (`.rm`).
- **Right Sidebar (`#dict-side`, `300px`):**
  - Stats card: `Words` (`#stat-total`) + `False flags avoided` (`312`).
  - Privacy card: Mentions **`dictionary.toml`** ("Saved in your encrypted local profile as `dictionary.toml`. Never synced to a server.").
  - `Suggested from your writing`: One-click `Add` list (`Northbeam`, `Tauri`) derived from repeatedly ignored words.

---

## 3. Design System Tokens (Extracted from `uxpilot/`)

| Token | Value | Usage |
| :--- | :--- | :--- |
| Primary Accent | `#4F46E5` (hover `#4338CA`) | Active nav, buttons, toggles, Style underline, suggested fix |
| Grammar / Error | `#DC2626` | Wavy underline, error counts, Hard-Blocked badge |
| Clarity / Warning | `#D97706` (text `#B45309`) | Dotted underline, clarity pills, jargon chips |
| Style / Info | `#4F46E5` | Solid underline, style pills, active voice |
| Local / Success | `#10B981` (text `#047857` / `#065F46`) | Offline badges, active dots, permission banners |
| Ink / Muted | `#111827` / `#6B7280` / `#9CA3AF` | Headings, body, metadata |
| Surfaces / Borders | `#FFFFFF`, `#F9FAFB`, `#F3F4F6`, `#E5E7EB` | Cards, sidebar, dividers |
| Fonts | `Inter` / `SF Pro Text`, `JetBrains Mono` / `SF Mono` | UI text & monospace IDs/latency/bundle IDs/diffs |
| Glassmorphism | `bg-white/75–80 backdrop-blur-2xl` | Overlays & menu bar (`NSVisualEffectView` / `.ultraThinMaterial`) |

---

## 4. Key Architecture & Reconciliation Decisions

1. **Default Overlay UX:** Use [screen-overlay.html](uxpilot/screen-overlay.html) (status pill + caret-anchored popover) as the default live overlay. Clicking the status pill opens the expanded inspector drawer from [uxpilot_code.html](uxpilot/uxpilot_code.html).
2. **Shortcut Scoping:** `⌘↩` / `Esc` apply only when the popover is open/focused (so `⌘↩` never hijacks "Send" in Slack or Mail). `Ctrl+Space` (from [README.md](README.md)) acts as the global quick-fix trigger, `⌥⌘A` accepts all, and `⌘⇧K` invokes local SLM rewrite.
3. **Rule Pack Assignment:** Keep `general` as the always-on base pack (toggleable globally) and use per-app dropdowns to pick the active domain overlay pack (while `macos.toml` supports multi-pack arrays under the hood).
4. **Canonical Pack IDs:**
   - `general` → *General Prose*
   - `chat-and-prompts` → *Casual & Concise*
   - `tech-docs` → *Technical Docs*
   - `prompt-optimizer` → *AI Prompt Optimizer*
   - `legal` → *Legal & Contracts*
   - `academic` → *Academic Writing*
   - `professional-email` → *Executive / Formal*
5. **Upgrades Needed in `wtw-core` (revealed by the 2 new HTML files):**
   - **Dictionary schema:** Upgrade `dictionary.txt` (`crates/wtw-core/src/dictionary.rs`) to structured **`dictionary.toml`** (`DictionaryEntry { word, entry_type, scope, added_at }`) supporting `Jargon | Name | Brand | IgnoreRule`, per-app scoping (`All apps` or `bundle_id`), import/export, and `false_flags_avoided` counter (matching [custom-dictionary-page.html](uxpilot/custom-dictionary-page.html)).
   - **Telemetry schema:** Expand `TelemetryStore` (`crates/wtw-core/src/telemetry.rs`) with `words_checked_yesterday`, `suggestions_shown`, `suggestions_accepted`, rolling latency samples for `p99`, 7-day per-category (`grammar`, `clarity`, `style`) buckets for the Overview chart, and `ignored_word_counts` to power `"Suggested from your writing"`.
6. **Zero-Network Core Guarantee:** Keep `wtw-core`, `wtw-ffi`, `wtw-cli`, `wtw-lsp`, and the background daemon strictly network-free. Isolate GGUF model downloads to an explicit user action in the Settings UI with SHA-256 verification and offline `.gguf` import.
7. **macOS Toolchain:** Command Line Tools (`swift` 6.4.4, `arm64-apple-macosx27.3.0`) are installed without full `Xcode.app`, so build `apps/macos` as a **Swift Package Manager (`Package.swift`)** app/package. `rustc`/`cargo` still need to be installed (`brew install rust` or `rustup`) to compile and run `cargo test` / `wtw bench`.

---

## 5. Phased Development Plan & Task Breakdown

### Phase 0 — Workspace Setup & Domain Contracts *(Committed: `5842967`)*
- [x] **T0.1:** Root [Cargo.toml](Cargo.toml), [rustfmt.toml](rustfmt.toml), [.gitignore](.gitignore).
- [x] **T0.2:** 7 embedded TOML rule packs in `packs/`: `general/base.toml`, `chat-and-prompts/concise.toml`, `tech-docs/clarity.toml`, `prompt-optimizer/prompts.toml`, `legal/contracts.toml`, `academic/writing.toml`, `professional-email/formal.toml`.

### Phase 1 — Deterministic Core Engine (`wtw-core` & `wtw-cli`) *(Code committed: `5842967`)*
- [x] **T1.1:** Core types (`Severity`, `Category`, `Span`, `Diagnostic`, `LintResult`), `TextIndex` (UTF-8 + UTF-16 + line/col), and `CoreError` (`crates/wtw-core/src/{types,error}.rs`).
- [x] **T1.2:** TOML pack compiler with `RegexSet` pre-filtering & case-preserving replacements (`crates/wtw-core/src/pack.rs`), exclusion masks (`mask.rs`), and built-in repeated-word + typo checks (`builtin.rs`).
- [x] **T1.3:** `Engine` orchestration, overlap resolution, `MacosConfig` privacy tiers (`HardBlocked`, `ShieldedPaused`, `Paused`, `Active`), basic `Dictionary`, and `TelemetryStore`.
- [x] **T1.4:** Integration test suite (`crates/wtw-core/tests/core_tests.rs`).
- [x] **T1.5:** CLI binary `wtw` (`check`, `packs list`, `packs validate`, `bench`) in `crates/wtw-cli/src/main.rs`.
- [x] **T1.6 — Upgrade `Dictionary` to `dictionary.toml` Schema** *(aligned with [custom-dictionary-page.html](uxpilot/custom-dictionary-page.html))*: Support `entry_type` (`Jargon`, `Name`, `Brand`, `IgnoreRule`), `scope` (`All` or `bundle_id`), `added_at`, import/export (TOML + plain text), and `false_flags_avoided` counter.
- [x] **T1.7 — Expand `TelemetryStore` for Overview Dashboard** *(aligned with [overview_page.html](uxpilot/overview_page.html))*: Add yesterday comparison, `suggestions_shown` / `suggestions_accepted`, rolling `p99` latency ring buffer, 7-day per-category issue buckets, and dismissed-word frequency tracking for dictionary suggestions.
- [x] **T1.8 — Install Rust & Verify Phase 1**: Ran `cargo test --workspace` (`11/11` passed) and `cargo run --release -p wtw-cli -- bench` (`0.31ms` p50 / `0.42ms` p95 on 1,000-word input across 7 packs). (`cargo-clippy` not installed in local toolchain.)

### Phase 2 — Rust ↔ Swift Bridge (`crates/wtw-ffi`)
- [x] **T2.1:** Thread-safe `EngineHandle` C ABI / JSON bridge (`lint`, `lint_for_app`, pack/rule toggles, `import_pack_toml`, structured dictionary CRUD + import/export, config load/save, Overview dashboard metrics, and `record_suggestion_shown` / `record_suggestion_accepted` / `record_dismissed_term`) + `WtwFFIService` Swift adapter. *(Zero-dependency C ABI chosen over UniFFI for CommandLineTools compatibility.)*
- [x] **T2.2:** Added `scripts/build-xcframework.sh` producing Apple Silicon static library + C modulemap headers (`.xcframework` when `xcodebuild` is installed) and `scripts/test-ffi-swift.sh` verifying live Rust ↔ Swift round-trip.

### Phase 3 — Native macOS Menu Bar & Overlay Daemon (`apps/macos`)
- [ ] **T3.1:** SwiftPM app skeleton (`LSUIElement = true`), `NSStatusItem` (`W` badge + status dot), and Accessibility Permission Onboarding (`AXIsProcessTrustedWithOptions`).
- [ ] **T3.2:** `AccessibilityMonitor` (`AXObserver` + `NSWorkspace.didActivateApplicationNotification`), hard-blocked enforcement (`1Password`, `Bitwarden`, Keychain), `AXSecureTextField` auto-pause, shielded-by-default apps (`Terminal`, `iTerm2`), and ~250ms debounced reads.
- [ ] **T3.3:** Reliable text replacement engine: direct `AXUIElementSetAttributeValue` primary path + atomic clipboard-preserving fallback for Electron/Chromium/web apps + stale-text guard.
- [ ] **T3.4:** `ContextRouter` backed by `~/.config/wordsmith/macos.toml` and per-app temporary pause state.
- [ ] **T3.5:** Non-activating `NSPanel` overlays:
  - Floating status pill ([screen-overlay.html](uxpilot/screen-overlay.html)).
  - Caret-anchored suggestion popover with `Apply`, `Ignore`, `Add to Dictionary` ([screen-overlay.html](uxpilot/screen-overlay.html)).
  - Expanded `360px` Issue Inspector Drawer with bidirectional highlight sync and `Accept all` ([uxpilot_code.html](uxpilot/uxpilot_code.html)).
  - Best-effort click-through inline underlines (`AXBoundsForRangeParameterizedAttribute`).
  - Scoped shortcuts (`Ctrl+Space`, `⌘↩` popover-scoped, `⌥⌘A`, `Esc`, `⌘,`, `⌘⇧K`).
- [ ] **T3.6:** Menu bar `NSPopover` UI matching [menu-bar-popup.html](uxpilot/menu-bar-popup.html).

### Phase 4 — Desktop Settings Window (`apps/macos/Settings/`)
- [ ] **T4.1:** Shared `220px` sidebar shell + bottom `Rust Engine` status card matching all 5 Settings HTML files.
- [ ] **T4.2:** **Overview** tab ([overview_page.html](uxpilot/overview_page.html)) — master toggle, privacy banner, 4 KPI cards, Swift Charts 7-day stacked bar chart, top rules, currently watching strip.
- [ ] **T4.3:** **Rule Packs** tab ([rule_packs_window.html](uxpilot/rule_packs_window.html)) — search, `Import TOML Pack`, pack cards, rule toggles/hits, and live `wtw-ffi` Scratchpad.
- [ ] **T4.4:** **App Routing** tab ([app_routing_window.html](uxpilot/app_routing_window.html)) — Accessibility & `AXSecureTextField` banner, routing table with `Active`/`Paused`/`Hard-Blocked`/`Shielded` modes, and `Add Application Override`.
- [ ] **T4.5:** **Local AI Engine** tab ([local_ai_engine_window.html](uxpilot/local_ai_engine_window.html)) — mode selector, Apple Silicon/Metal/RAM telemetry bar, model catalog (`Qwen-2.5-1.5B-Instruct`, `Phi-4-Mini`, `SmolLM2-360M`) with SHA-256 download verification + offline `.gguf` import.
- [ ] **T4.6:** **Custom Dictionary** tab ([custom-dictionary-page.html](uxpilot/custom-dictionary-page.html)) — typed/scoped entries, search, Import/Export, `dictionary.toml` privacy card, `False flags avoided`, and `Suggested from your writing`.
- [ ] **T4.7:** **Privacy & Permissions** tab — Accessibility status/re-prompt, hard-blocked list viewer, shielded app defaults, local profile inspection/reset, shortcut customization.

### Phase 5 — Optional On-Device SLM (`crates/wtw-slm`)
- [ ] **T5.1:** `llama-cpp-2` + Apple Metal integration behind optional feature flag, hardware detection, lazy load / idle unload, RAM usage reporting.
- [ ] **T5.2:** Constrained rewrite prompts (tone, conciseness, rule `slm_prompt`) with streaming/cancellable FFI API.
- [ ] **T5.3:** Wire `⌘⇧K` rewrite card into the anchored overlay popover (`Apply` / `Retry` / `Esc`).

### Phase 6 — Ecosystem Integrations
- [ ] **T6.1:** `crates/wtw-lsp` (`tower-lsp` wrapping `wtw-core`).
- [ ] **T6.2:** `extensions/vscode` thin LSP client.
- [ ] **T6.3:** `crates/wtw-wasm` (`wasm-bindgen`) + `extensions/browser` DOM underline helper.

### Phase 7 — Verification, Profiling & Packaging
- [ ] **T7.1:** Cross-app QA matrix (Notes, Mail, TextEdit, Slack, Messages, Safari, Chrome, VS Code, Obsidian, ChatGPT/Claude) + automated `AXSecureTextField` / `1Password` privacy checks.
- [ ] **T7.2:** Profiling (`<5ms` deterministic linting, `~25MB` idle RAM without SLM, clean Metal memory release).
- [ ] **T7.3:** CI workflows, signed/notarized macOS app bundle, DMG & Homebrew distribution.

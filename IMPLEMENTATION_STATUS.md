# Wordsmith — Implementation Status

> **Living status tracker** synced with [PLAN.md](PLAN.md) and [docs/LLD.md](docs/LLD.md).  
> Update this file whenever a task moves between `Not Started`, `In Progress`, `Implemented`, and `Verified`.

**Last updated:** 2026-12-22  
**Active focus:** Phase 2 — Rust ↔ Swift Bridge (`wtw-ffi`) **Complete & Verified** *(ready for Phase 3 native AX daemon or remaining screens)*

---

## Status Summary

| Phase / Section | Status | Progress | Notes |
| :--- | :--- | :--- | :--- |
| Phase 0 — Workspace Setup & Domain Contracts | Verified | 2 / 2 | Committed in `5842967` |
| Phase 1 — Deterministic Core Engine (`wtw-core`, `wtw-cli`) | Verified | 8 / 8 | Committed in `bd431e1` (`11/11` tests, `0.31ms` p50) |
| **Phase 2 — Rust ↔ Swift Bridge (`wtw-ffi`)** | **Verified** | **2 / 2** | C ABI + JSON bridge (`14/14` Rust tests, `21/21` Swift tests, live Rust↔Swift round-trip verified) |
| **Phase 3 / 2.1 — Writing Overlay (Full Inspector)** | **Verified (UI & State)** | **1 / 1** | 18/18 Swift tests pass (`./scripts/test-macos.sh`); live AX positioning awaits T3.2 & `wtw-ffi` |
| Phase 3 / 2.2–2.3 — Popover, Status Pill, Menu Bar & AX Daemon | Boilerplate | 0 / 5 | Structural stubs exist from `c64c566` |
| Phase 4 — Desktop Settings Window (6 Tabs) | Boilerplate | 0 / 7 | Structural stubs exist from `c64c566` |
| Phase 5 — Optional On-Device SLM (`wtw-slm`) | Not Started | 0 / 3 | — |
| Phase 6 — Ecosystem Integrations (`wtw-lsp`, WASM) | Not Started | 0 / 3 | — |
| Phase 7 — Verification, Profiling & Packaging | Not Started | 0 / 3 | — |

---

## Screen Implementation Tracker (`uxpilot/` → `apps/macos`)

| Plan § | Screen / Surface | HTML Reference | SwiftUI View(s) | Status | Verification |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **2.1** | **Writing Overlay — Full Inspector** | [uxpilot_code.html](uxpilot/uxpilot_code.html) | `IssueInspectorDrawerView`, `InspectorPopoverView`, `WritingOverlayView`, `InlineHighlightedDocumentView`, `MenuBarLocalChipView` | **Implemented & Verified (UI & State)** | `./scripts/test-macos.sh` (18/18 passed) |
| 2.2 | Overlay Popover & Status Pill | [screen-overlay.html](uxpilot/screen-overlay.html) | `SuggestionPopoverView`, `StatusPillView` | Boilerplate | Instantiation test only |
| 2.3 | Menu Bar Popover | [menu-bar-popup.html](uxpilot/menu-bar-popup.html) | `MenuBarPopoverView` | Boilerplate | Instantiation test only |
| 2.4 | Shared Settings Shell | All 5 Settings HTMLs | `SettingsShellView` | Boilerplate | Instantiation test only |
| 2.5 | Settings — Overview | [overview_page.html](uxpilot/overview_page.html) | `OverviewView` | Boilerplate | Instantiation test only |
| 2.6 | Settings — Domain Rule Packs | [rule_packs_window.html](uxpilot/rule_packs_window.html) | `RulePacksView` | Boilerplate | Instantiation test only |
| 2.7 | Settings — App Routing & Privacy | [app_routing_window.html](uxpilot/app_routing_window.html) | `AppRoutingView` | Boilerplate | Instantiation test only |
| 2.8 | Settings — Local AI Engine | [local_ai_engine_window.html](uxpilot/local_ai_engine_window.html) | `LocalAIEngineView` | Boilerplate | Instantiation test only |
| 2.9 | Settings — Custom Dictionary | [custom-dictionary-page.html](uxpilot/custom-dictionary-page.html) | `CustomDictionaryView` | Boilerplate | Instantiation test only |
| — | Settings — Privacy & Permissions | *(none yet)* | `PrivacyPermissionsView` | Boilerplate | Instantiation test only |
| — | Accessibility Onboarding | *(none yet)* | `AccessibilityOnboardingView` | Boilerplate | Instantiation test only |

---

## Detailed Task Checklist

### Phase 0 — Workspace Setup & Domain Contracts
- [x] **T0.1** Root `Cargo.toml`, `rustfmt.toml`, `.gitignore` (`5842967`)
- [x] **T0.2** 7 embedded TOML rule packs in `packs/` (`5842967`)

### Phase 1 — Deterministic Core Engine (`wtw-core` & `wtw-cli`)
- [x] **T1.1** Core types, `TextIndex`, `CoreError` (`5842967`)
- [x] **T1.2** TOML pack compiler, masks, built-in checks (`5842967`)
- [x] **T1.3** `Engine`, `MacosConfig`, basic `Dictionary`, `TelemetryStore` (`5842967`)
- [x] **T1.4** Integration test suite (`crates/wtw-core/tests/core_tests.rs`)
- [x] **T1.5** CLI binary `wtw` (`crates/wtw-cli/src/main.rs`)
- [x] **T1.6** Upgrade `Dictionary` to `dictionary.toml` schema *(typed entries, per-app scoping, TOML/plain-text import & export, legacy `.txt` fallback, `false_flags_avoided` counter)*
- [x] **T1.7** Expand `TelemetryStore` for Overview dashboard *(`words_checked_yesterday`, `suggestions_shown`/`accepted`, `p99` ring buffer, 7-day category buckets, `dismissed_terms`, zero-network `snapshot`)*
- [x] **T1.8** Verify Rust workspace (`cargo test --workspace` — **11/11 passed**, `wtw bench` — **0.31ms p50 / 0.42ms p95 / 0.46ms max** on 1,000 words across 7 packs; `clippy` not present in local toolchain)

### Phase 2 — Rust ↔ Swift Bridge (`crates/wtw-ffi`)
- [x] **T2.1** Thread-safe `EngineHandle` C ABI + JSON bridge (`lint`, `lint_for_app`, packs/rules, `import_pack_toml`, `macos.toml` config, `dictionary.toml` CRUD + import/export, Overview telemetry snapshot & recording) + `WtwFFIService` Swift wrapper *(chosen over UniFFI for zero extra dependencies & instant CommandLineTools builds)*
- [x] **T2.2** Added `scripts/build-xcframework.sh` (`libwtw_ffi.a` + `include/module.modulemap` + `.xcframework` packaging when Xcode is present) and `scripts/test-ffi-swift.sh` verifying live Rust ↔ Swift round-trip

### Phase 3 — Native macOS Menu Bar & Overlay Daemon (`apps/macos`)
- [ ] **T3.1** SwiftPM app skeleton (`LSUIElement`), `NSStatusItem`, Accessibility onboarding
- [ ] **T3.2** `AccessibilityMonitor` (`AXObserver`, hard-blocked & shielded tiers, `AXSecureTextField`)
- [ ] **T3.3** Reliable text replacement engine (AX primary + clipboard fallback)
- [ ] **T3.4** `ContextRouter` backed by `~/.config/wordsmith/macos.toml`
- [ ] **T3.5** Non-activating `NSPanel` overlays:
  - [x] **2.1** Full Inspector Drawer (`360px`), inline wavy/dotted underlines, anchored `300px` popover, bidirectional hover/click sync, accept/accept-all/dismiss, shortcuts (`⌘↩`, `⌥⌘A`, `Esc`), privacy footer (`./scripts/test-macos.sh` — 18/18 passed)
  - [ ] **2.2** Floating status pill & `420px` suggestion popover (`screen-overlay.html`)
  - [ ] Real AX bounds positioning (`AXBoundsForRangeParameterizedAttribute`) *(blocked on T3.2)*
- [ ] **T3.6** Menu bar `NSPopover` UI (`menu-bar-popup.html`)

### Phase 4 — Desktop Settings Window (`apps/macos/Settings/`)
- [ ] **T4.1** Shared `220px` sidebar shell + engine status card
- [ ] **T4.2** Overview tab
- [ ] **T4.3** Rule Packs tab + live `wtw-ffi` scratchpad
- [ ] **T4.4** App Routing tab
- [ ] **T4.5** Local AI Engine tab
- [ ] **T4.6** Custom Dictionary tab
- [ ] **T4.7** Privacy & Permissions tab

### Phase 5 — Optional On-Device SLM (`crates/wtw-slm`)
- [ ] **T5.1** `llama-cpp-2` + Metal integration
- [ ] **T5.2** Constrained rewrite prompts
- [ ] **T5.3** `⌘⇧K` rewrite card in overlay popover

### Phase 6 — Ecosystem Integrations
- [ ] **T6.1** `crates/wtw-lsp`
- [ ] **T6.2** `extensions/vscode`
- [ ] **T6.3** `crates/wtw-wasm` + `extensions/browser`

### Phase 7 — Verification, Profiling & Packaging
- [ ] **T7.1** Cross-app QA matrix & privacy checks
- [ ] **T7.2** Performance & memory profiling
- [ ] **T7.3** CI, signing, notarization, DMG & Homebrew

---

## Change Log

| Date | Area | Change |
| :--- | :--- | :--- |
| 2026-12-21 | Docs | Created `IMPLEMENTATION_STATUS.md` as the living implementation tracker |
| 2026-12-21 | `apps/macos` (2.1) | Implemented `WritingOverlayView`, `InspectorPopoverView`, `IssueInspectorDrawerView`, `InlineHighlightedDocumentView`, `WritingOverlaySample`, `MenuBarLocalChipView`, coordinator hover/selection sync & fix actions, and `WritingOverlayTests` (18/18 passing) |
| 2026-12-22 | `wtw-core` (Phase 1) | Completed `T1.6` (`dictionary.toml`), `T1.7` (Overview `TelemetryStore`), `Engine::lint_with_context` scoped ignores + false-flag tracking, and `T1.8` verification (`11/11` tests pass, `0.31ms` p50 benchmark) |
| 2026-12-22 | `wtw-ffi` (Phase 2) | Implemented thread-safe `EngineHandle` C ABI + JSON bridge (`crates/wtw-ffi`), `scripts/build-xcframework.sh`, `WtwFFIService.swift`, `DictionaryScope` wire parity, `WtwFFIServiceTests`, and `scripts/test-ffi-swift.sh` (`14/14` Rust tests, `21/21` Swift tests, live C ABI round-trip verified) |

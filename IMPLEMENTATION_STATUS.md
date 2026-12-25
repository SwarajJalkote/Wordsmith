# Wordsmith — Implementation Status

> **Living status tracker** synced with [PLAN.md](PLAN.md) and [docs/LLD.md](docs/LLD.md).  
> Update this file whenever a task moves between `Not Started`, `In Progress`, `Implemented`, and `Verified`.

**Last updated:** 2026-12-25  
**Active focus:** Repo is **Public**; focused on desktop (**macOS**, **Windows 11**, **Linux**) with CI on Node.js 24 actions. Remaining for `v1.0.0`: manual QA, `CHANGELOG.md`, version bump, signing certificates, and optional bundled `llama.cpp` runtime (post-`1.0`).

---

## Status Summary

| Phase / Section | Status | Progress | Notes |
| :--- | :--- | :--- | :--- |
| Phase 0 — Workspace Setup & Domain Contracts | Verified | 2 / 2 | Committed in `5842967` |
| Phase 1 — Deterministic Core Engine (`wtw-core`, `wtw-cli`) | Verified | 8 / 8 | Committed in `bd431e1` (`11/11` tests, `0.33ms` p50) |
| Phase 2 — Rust ↔ Swift Bridge (`wtw-ffi`) | Verified | 2 / 2 | Committed in `31d29f8` (`3/3` FFI tests, live round-trip) |
| Phase 3 — Native macOS Menu Bar & Overlay Daemon | Verified | 6 / 6 | Committed in `a27c568` (`25/25` Swift tests) |
| Phase 4 — Desktop Settings Window (6 Tabs) | Verified | 7 / 7 | Committed in `f217c47` (`29/29` Swift tests) |
| Phase 5 — Optional On-Device SLM (`wtw-slm`) | Verified | 3 / 3 | Committed in `4174e28` (`3/3` tests; `llama-cpp` feature gated) |
| Phase 6 — Ecosystem Integrations (`wtw-lsp`, VS Code, WASM, Browser) | Verified | 3 / 3 | Committed in `b146adb` (`wtw-lsp` + `wtw-wasm` tests passing) |
| Phase 7 — Verification, Profiling & Packaging | Verified | 3 / 3 | `verify-all.sh`, `profile-bench.sh`, `package-macos.sh`, CI & Homebrew formula |
| Phase 8 — Windows 11 Support (`apps/windows`) | Built in CI *(pending real-device QA)* | 6 / 6 | `wtw_ffi.dll`, 11/11 xUnit tests, WinUI 3 `Wordsmith.App.exe` (x64 & ARM64) published via `windows-latest` CI using `Interop.UIAutomationClient` + VS MSBuild (`EnableMsixTooling=true`). Real-device Windows 11 QA pending. |
| Phase 9 — Multi-Language Support (Top 5 Languages) | Verified | 3 / 3 | `en`, `es`, `zh`, `hi`, `fr` offline detection, 4 new TOML packs (`11` total / `59` rules), UTF-16 regression tests (`37/37` Rust tests) |
| Phase 10 — Optional BYOK Cloud AI APIs | Verified | 3 / 3 | `crates/wtw-byok`: 5 fast/cheap providers, `SecretStore`, caching/budgets/cancel/spend caps, off-by-default allowlist & split telemetry (`40/40` Rust tests) |
| Phase 11 — Website & Live Test Sandbox (`apps/website`) | Verified | 3 / 3 | Showcase (`/`), persistent Docker Compose web app (`/app` + Ollama `qwen3:1.7b`), static bundler & Pages CI |

---

## Screen Implementation Tracker (`uxpilot/` → `apps/macos`)

| Plan § | Screen / Surface | HTML Reference | SwiftUI View(s) | Status | Verification |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **2.1** | **Writing Overlay — Full Inspector** | [uxpilot_code.html](uxpilot/uxpilot_code.html) | `IssueInspectorDrawerView`, `InspectorPopoverView`, `WritingOverlayView`, `InlineHighlightedDocumentView`, `MenuBarLocalChipView` | **Implemented & Verified (UI & State)** | `./scripts/test-macos.sh` (18/18 passed) |
| 2.2 | Overlay Popover & Status Pill | [screen-overlay.html](uxpilot/screen-overlay.html) | `SuggestionPopoverView`, `StatusPillView` | **Implemented & Verified** | `Phase3DaemonTests` + `ScreenStructureTests` |
| 2.3 | Menu Bar Popover | [menu-bar-popup.html](uxpilot/menu-bar-popup.html) | `MenuBarPopoverView` | **Implemented & Verified** | `Phase3DaemonTests` + `ScreenStructureTests` |
| 2.4 | Shared Settings Shell | All 5 Settings HTMLs | `SettingsShellView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| 2.5 | Settings — Overview | [overview_page.html](uxpilot/overview_page.html) | `OverviewView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| 2.6 | Settings — Domain Rule Packs | [rule_packs_window.html](uxpilot/rule_packs_window.html) | `RulePacksView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| 2.7 | Settings — App Routing & Privacy | [app_routing_window.html](uxpilot/app_routing_window.html) | `AppRoutingView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| 2.8 | Settings — Local AI Engine | [local_ai_engine_window.html](uxpilot/local_ai_engine_window.html) | `LocalAIEngineView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| 2.9 | Settings — Custom Dictionary | [custom-dictionary-page.html](uxpilot/custom-dictionary-page.html) | `CustomDictionaryView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| — | Settings — Privacy & Permissions | *(none yet)* | `PrivacyPermissionsView` | **Implemented & Verified** | `Phase4SettingsTests` + `ScreenStructureTests` |
| — | Accessibility Onboarding | *(none yet)* | `AccessibilityOnboardingView` | **Implemented & Verified** | `Phase3DaemonTests` + `ScreenStructureTests` |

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
- [x] **T3.1** SwiftPM app skeleton (`WordsmithApp`), `MenuBarExtra`, `MacOSPermissionService`, and interactive `AccessibilityOnboardingView`
- [x] **T3.2** `AccessibilityMonitor` (`NSWorkspace.didActivateApplicationNotification`, hard-blocked & shielded tiers, `AXSecureTextField` auto-pause, debounced polling)
- [x] **T3.3** `TextReplacementEngine` (direct AX write primary path + atomic clipboard-preserving fallback + stale-text guard)
- [x] **T3.4** `ContextRouter` backed by `MacosConfigSchema` + temporary per-app pause state
- [x] **T3.5** Non-activating `NSPanel` overlays (`OverlayWindowController`, `StatusPillView`, `SuggestionPopoverView` `420px`, `IssueInspectorDrawerView` `360px`, `WritingOverlayView`, click-through underline panel, scoped shortcuts)
- [x] **T3.6** Interactive `MenuBarPopoverView` (`menu-bar-popup.html`)

### Phase 4 — Desktop Settings Window (`apps/macos/Settings/`)
- [x] **T4.1** Shared `220px` sidebar shell + live `Rust Engine` status card
- [x] **T4.2** Overview tab (master toggle, privacy banner, 4 KPIs with deltas, stacked Swift Charts 7-day chart, top rules, currently watching strip)
- [x] **T4.3** Rule Packs tab (live search, pack & per-rule toggles, severity legend, interactive Scratchpad + match chips)
- [x] **T4.4** App Routing tab (Accessibility & `AXSecureTextField` banner, interactive pack picker & Pause/Enable/Locked table, Add Application Override form)
- [x] **T4.5** Local AI Engine tab (Deterministic vs Hybrid radio cards, Apple Silicon/Metal/RAM progress bar, interactive model catalog controls)
- [x] **T4.6** Custom Dictionary tab (Add Entry form, live search, typed/scoped table + delete, `dictionary.toml` privacy card, one-click suggestions)
- [x] **T4.7** Privacy & Permissions tab (Accessibility status/refresh/request, hard-blocked viewer, shielded defaults, shortcuts, `~/.config/wordsmith/` path card)

### Phase 5 — Optional On-Device SLM (`crates/wtw-slm`)
- [x] **T5.1** `SlmRuntime` with hardware detection (`sysctl`), model catalog, `.gguf` header validation, lazy load / idle unload, RAM reporting (`llama-cpp` feature gated)
- [x] **T5.2** Constrained rewrite prompt builder + cancellable rewrite engine (`CancellationToken`)
- [x] **T5.3** `RewritePopoverCardView` (`⌘⇧K`)

### Phase 6 — Ecosystem Integrations
- [x] **T6.1** `crates/wtw-lsp` JSON-RPC 2.0 / LSP stdio server (`initialize`, `didOpen`, `didChange`, `didClose`, `publishDiagnostics`, `codeAction` quick-fixes)
- [x] **T6.2** `extensions/vscode` thin LSP client (`package.json`, `extension.js`)
- [x] **T6.3** `crates/wtw-wasm` JSON wrapper + `extensions/browser` MV3 content script

### Phase 7 — Verification, Profiling & Packaging
- [x] **T7.1** Cross-app QA matrix & privacy checklist (`docs/QA_MATRIX.md`) + `scripts/verify-all.sh`
- [x] **T7.2** Profiling (`scripts/profile-bench.sh`: `0.33ms` p50 @ 1k words, `1.65ms` p50 @ 5k words, `3.3M` CLI)
- [x] **T7.3** GitHub Actions CI (`.github/workflows/ci.yml`), `scripts/package-macos.sh` (`Wordsmith.app` bundle + optional codesign), and `packaging/homebrew/wordsmith.rb`

### Phase 8 — Windows 11 Support (`apps/windows`)
> Implemented from macOS; **honest verification boundary:** `wtw-core` tests (`windows_config_tests.rs`) are verified locally (`32/32` workspace tests), while native `wtw_ffi.dll`, xUnit (`Wordsmith.Core.Tests`), WinUI 3 compilation, Authenticode signing, and manual QA require a Windows 11 host or the `windows-latest` CI job.

- [x] **T8.1** `windows.toml` defaults (`MacosConfig::windows_default()`), `scripts/build-windows-ffi.ps1` (`wtw_ffi.dll` / `.lib`), and `WtwFFIBridge.cs` P/Invoke wrapper (`96f17d9`)
- [x] **T8.2** `ProcessPrivacyGuard.cs`, `UIAutomationMonitor.cs`, `NativeUIAutomationAdapter.cs` (`IUIAutomation` + `IsPassword` auto-pause), and xUnit tests (`516b42c`)
- [x] **T8.3** `TextReplacementEngine.cs`, `NativeTextReplacementBackend.cs` (`ValuePattern.SetValue` + clipboard-preserving `SendInput` fallback + stale-text guard), and xUnit tests (`31f57bd`)
- [x] **T8.4** `Win32OverlayStyles.cs` (`WS_EX_NOACTIVATE` / `WS_EX_TRANSPARENT`), `TrayHost.cs`, `OverlayWindow.xaml`, and `App.xaml` WinUI 3 shell (`9673b83`)
- [x] **T8.5** `SettingsWindow.xaml` (6-tab WinUI 3 Settings shell) + `WindowsHardwareDetector.cs` (`CUDA` / `Vulkan` / `CPU`) and xUnit tests (`e5fa85f`)
- [x] **T8.6** `windows-latest` CI job in `.github/workflows/ci.yml`, `docs/QA_MATRIX_WINDOWS.md`, `scripts/package-windows.ps1` (Authenticode signing + MSIX hooks), `packaging/winget/wordsmith.yaml`, and `apps/windows/README.md`

### Phase 9 — Multi-Language Support (Top 5 Languages)
- [x] **T9.1** Offline language detection & routing (`crates/wtw-core/src/lang.rs`, `config.language` override, `Engine::lint_auto_language`, `count_words_multilingual`) (`4a5230d`)
- [x] **T9.2** Top 5 language packs: English (`general`), Spanish (`es-general`), Mandarin Chinese (`zh-general`), Hindi (`hi-general`), French (`fr-general`) — `11` embedded packs, `59` rules (`e98c1d3`)
- [x] **T9.3** Unicode & script-aware tokenization + UTF-16 span regression tests across all 5 languages (`crates/wtw-core/tests/multilang_tests.rs`)

### Phase 10 — Optional BYOK Cloud AI APIs (Fast & Low-Cost Suggestions)
- [x] **T10.1** `crates/wtw-byok` multi-provider adapter (Gemini Flash-Lite, OpenAI mini/nano, Claude Haiku, Groq, OpenAI-compatible) + `SecretStore` trait (`InMemorySecretStore`, `EnvSecretStore`, Keychain/Credential Manager service naming) (`cc5c7d8`)
- [x] **T10.2** Cost-efficient hybrid routing (`ByokRouter`: response cache, input/output budgets, `CancelFlag`, daily spend cap, injectable `ByokTransport` keeping core zero-network by default)
- [x] **T10.3** Off-by-default `ByokPrivacyConfig`, per-app allowlist, hard refusal for `HardBlocked`/`Shielded`/password fields, and `SplitTelemetry` (`crates/wtw-byok/tests/byok_tests.rs`)

### Phase 11 — Website & Live Test Sandbox (`apps/website`)
- [x] **T11.1** Single-page showcase website (`apps/website/showcase.html`) served at `/` (with static `./packs.json` & `./release.json` fallback)
- [x] **T11.2** Full local Wordsmith web app (`apps/website/app.html`) served at `/app` backed by `wtw-sandbox` + local Ollama (`qwen3:1.7b`) in `docker-compose.yml` (Check & Fix Text, dictionary-aware polish, persistent `wtw-data` volume for config/dictionary/telemetry/history, simplified Local AI Engine, Rule Packs + Scratchpad, internal auto-refresh)
- [x] **T11.3** Static build script (`scripts/build-website.sh`) + `.github/workflows/website.yml` deploying `dist/website/` to GitHub Pages and uploading artifact for Cloudflare Pages / Vercel (wired to release tags/URLs)

---

## Change Log

| Date | Area | Change |
| :--- | :--- | :--- |
| 2026-12-21 | Docs | Created `IMPLEMENTATION_STATUS.md` as the living implementation tracker |
| 2026-12-21 | `apps/macos` (2.1) | Implemented `WritingOverlayView`, `InspectorPopoverView`, `IssueInspectorDrawerView`, `InlineHighlightedDocumentView`, `WritingOverlaySample`, `MenuBarLocalChipView`, coordinator hover/selection sync & fix actions, and `WritingOverlayTests` (18/18 passing) |
| 2026-12-22 | `wtw-core` (Phase 1) | Completed `T1.6` (`dictionary.toml`), `T1.7` (Overview `TelemetryStore`), `Engine::lint_with_context` scoped ignores + false-flag tracking, and `T1.8` verification (`11/11` tests pass, `0.31ms` p50 benchmark) |
| 2026-12-22 | `wtw-ffi` (Phase 2) | Implemented thread-safe `EngineHandle` C ABI + JSON bridge (`crates/wtw-ffi`), `scripts/build-xcframework.sh`, `WtwFFIService.swift`, `DictionaryScope` wire parity, `WtwFFIServiceTests`, and `scripts/test-ffi-swift.sh` (`14/14` Rust tests, `21/21` Swift tests, live C ABI round-trip verified) |
| 2026-12-22 | `apps/macos` (Phase 3) | Implemented `AccessibilityServices.swift` (`MacOSPermissionService`, `ContextRouter`, `AccessibilityMonitor`, `TextReplacementEngine`), `OverlayWindowController.swift`, interactive `MenuBarPopoverView`, `SuggestionPopoverView`, `AccessibilityOnboardingView`, and `Phase3DaemonTests` (`25/25` Swift tests passing) |
| 2026-12-22 | `apps/macos` (Phase 4) | Implemented interactive Settings shell + all 6 tabs (`Overview`, `Rule Packs`, `App Routing`, `Local AI Engine`, `Custom Dictionary`, `Privacy & Permissions`) and `Phase4SettingsTests` (`29/29` Swift tests passing) |
| 2026-12-22 | Phases 5–7 | Implemented `wtw-slm` + `RewritePopoverCardView` (`4174e28`), `wtw-lsp` + `extensions/vscode` + `wtw-wasm` + `extensions/browser` (`b146adb`), `docs/QA_MATRIX.md`, `verify-all.sh`, `profile-bench.sh`, `package-macos.sh`, CI workflow & Homebrew formula (`19/19` Rust, `29/29` Swift, live FFI round-trip passing) |
| 2026-12-22 | Roadmap (Phase 8) | Added Windows 11 support (`T8.1`–`T8.6`) to `PLAN.md` and `IMPLEMENTATION_STATUS.md` |
| 2026-12-22 | Docs & Roadmap (Phases 9–11) | Updated `README.md` to match current repo and added Multi-Language (`en`/`es`/`zh`/`hi`/`fr`), opt-in BYOK fast/cheap AI APIs, and `apps/website` live check sandbox to `PLAN.md`, `IMPLEMENTATION_STATUS.md`, and `README.md` |
| 2026-12-22 | Browser Sandbox (`wtw-sandbox`) | Added zero-dependency Rust HTTP sandbox server, offline-ready `apps/website/index.html`, and `scripts/run-docker-sandbox.sh` (`20/20` Rust tests passing) |
| 2026-12-22 | Full Web App & Showcase (`apps/website`) | Expanded `wtw-sandbox` with stateful REST API + `wtw-slm`; added full web app (`app.html` at `/app`) and single-page showcase site (`showcase.html` at `/`) (`21/21` Rust tests passing) |
| 2026-12-22 | Local LLM & Persistence (`wtw-sandbox`) | Integrated local Ollama (`qwen3:1.7b`), `wtw-data` volume persistence (`macos.toml`, `dictionary.toml`, `stats.json`, `history.json`), self-signed HTTPS proxy, simplified Local AI Engine, dictionary-aware Check & Fix Text, and internal auto-refresh |
| 2026-12-23 | Docker Compose & Phase 11 CI (`T11.3`) | Added unified `docker-compose.yml`, `scripts/build-website.sh`, `.github/workflows/website.yml`, static `./packs.json` & `./release.json` fallback in `showcase.html`, and fixed pack-toggle persistence in `app.html` (`30/30` Rust tests passing) |
| 2026-12-23 | Windows 11 Support (`Phase 8`, `T8.1`–`T8.6`) | Implemented `windows.toml` defaults + `windows_config_tests` (`96f17d9`), `wtw_ffi.dll` script & C# P/Invoke bridge, UIA monitor & `IsPassword` guard (`516b42c`), safe `ValuePattern`/`SendInput` replacement (`31f57bd`), Win32 `WS_EX_NOACTIVATE` overlay & tray shell (`9673b83`), 6-tab WinUI 3 Settings & CPU/Vulkan/CUDA detector (`e5fa85f`), `windows-latest` CI, QA matrix, packaging script & WinGet manifest. Pending Windows 11 / CI runtime verification. |
| 2026-12-23 | Multi-Language Support (`Phase 9`, `T9.1`–`T9.3`) | Added offline language detection & CJK/Devanagari word counting (`4a5230d`), embedded `es`/`zh`/`hi`/`fr` rule packs (`e98c1d3`, `11` packs / `59` rules), UTF-16 regression tests (`multilang_tests.rs`), and updated `showcase.html` (`37/37` Rust tests passing). |
| 2026-12-23 | Optional BYOK Cloud AI (`Phase 10`, `T10.1`–`T10.3`) | Added zero-network-by-default `crates/wtw-byok` (`cc5c7d8` + router/privacy/split telemetry): 5 fast/cheap providers, `SecretStore` trait, response cache, token budgets, cancellation, daily spend cap, off-by-default allowlist, and `byok_tests.rs` (`40/40` Rust tests passing). |
| 2026-12-23 | UI Wiring & Release Polish | Wired Phase 9 language selector (`auto`/`en`/`es`/`zh`/`hi`/`fr`) & Phase 10 BYOK controls into `wtw-sandbox` + `apps/website/app.html` (`2ab1df9`) and `MacosConfigSchema.language`; synced `README.md`; verified `verify-all.sh` (`41/41` Rust, `29/29` Swift, live C ABI round-trip) + live HTTP smoke test across all 5 languages. |
| 2026-12-24 | Production Polish & BYOK Transport | Added feature-gated `OsHttpsTransport` (`--features system-https`, stdin `curl -K -`, URL lock) + `OsKeychainSecretStore` (macOS Keychain) to `wtw-byok`; added Language & BYOK UI cards in macOS Settings (`PrivacyPermissionsView`, `LocalAIEngineView`); relaxed `wtw-ollama` healthcheck to `30s` in `docker-compose.yml`; added `docs/RELEASE_AND_HOSTING.md`; cleaned `basically` and `CLR-0219` test entries from `wtw-data`. |
| 2026-12-24 | Public Showcase & Windows 11 Wiring | Made `apps/website/showcase.html` 100% static/public-friendly with auto-detect Downloads, scrollable 4-item device roadmap, local-first SVG background, and placeholder GitHub links (`PLAN.md` Going Public Checklist). Finished Windows 11 app wiring (`TrayHost` `Shell_NotifyIconW`, `GlobalHotkeyHost`, live `App.xaml.cs` loop, Win32 clipboard fallback, `DetectNative()` GPU probing, interactive 6-tab `SettingsWindow`, `Package.appxmanifest`) and added `Wordsmith-windows-x64.zip` EXE artifact upload to `windows-latest` CI. |
| 2026-12-24 | Frictionless 1-Click Local AI (Windows + macOS) | Added zero-Docker loopback-locked `LocalOllamaClient` (`127.0.0.1:11434`, `/api/tags` probe, streaming `/api/pull` NDJSON progress) and 3-tier progressive Local AI + BYOK UI to both `apps/windows/` and `apps/macos/` (`32/32` Swift tests passing; Windows xUnit tests added). |
| 2026-12-25 | Windows CI, `v0.1.0` Release & Public Polish | Migrated Windows UIA to `Interop.UIAutomationClient` (`383d635`), fixed `MSB4062` PRI task via `microsoft/setup-msbuild@v3` + `EnableMsixTooling=true` (`a4e58bb`), added `.github/workflows/release.yml` (Windows x64 + macOS Apple Silicon), published `v0.1.0` to Releases, enabled GitHub Pages, updated Homebrew/WinGet manifests (`332f68b`), and passed secrets/path/license audit. |
| 2026-12-25 | Pre-`v1.0.0` Multi-Platform Push | Repo made **Public** (`560a291`); upgraded all Actions to Node.js 24 (`65e3f59`); wired live macOS app + `AppIcon.icns` + DMG (`4353311`, `86a2775`); added native Linux `wtw-linux` (`3012482`), macOS `Security.framework` Keychain BYOK UI (`63318be`), Windows `WindowsCredentialStore` + `WindowsByokClient` (`4db3f22`, `2ab7e26`), and switched showcase macOS link to `.dmg` (`1f1bd99`). |
| 2026-12-25 | Desktop-Only Focus (macOS, Windows, Linux) | Removed `apps/android`, `apps/ios`, mobile CI/Release jobs, mobile scripts, and `docs/QA_MATRIX_ANDROID.md` to focus exclusively on native desktop apps (**macOS**, **Windows 11**, **Linux**). |

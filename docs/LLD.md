# What'sTheWord — Low-Level Design (LLD) & Local DB Schemas

> **Scope:** Structural boilerplate for all macOS screens (`apps/macos`), aligned 1:1 with `crates/wtw-core` wire types and `uxpilot/*.html`. Zero business logic implemented yet.

---

## 1. Module & Dependency Graph

```text
WhatsTheWordApp (executable, @main)
    └── depends on ──▶ WhatsTheWordUI (library)
                          ├── Domain/Schemas.swift        (Codable + Sendable wire/DB models)
                          ├── Domain/DesignTokens.swift   (Colors, radii, widths from uxpilot/)
                          ├── Domain/Protocols.swift      (Service & store contracts)
                          ├── Services/StubServices.swift (No-op/empty stubs for boilerplate)
                          ├── State/AppCoordinator.swift  (@MainActor navigation & shared state)
                          └── Views/
                              ├── Components/SharedComponents.swift
                              ├── Overlay/{StatusPillView,SuggestionPopoverView,IssueInspectorDrawerView}.swift
                              ├── MenuBar/MenuBarPopoverView.swift
                              ├── Onboarding/AccessibilityOnboardingView.swift
                              └── Settings/
                                  ├── SettingsShellView.swift
                                  ├── OverviewView.swift
                                  ├── RulePacksView.swift
                                  ├── AppRoutingView.swift
                                  ├── LocalAIEngineView.swift
                                  ├── CustomDictionaryView.swift
                                  └── PrivacyPermissionsView.swift
```

In Phase 2, `StubServices` will be swapped for `UniFFIServices` wrapping `crates/wtw-ffi` without changing any View signatures.

---

## 2. Screen-to-Contract Wiring Matrix

| Screen / View | UXPilot Reference | Reads From `AppCoordinator` | Actions / Protocols |
| :--- | :--- | :--- | :--- |
| `StatusPillView` | [screen-overlay.html](../uxpilot/screen-overlay.html) | `diagnostics`, `activeFrontmostApp`, `config.overlay` | Toggles `isInspectorDrawerExpanded` |
| `SuggestionPopoverView` | [screen-overlay.html](../uxpilot/screen-overlay.html) | `selectedDiagnostic`, `activePackName` | `applySelectedFix()`, `ignoreSelectedIssue()`, `addSelectedToDictionary()` |
| `IssueInspectorDrawerView` | [uxpilot_code.html](../uxpilot/uxpilot_code.html) | `diagnostics`, `selectedIssueID`, `lastLintLatencyMs` | `selectIssue(_:)`, `acceptAllFixes()`, `closeInspector()` |
| `MenuBarPopoverView` | [menu-bar-popup.html](../uxpilot/menu-bar-popup.html) | `config.masterEnabled`, `activeFrontmostApp`, `packs`, `telemetry` | `toggleMaster()`, `togglePauseForCurrentApp()`, `openSettings(tab:)` |
| `SettingsShellView` | Shared sidebar | `selectedSettingsTab`, `engineVersion`, `config.masterEnabled` | Switches `SettingsTab` enum |
| `OverviewView` | [overview_page.html](../uxpilot/overview_page.html) | `telemetry`, `packs`, `appRoutes`, `config.masterEnabled` | `openSettings(tab: .rulePacks)` |
| `RulePacksView` | [rule_packs_window.html](../uxpilot/rule_packs_window.html) | `packs`, `selectedPackID`, `rulesByPack`, `scratchpadText`, `scratchpadResult` | `EngineServiceProtocol.lint(text:packIDs:)` |
| `AppRoutingView` | [app_routing_window.html](../uxpilot/app_routing_window.html) | `accessibilityGranted`, `appRoutes`, `packs` | `PermissionServiceProtocol` |
| `LocalAIEngineView` | [local_ai_engine_window.html](../uxpilot/local_ai_engine_window.html) | `config.slm`, `hardware`, `models` | `LocalAIServiceProtocol` |
| `CustomDictionaryView` | [custom-dictionary-page.html](../uxpilot/custom-dictionary-page.html) | `dictionaryEntries`, `dictionaryStats`, `appRoutes` | `DictionaryStoreProtocol` |
| `PrivacyPermissionsView` | Shared shell (no HTML yet) | `accessibilityGranted`, `config.privacy`, `config.overlay` | `PermissionServiceProtocol`, `ConfigStoreProtocol` |
| `AccessibilityOnboardingView` | First-run (no HTML yet) | `accessibilityGranted` | `requestAccessibilityPermission()` |

---

## 3. Local Storage / DB Schemas

All data lives locally under `~/.config/whats_the_word/` (zero network telemetry).

### 3.1 `macos.toml` (`MacosConfigSchema` ↔ `wtw_core::MacosConfig`)
- `master_enabled: Bool?`
- `overlay: { debounce_ms, show_floating_pill, accept_fix_shortcut, rewrite_with_slm_shortcut }`
- `privacy: { hard_blocked_bundle_ids[], shielded_bundle_ids[], ignored_bundle_ids[], enabled_shielded_bundle_ids[] }`
- `routing: { default_packs[], apps: Map<bundle_id, pack_id[]> }`
- `slm: { mode: "deterministic_only" | "hybrid_local_ai", active_model_id: String? }`
- `disabled_packs: String[]`
- `disabled_rules: String[]`

### 3.2 `dictionary.toml` (`DictionaryDocumentSchema` — target for `T1.6`)
```sql
-- Equivalent relational schema (for future SQLite migration if needed)
CREATE TABLE dictionary_entries (
    id          TEXT PRIMARY KEY,
    word        TEXT NOT NULL,
    entry_type  TEXT NOT NULL CHECK (entry_type IN ('jargon','name','brand','ignore_rule')),
    scope       TEXT NOT NULL DEFAULT 'all_apps', -- 'all_apps' or macOS bundle_id
    added_at    TEXT NOT NULL                     -- ISO-8601 date
);

CREATE TABLE dictionary_stats (
    id                   INTEGER PRIMARY KEY CHECK (id = 1),
    false_flags_avoided  INTEGER NOT NULL DEFAULT 0
);
```

### 3.3 `stats.json` (`TelemetrySnapshotSchema` — target for `T1.7`)
```sql
CREATE TABLE daily_metrics (
    day_epoch             INTEGER PRIMARY KEY,
    words_checked         INTEGER NOT NULL DEFAULT 0,
    suggestions_shown     INTEGER NOT NULL DEFAULT 0,
    suggestions_accepted  INTEGER NOT NULL DEFAULT 0,
    total_lint_us         INTEGER NOT NULL DEFAULT 0,
    lint_runs             INTEGER NOT NULL DEFAULT 0,
    p99_latency_ms        INTEGER NOT NULL DEFAULT 0,
    grammar_hits          INTEGER NOT NULL DEFAULT 0,
    clarity_hits          INTEGER NOT NULL DEFAULT 0,
    style_hits            INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE rule_hits (
    rule_id    TEXT PRIMARY KEY,
    rule_name  TEXT NOT NULL,
    category   TEXT NOT NULL CHECK (category IN ('grammar','clarity','style')),
    hit_count  INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE dismissed_terms (
    term       TEXT PRIMARY KEY,
    dismissals INTEGER NOT NULL DEFAULT 0
);
```

### 3.4 In-Memory Core Wire Models (`wtw_core` ↔ `WhatsTheWordUI`)
- `DiagnosticSchema`: `rule_id`, `rule_name`, `pack_id`, `category`, `severity`, `span`, `matched_text`, `message`, `replacement`, `suggestions`, `slm_prompt`
- `SpanSchema`: `byte_start`, `byte_end`, `utf16_start`, `utf16_end`, `line`, `column`
- `LintResultSchema`: `diagnostics`, `latency_us`, `word_count`, `active_packs`
- `PackSummarySchema`: `id`, `name`, `domain`, `version`, `description`, `always_on`, `enabled`, `rule_count`, `source`
- `RuleSummarySchema`: `id`, `name`, `pack_id`, `category`, `severity`, `message`, `enabled`, `hit_count`

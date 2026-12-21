import Foundation
import Testing
@testable import WhatsTheWordUI

@Suite("Schema Codable & Core Parity")
struct SchemaCodableTests {
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    @Test("Diagnostic matches Rust wtw-core snake_case schema")
    func diagnosticMatchesRustCoreSnakeCaseSchema() throws {
        let json = """
        {
          "rule_id": "GRM-0142",
          "rule_name": "subject-verb-we-has",
          "pack_id": "general",
          "category": "grammar",
          "severity": "error",
          "span": {
            "byte_start": 8,
            "byte_end": 14,
            "utf16_start": 8,
            "utf16_end": 14,
            "line": 2,
            "column": 1
          },
          "matched_text": "We has",
          "message": "Subject-verb agreement: 'we' takes 'have'.",
          "replacement": "We have",
          "suggestions": ["Replace with 'We have'"],
          "slm_prompt": null
        }
        """.data(using: .utf8)!

        let diag = try decoder.decode(DiagnosticSchema.self, from: json)
        #expect(diag.ruleID == "GRM-0142")
        #expect(diag.category == .grammar)
        #expect(diag.severity == .error)
        #expect(diag.span.utf16Start == 8)
        #expect(diag.span.utf16End == 14)
        #expect(diag.replacement == "We have")
        #expect(diag.slmPrompt == nil)

        let roundTrip = try encoder.encode(diag)
        let decoded = try decoder.decode(DiagnosticSchema.self, from: roundTrip)
        #expect(decoded == diag)
    }

    @Test("MacosConfig matches Rust wtw-core snake_case schema")
    func macosConfigMatchesRustCoreSnakeCaseSchema() throws {
        let json = """
        {
          "master_enabled": true,
          "overlay": {
            "debounce_ms": 250,
            "show_floating_pill": true,
            "accept_fix_shortcut": "Ctrl+Space",
            "rewrite_with_slm_shortcut": "Cmd+Shift+K"
          },
          "privacy": {
            "hard_blocked_bundle_ids": ["com.1password.1password"],
            "shielded_bundle_ids": ["com.apple.Terminal"],
            "ignored_bundle_ids": [],
            "enabled_shielded_bundle_ids": []
          },
          "routing": {
            "default_packs": ["general"],
            "apps": {
              "com.tinyspeck.slackmacgap": ["general", "chat-and-prompts"]
            }
          },
          "slm": {
            "mode": "deterministic_only",
            "active_model_id": null
          },
          "disabled_packs": [],
          "disabled_rules": []
        }
        """.data(using: .utf8)!

        let cfg = try decoder.decode(MacosConfigSchema.self, from: json)
        #expect(cfg.masterEnabled == true)
        #expect(cfg.overlay.debounceMs == 250)
        #expect(cfg.privacy.hardBlockedBundleIDs == ["com.1password.1password"])
        #expect(cfg.slm.mode == .deterministicOnly)
        #expect(cfg.routing.apps["com.tinyspeck.slackmacgap"] == ["general", "chat-and-prompts"])
    }

    @Test("DictionaryEntry schema supports typed and scoped entries")
    func dictionaryEntrySchemaSupportsTypedAndScopedEntries() throws {
        let entry = DictionaryEntrySchema(
            id: "dict-1",
            word: "SQLCipher",
            entryType: .brand,
            scope: .allApps,
            addedAt: "2026-12-12"
        )
        let data = try encoder.encode(entry)
        let decoded = try decoder.decode(DictionaryEntrySchema.self, from: data)
        #expect(decoded == entry)
        #expect(DictionaryEntryType.allCases.count == 4)
    }

    @Test("Telemetry snapshot maintains zero-network invariant")
    func telemetrySnapshotMaintainsZeroNetworkInvariant() {
        let snapshot = TelemetrySnapshotSchema.empty()
        #expect(snapshot.bytesSent == 0)
        #expect(snapshot.weeklyIssues.count == 7)
    }
}

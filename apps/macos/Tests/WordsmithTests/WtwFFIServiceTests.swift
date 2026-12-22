import Foundation
import Testing
@testable import WordsmithUI

private struct MockFFITransport: WtwFFITransport {
    func engineVersionJSON() -> String { #"{"ok":true,"data":"0.1.0"}"# }
    func lintJSON(text: String, packIDsJSON: String) -> String {
        #"{"ok":true,"data":{"diagnostics":[{"rule_id":"GRM-0142","rule_name":"subject-verb-we-has","pack_id":"general","category":"grammar","severity":"error","span":{"byte_start":0,"byte_end":6,"utf16_start":0,"utf16_end":6,"line":1,"column":1},"matched_text":"We has","message":"Use have.","replacement":"We have","suggestions":["We have"],"slm_prompt":null}],"latency_us":320,"word_count":4,"active_packs":["general"]}}"#
    }
    func lintForAppJSON(text: String, bundleID: String) -> String {
        if bundleID == "com.1password.1password" {
            return #"{"ok":true,"data":{"diagnostics":[],"latency_us":0,"word_count":0,"active_packs":[]}}"#
        }
        return lintJSON(text: text, packIDsJSON: #"["general"]"#)
    }
    func listPacksJSON() -> String {
        #"{"ok":true,"data":[{"id":"general","name":"General Prose","domain":"general","version":"0.1.0","description":"Base","always_on":true,"enabled":true,"rule_count":11,"source":"general/base.toml"}]}"#
    }
    func listRulesJSON(packID: String) -> String {
        #"{"ok":true,"data":[]}"#
    }
    func setPackEnabledJSON(packID: String, enabled: Bool) -> String {
        #"{"ok":true,"data":{"value":true}}"#
    }
    func setRuleEnabledJSON(ruleID: String, enabled: Bool) -> String {
        #"{"ok":false,"error":"rule not found"}"#
    }
    func importPackTomlJSON(toml: String, source: String) -> String {
        #"{"ok":true,"data":{"pack_id":"custom"}}"#
    }
    func getConfigJSON() -> String {
        #"{"ok":true,"data":{"master_enabled":true,"overlay":{"debounce_ms":250,"show_floating_pill":true,"accept_fix_shortcut":"Ctrl+Space","rewrite_with_slm_shortcut":"Cmd+Shift+K"},"privacy":{"hard_blocked_bundle_ids":["com.1password.1password"],"shielded_bundle_ids":[],"ignored_bundle_ids":[],"enabled_shielded_bundle_ids":[]},"routing":{"default_packs":["general"],"apps":{}},"slm":{"mode":"deterministic_only","active_model_id":null},"disabled_packs":[],"disabled_rules":[]}}"#
    }
    func setConfigJSON(configJSON: String) -> String { getConfigJSON() }
    func dictionaryListJSON() -> String {
        #"{"ok":true,"data":[{"id":"brand-all-sqlcipher","word":"SQLCipher","entry_type":"brand","scope":"all_apps","added_at":"2026-12-22"}]}"#
    }
    func dictionaryStatsJSON() -> String {
        #"{"ok":true,"data":{"total_words":1,"false_flags_avoided":4,"suggested_words":["Tauri"]}}"#
    }
    func dictionaryAddJSON(entryJSON: String) -> String { #"{"ok":true,"data":{"value":true}}"# }
    func dictionaryRemoveJSON(id: String) -> String { #"{"ok":true,"data":{"value":true}}"# }
    func telemetrySnapshotJSON(topRulesLimit: UInt32) -> String {
        #"{"ok":true,"data":{"words_checked_today":120,"words_checked_yesterday":90,"suggestions_shown":10,"suggestions_accepted":8,"avg_latency_ms":1,"p99_latency_ms":3,"bytes_sent":0,"weekly_issues":[{"day_epoch":20000,"grammar":2,"clarity":3,"style":1}],"top_rules":[["GRM-0142",12]],"suggested_dictionary_words":["Tauri"]}}"#
    }
    func recordSuggestionShownJSON(count: UInt64) -> String { #"{"ok":true,"data":{"value":true}}"# }
    func recordSuggestionAcceptedJSON(count: UInt64) -> String { #"{"ok":true,"data":{"value":true}}"# }
    func recordDismissedTermJSON(term: String) -> String { #"{"ok":true,"data":{"value":true}}"# }
}

@Suite("Phase 2 — WtwFFIService Bridge")
struct WtwFFIServiceTests {
    @Test("Decodes lint, packs, dictionary, and zero-network telemetry envelopes")
    func decodesEnvelopesCorrectly() throws {
        let service = WtwFFIService(transport: MockFFITransport())

        #expect(service.engineVersion == "0.1.0")
        #expect(service.fetchPacks().first?.id == "general")

        let lint = service.lint(text: "We has a bug.", packIDs: ["general"])
        #expect(lint.diagnostics.first?.ruleID == "GRM-0142")
        #expect(lint.latencyUs == 320)

        let blocked = service.lintForApp(text: "We has a bug.", bundleID: "com.1password.1password")
        #expect(blocked.diagnostics.isEmpty)

        let entries = service.loadEntries()
        #expect(entries.count == 1)
        #expect(entries[0].scope == .allApps)

        let stats = service.loadStats()
        #expect(stats.falseFlagsAvoided == 4)
        #expect(stats.suggestedWords == ["Tauri"])

        let snap = service.loadSnapshot()
        #expect(snap.bytesSent == 0)
        #expect(snap.wordsCheckedToday == 120)
        #expect(snap.wordsCheckedYesterday == 90)
        #expect(snap.topRules.first?.hitCount == 12)

        #expect(try service.importPackToml(toml: "", source: "custom.toml") == "custom")
    }

    @Test("Propagates FFI error envelope cleanly")
    func propagatesBridgeErrors() {
        let service = WtwFFIService(transport: MockFFITransport())
        do {
            _ = try service.setRuleEnabled(ruleID: "MISSING", enabled: false)
            Issue.record("Expected WtwFFIError.bridgeError to be thrown")
        } catch let error as WtwFFIError {
            #expect(error == .bridgeError("rule not found"))
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }

    @Test("DictionaryScope encodes and decodes matching wtw-core string format")
    func dictionaryScopeWireParity() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        let allData = try encoder.encode(DictionaryScope.allApps)
        #expect(String(data: allData, encoding: .utf8) == "\"all_apps\"")
        #expect(try decoder.decode(DictionaryScope.self, from: allData) == .allApps)

        let appScope = DictionaryScope.app(bundleID: "md.obsidian")
        let appData = try encoder.encode(appScope)
        #expect(String(data: appData, encoding: .utf8) == "\"md.obsidian\"")
        #expect(try decoder.decode(DictionaryScope.self, from: appData) == appScope)
    }
}

import Foundation
import WtwFFI
import WordsmithUI

/// Live Rust C ABI transport backed by statically linked `libwtw_ffi.a`.
/// Persists `macos.toml`, `dictionary.toml`, and `stats.json` under `configDir` (default `~/.config/wordsmith`).
final class NativeWtwFFITransport: WtwFFITransport, @unchecked Sendable {
    private let lock = NSLock()
    private let handle: OpaquePointer

    static var defaultConfigDirectory: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/.config/wordsmith"
    }

    init(configDir: String = NativeWtwFFITransport.defaultConfigDirectory) {
        try? FileManager.default.createDirectory(
            atPath: configDir,
            withIntermediateDirectories: true,
            attributes: nil
        )
        let created = configDir.withCString { cPath in
            wtw_engine_new_with_config_dir(cPath)
        } ?? wtw_engine_new()
        guard let created else {
            fatalError("Failed to initialize Wordsmith Rust engine (wtw-ffi)")
        }
        self.handle = created
    }

    deinit {
        lock.lock()
        wtw_engine_free(handle)
        lock.unlock()
    }

    private func readAndFree(_ ptr: UnsafeMutablePointer<CChar>?) -> String {
        guard let ptr else {
            return "{\"ok\":false,\"error\":\"null pointer from wtw-ffi\"}"
        }
        defer { wtw_string_free(ptr) }
        return String(cString: ptr)
    }

    func engineVersionJSON() -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_engine_version())
    }

    func lintJSON(text: String, packIDsJSON: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return text.withCString { cText in
            packIDsJSON.withCString { cPacks in
                readAndFree(wtw_lint(handle, cText, cPacks))
            }
        }
    }

    func lintForAppJSON(text: String, bundleID: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return text.withCString { cText in
            bundleID.withCString { cBundle in
                readAndFree(wtw_lint_for_app(handle, cText, cBundle))
            }
        }
    }

    func listPacksJSON() -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_list_packs(handle))
    }

    func listRulesJSON(packID: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return packID.withCString { cPack in
            readAndFree(wtw_list_rules(handle, cPack))
        }
    }

    func setPackEnabledJSON(packID: String, enabled: Bool) -> String {
        lock.lock(); defer { lock.unlock() }
        return packID.withCString { cPack in
            readAndFree(wtw_set_pack_enabled(handle, cPack, enabled))
        }
    }

    func setRuleEnabledJSON(ruleID: String, enabled: Bool) -> String {
        lock.lock(); defer { lock.unlock() }
        return ruleID.withCString { cRule in
            readAndFree(wtw_set_rule_enabled(handle, cRule, enabled))
        }
    }

    func importPackTomlJSON(toml: String, source: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return toml.withCString { cToml in
            source.withCString { cSrc in
                readAndFree(wtw_import_pack_toml(handle, cToml, cSrc))
            }
        }
    }

    func getConfigJSON() -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_get_config(handle))
    }

    func setConfigJSON(configJSON: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return configJSON.withCString { cJSON in
            readAndFree(wtw_set_config(handle, cJSON))
        }
    }

    func dictionaryListJSON() -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_dictionary_list(handle))
    }

    func dictionaryStatsJSON() -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_dictionary_stats(handle))
    }

    func dictionaryAddJSON(entryJSON: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return entryJSON.withCString { cJSON in
            readAndFree(wtw_dictionary_add(handle, cJSON))
        }
    }

    func dictionaryRemoveJSON(id: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return id.withCString { cID in
            readAndFree(wtw_dictionary_remove(handle, cID))
        }
    }

    func telemetrySnapshotJSON(topRulesLimit: UInt32) -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_telemetry_snapshot(handle, topRulesLimit))
    }

    func recordSuggestionShownJSON(count: UInt64) -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_record_suggestion_shown(handle, count))
    }

    func recordSuggestionAcceptedJSON(count: UInt64) -> String {
        lock.lock(); defer { lock.unlock() }
        return readAndFree(wtw_record_suggestion_accepted(handle, count))
    }

    func recordDismissedTermJSON(term: String) -> String {
        lock.lock(); defer { lock.unlock() }
        return term.withCString { cTerm in
            readAndFree(wtw_record_dismissed_term(handle, cTerm))
        }
    }
}

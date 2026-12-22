import Foundation

/// Envelope returned by every JSON-producing `wtw_*` C ABI function in `crates/wtw-ffi`.
public struct WtwFFIEnvelope<T: Decodable>: Decodable {
    public let ok: Bool
    public let data: T?
    public let error: String?

    public init(ok: Bool, data: T?, error: String?) {
        self.ok = ok
        self.data = data
        self.error = error
    }
}

public enum WtwFFIError: Error, Equatable, LocalizedError {
    case bridgeError(String)
    case missingPayload
    case encodingError(String)
    case decodingError(String)

    public var errorDescription: String? {
        switch self {
        case .bridgeError(let message): "FFI error: \(message)"
        case .missingPayload: "FFI returned ok=true with no data payload"
        case .encodingError(let message): "FFI encoding error: \(message)"
        case .decodingError(let message): "FFI decoding error: \(message)"
        }
    }
}

/// Wire snapshot returned by `wtw_telemetry_snapshot` (`crates/wtw-core::TelemetrySnapshot`).
public struct RawTelemetryBucket: Codable, Sendable, Equatable {
    public let dayEpoch: UInt64
    public let grammar: UInt64
    public let clarity: UInt64
    public let style: UInt64

    enum CodingKeys: String, CodingKey {
        case dayEpoch = "day_epoch"
        case grammar, clarity, style
    }
}

public struct RawTelemetrySnapshot: Codable, Sendable, Equatable {
    public let wordsCheckedToday: UInt64
    public let wordsCheckedYesterday: UInt64
    public let suggestionsShown: UInt64
    public let suggestionsAccepted: UInt64
    public let avgLatencyMs: UInt64
    public let p99LatencyMs: UInt64
    public let bytesSent: UInt64
    public let weeklyIssues: [RawTelemetryBucket]
    public let topRules: [[StringOrCount]]
    public let suggestedDictionaryWords: [String]

    enum CodingKeys: String, CodingKey {
        case wordsCheckedToday = "words_checked_today"
        case wordsCheckedYesterday = "words_checked_yesterday"
        case suggestionsShown = "suggestions_shown"
        case suggestionsAccepted = "suggestions_accepted"
        case avgLatencyMs = "avg_latency_ms"
        case p99LatencyMs = "p99_latency_ms"
        case bytesSent = "bytes_sent"
        case weeklyIssues = "weekly_issues"
        case topRules = "top_rules"
        case suggestedDictionaryWords = "suggested_dictionary_words"
    }

    public func toSchema() -> TelemetrySnapshotSchema {
        let dayLabels = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let mappedBuckets: [DailyCategoryStatsSchema] = weeklyIssues.enumerated().map { idx, bucket in
            let label = dayLabels[idx % dayLabels.count]
            return DailyCategoryStatsSchema(
                dayLabel: label,
                grammar: Int(bucket.grammar),
                clarity: Int(bucket.clarity),
                style: Int(bucket.style)
            )
        }
        let mappedRules: [RuleHitEntrySchema] = topRules.compactMap { pair in
            guard pair.count == 2,
                  case .string(let ruleID) = pair[0],
                  case .count(let hitCount) = pair[1] else {
                return nil
            }
            let category: CategorySchema = ruleID.hasPrefix("GRM") ? .grammar : (ruleID.hasPrefix("CLR") ? .clarity : .style)
            return RuleHitEntrySchema(ruleID: ruleID, ruleName: ruleID, category: category, hitCount: hitCount)
        }
        return TelemetrySnapshotSchema(
            wordsCheckedToday: wordsCheckedToday,
            wordsCheckedYesterday: wordsCheckedYesterday,
            suggestionsShown: suggestionsShown,
            suggestionsAccepted: suggestionsAccepted,
            avgLatencyMs: avgLatencyMs,
            p99LatencyMs: p99LatencyMs,
            bytesSent: bytesSent,
            weeklyIssues: mappedBuckets,
            topRules: mappedRules
        )
    }
}

public enum StringOrCount: Codable, Sendable, Equatable {
    case string(String)
    case count(UInt64)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self = .string(str)
        } else {
            self = .count(try container.decode(UInt64.self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .count(let c): try container.encode(c)
        }
    }
}

/// Abstract C ABI transport implemented by the linked `WtwFFI` static library (or mocks in unit tests).
public protocol WtwFFITransport: Sendable {
    func engineVersionJSON() -> String
    func lintJSON(text: String, packIDsJSON: String) -> String
    func lintForAppJSON(text: String, bundleID: String) -> String
    func listPacksJSON() -> String
    func listRulesJSON(packID: String) -> String
    func setPackEnabledJSON(packID: String, enabled: Bool) -> String
    func setRuleEnabledJSON(ruleID: String, enabled: Bool) -> String
    func importPackTomlJSON(toml: String, source: String) -> String
    func getConfigJSON() -> String
    func setConfigJSON(configJSON: String) -> String
    func dictionaryListJSON() -> String
    func dictionaryStatsJSON() -> String
    func dictionaryAddJSON(entryJSON: String) -> String
    func dictionaryRemoveJSON(id: String) -> String
    func telemetrySnapshotJSON(topRulesLimit: UInt32) -> String
    func recordSuggestionShownJSON(count: UInt64) -> String
    func recordSuggestionAcceptedJSON(count: UInt64) -> String
    func recordDismissedTermJSON(term: String) -> String
}

/// Typed Swift wrapper conforming to WordsmithUI's service protocols over `WtwFFITransport`.
public final class WtwFFIService:
    EngineServiceProtocol,
    ConfigStoreProtocol,
    DictionaryStoreProtocol,
    TelemetryStoreProtocol,
    @unchecked Sendable
{
    private let transport: any WtwFFITransport
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    public init(transport: any WtwFFITransport) {
        self.transport = transport
    }

    public var engineVersion: String {
        (try? decodeEnvelope(String.self, from: transport.engineVersionJSON())) ?? "unknown"
    }

    // MARK: - EngineServiceProtocol

    public func lint(text: String, packIDs: [String]) -> LintResultSchema {
        guard let packsData = try? encoder.encode(packIDs),
              let packsJSON = String(data: packsData, encoding: .utf8),
              let result = try? decodeEnvelope(LintResultSchema.self, from: transport.lintJSON(text: text, packIDsJSON: packsJSON)) else {
            return .empty
        }
        return result
    }

    public func lintForApp(text: String, bundleID: String) -> LintResultSchema {
        (try? decodeEnvelope(LintResultSchema.self, from: transport.lintForAppJSON(text: text, bundleID: bundleID))) ?? .empty
    }

    public func fetchPacks() -> [PackSummarySchema] {
        (try? decodeEnvelope([PackSummarySchema].self, from: transport.listPacksJSON())) ?? []
    }

    public func fetchRules(packID: String) -> [RuleSummarySchema] {
        (try? decodeEnvelope([RuleSummarySchema].self, from: transport.listRulesJSON(packID: packID))) ?? []
    }

    @discardableResult
    public func setPackEnabled(packID: String, enabled: Bool) throws -> Bool {
        try decodeEnvelope(BoolPayload.self, from: transport.setPackEnabledJSON(packID: packID, enabled: enabled)).value
    }

    @discardableResult
    public func setRuleEnabled(ruleID: String, enabled: Bool) throws -> Bool {
        try decodeEnvelope(BoolPayload.self, from: transport.setRuleEnabledJSON(ruleID: ruleID, enabled: enabled)).value
    }

    public func importPackToml(toml: String, source: String) throws -> String {
        try decodeEnvelope(PackIDPayload.self, from: transport.importPackTomlJSON(toml: toml, source: source)).packID
    }

    // MARK: - ConfigStoreProtocol

    public func loadConfig() -> MacosConfigSchema {
        (try? decodeEnvelope(MacosConfigSchema.self, from: transport.getConfigJSON())) ?? MacosConfigSchema()
    }

    public func saveConfig(_ config: MacosConfigSchema) {
        guard let data = try? encoder.encode(config),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        _ = transport.setConfigJSON(configJSON: json)
    }

    public func loadAppRoutes() -> [AppRouteRecord] {
        let cfg = loadConfig()
        var routes: [AppRouteRecord] = []
        for (bundleID, packs) in cfg.routing.apps.sorted(by: { $0.key < $1.key }) {
            let mode: AppPrivacyModeSchema
            if cfg.privacy.hardBlockedBundleIDs.contains(bundleID) {
                mode = .hardBlocked
            } else if cfg.privacy.shieldedBundleIDs.contains(bundleID) && !cfg.privacy.enabledShieldedBundleIDs.contains(bundleID) {
                mode = .shieldedPaused
            } else if cfg.privacy.ignoredBundleIDs.contains(bundleID) {
                mode = .paused
            } else {
                mode = .active
            }
            routes.append(
                AppRouteRecord(
                    bundleID: bundleID,
                    displayName: bundleID,
                    subtitle: bundleID,
                    mode: mode,
                    assignedPackID: packs.last
                )
            )
        }
        return routes
    }

    // MARK: - DictionaryStoreProtocol

    public func loadEntries() -> [DictionaryEntrySchema] {
        (try? decodeEnvelope([DictionaryEntrySchema].self, from: transport.dictionaryListJSON())) ?? []
    }

    public func loadStats() -> DictionaryStatsSchema {
        (try? decodeEnvelope(DictionaryStatsSchema.self, from: transport.dictionaryStatsJSON())) ?? .empty
    }

    public func addEntry(_ entry: DictionaryEntrySchema) {
        guard let data = try? encoder.encode(entry),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        _ = transport.dictionaryAddJSON(entryJSON: json)
    }

    public func removeEntry(id: String) {
        _ = transport.dictionaryRemoveJSON(id: id)
    }

    // MARK: - TelemetryStoreProtocol

    public func loadSnapshot() -> TelemetrySnapshotSchema {
        guard let raw = try? decodeEnvelope(RawTelemetrySnapshot.self, from: transport.telemetrySnapshotJSON(topRulesLimit: 5)) else {
            return .empty()
        }
        return raw.toSchema()
    }

    public func recordSuggestionShown(count: UInt64 = 1) {
        _ = transport.recordSuggestionShownJSON(count: count)
    }

    public func recordSuggestionAccepted(count: UInt64 = 1) {
        _ = transport.recordSuggestionAcceptedJSON(count: count)
    }

    public func recordDismissedTerm(_ term: String) {
        _ = transport.recordDismissedTermJSON(term: term)
    }

    // MARK: - Envelope Decoding

    public func decodeEnvelope<T: Decodable>(_ type: T.Type, from json: String) throws -> T {
        guard let data = json.data(using: .utf8) else {
            throw WtwFFIError.encodingError("non-UTF8 FFI response")
        }
        let envelope: WtwFFIEnvelope<T>
        do {
            envelope = try decoder.decode(WtwFFIEnvelope<T>.self, from: data)
        } catch {
            throw WtwFFIError.decodingError(error.localizedDescription)
        }
        guard envelope.ok else {
            throw WtwFFIError.bridgeError(envelope.error ?? "unknown error")
        }
        guard let payload = envelope.data else {
            throw WtwFFIError.missingPayload
        }
        return payload
    }

    private struct BoolPayload: Decodable {
        let value: Bool
    }

    private struct PackIDPayload: Decodable {
        let packID: String

        enum CodingKeys: String, CodingKey {
            case packID = "pack_id"
        }
    }
}

import Foundation

// MARK: - Core Rust Engine Wire Schemas (`wtw-core`)

public enum SeveritySchema: String, Codable, Sendable, CaseIterable {
    case error
    case warning
    case info
}

public enum CategorySchema: String, Codable, Sendable, CaseIterable {
    case grammar
    case clarity
    case style

    public var displayTitle: String {
        switch self {
        case .grammar: "Grammar"
        case .clarity: "Clarity"
        case .style: "Style"
        }
    }
}

public struct SpanSchema: Codable, Sendable, Equatable {
    public let byteStart: Int
    public let byteEnd: Int
    public let utf16Start: Int
    public let utf16End: Int
    public let line: Int
    public let column: Int

    enum CodingKeys: String, CodingKey {
        case byteStart = "byte_start"
        case byteEnd = "byte_end"
        case utf16Start = "utf16_start"
        case utf16End = "utf16_end"
        case line
        case column
    }

    public init(byteStart: Int, byteEnd: Int, utf16Start: Int, utf16End: Int, line: Int, column: Int) {
        self.byteStart = byteStart
        self.byteEnd = byteEnd
        self.utf16Start = utf16Start
        self.utf16End = utf16End
        self.line = line
        self.column = column
    }
}

public struct DiagnosticSchema: Codable, Sendable, Equatable, Identifiable {
    public let ruleID: String
    public let ruleName: String
    public let packID: String
    public let category: CategorySchema
    public let severity: SeveritySchema
    public let span: SpanSchema
    public let matchedText: String
    public let message: String
    public let replacement: String?
    public let suggestions: [String]
    public let slmPrompt: String?

    public var id: String { ruleID }

    enum CodingKeys: String, CodingKey {
        case ruleID = "rule_id"
        case ruleName = "rule_name"
        case packID = "pack_id"
        case category
        case severity
        case span
        case matchedText = "matched_text"
        case message
        case replacement
        case suggestions
        case slmPrompt = "slm_prompt"
    }

    public init(
        ruleID: String,
        ruleName: String,
        packID: String,
        category: CategorySchema,
        severity: SeveritySchema,
        span: SpanSchema,
        matchedText: String,
        message: String,
        replacement: String?,
        suggestions: [String],
        slmPrompt: String?
    ) {
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.packID = packID
        self.category = category
        self.severity = severity
        self.span = span
        self.matchedText = matchedText
        self.message = message
        self.replacement = replacement
        self.suggestions = suggestions
        self.slmPrompt = slmPrompt
    }
}

public struct LintResultSchema: Codable, Sendable, Equatable {
    public let diagnostics: [DiagnosticSchema]
    public let latencyUs: UInt64
    public let wordCount: Int
    public let activePacks: [String]

    enum CodingKeys: String, CodingKey {
        case diagnostics
        case latencyUs = "latency_us"
        case wordCount = "word_count"
        case activePacks = "active_packs"
    }

    public init(diagnostics: [DiagnosticSchema], latencyUs: UInt64, wordCount: Int, activePacks: [String]) {
        self.diagnostics = diagnostics
        self.latencyUs = latencyUs
        self.wordCount = wordCount
        self.activePacks = activePacks
    }

    public static let empty = LintResultSchema(diagnostics: [], latencyUs: 0, wordCount: 0, activePacks: [])
}

public struct PackSummarySchema: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let domain: String
    public let version: String
    public let description: String
    public let alwaysOn: Bool
    public var enabled: Bool
    public let ruleCount: Int
    public let source: String

    enum CodingKeys: String, CodingKey {
        case id, name, domain, version, description
        case alwaysOn = "always_on"
        case enabled
        case ruleCount = "rule_count"
        case source
    }

    public init(
        id: String,
        name: String,
        domain: String,
        version: String,
        description: String,
        alwaysOn: Bool,
        enabled: Bool,
        ruleCount: Int,
        source: String
    ) {
        self.id = id
        self.name = name
        self.domain = domain
        self.version = version
        self.description = description
        self.alwaysOn = alwaysOn
        self.enabled = enabled
        self.ruleCount = ruleCount
        self.source = source
    }
}

public struct RuleSummarySchema: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let packID: String
    public let category: CategorySchema
    public let severity: SeveritySchema
    public let message: String
    public var enabled: Bool
    public let hitCount: UInt64

    enum CodingKeys: String, CodingKey {
        case id, name
        case packID = "pack_id"
        case category, severity, message, enabled
        case hitCount = "hit_count"
    }

    public init(
        id: String,
        name: String,
        packID: String,
        category: CategorySchema,
        severity: SeveritySchema,
        message: String,
        enabled: Bool,
        hitCount: UInt64
    ) {
        self.id = id
        self.name = name
        self.packID = packID
        self.category = category
        self.severity = severity
        self.message = message
        self.enabled = enabled
        self.hitCount = hitCount
    }
}

// MARK: - `macos.toml` Config Schemas (`wtw_core::MacosConfig`)

public enum AppPrivacyModeSchema: String, Codable, Sendable, Equatable {
    case active
    case paused
    case shieldedPaused = "shielded_paused"
    case hardBlocked = "hard_blocked"

    public var displayTitle: String {
        switch self {
        case .active: "Active"
        case .paused: "Paused"
        case .shieldedPaused: "Shielded"
        case .hardBlocked: "Hard-Blocked"
        }
    }
}

public enum EngineModeSchema: String, Codable, Sendable, Equatable, CaseIterable {
    case deterministicOnly = "deterministic_only"
    case hybridLocalAI = "hybrid_local_ai"
}

public struct OverlayConfigSchema: Codable, Sendable, Equatable {
    public var debounceMs: UInt64
    public var showFloatingPill: Bool
    public var acceptFixShortcut: String
    public var rewriteWithSlmShortcut: String

    enum CodingKeys: String, CodingKey {
        case debounceMs = "debounce_ms"
        case showFloatingPill = "show_floating_pill"
        case acceptFixShortcut = "accept_fix_shortcut"
        case rewriteWithSlmShortcut = "rewrite_with_slm_shortcut"
    }

    public init(
        debounceMs: UInt64 = 250,
        showFloatingPill: Bool = true,
        acceptFixShortcut: String = "Ctrl+Space",
        rewriteWithSlmShortcut: String = "Cmd+Shift+K"
    ) {
        self.debounceMs = debounceMs
        self.showFloatingPill = showFloatingPill
        self.acceptFixShortcut = acceptFixShortcut
        self.rewriteWithSlmShortcut = rewriteWithSlmShortcut
    }
}

public struct PrivacyConfigSchema: Codable, Sendable, Equatable {
    public var hardBlockedBundleIDs: [String]
    public var shieldedBundleIDs: [String]
    public var ignoredBundleIDs: [String]
    public var enabledShieldedBundleIDs: [String]

    enum CodingKeys: String, CodingKey {
        case hardBlockedBundleIDs = "hard_blocked_bundle_ids"
        case shieldedBundleIDs = "shielded_bundle_ids"
        case ignoredBundleIDs = "ignored_bundle_ids"
        case enabledShieldedBundleIDs = "enabled_shielded_bundle_ids"
    }

    public init(
        hardBlockedBundleIDs: [String] = [],
        shieldedBundleIDs: [String] = [],
        ignoredBundleIDs: [String] = [],
        enabledShieldedBundleIDs: [String] = []
    ) {
        self.hardBlockedBundleIDs = hardBlockedBundleIDs
        self.shieldedBundleIDs = shieldedBundleIDs
        self.ignoredBundleIDs = ignoredBundleIDs
        self.enabledShieldedBundleIDs = enabledShieldedBundleIDs
    }
}

public struct RoutingConfigSchema: Codable, Sendable, Equatable {
    public var defaultPacks: [String]
    public var apps: [String: [String]]

    enum CodingKeys: String, CodingKey {
        case defaultPacks = "default_packs"
        case apps
    }

    public init(defaultPacks: [String] = ["general"], apps: [String: [String]] = [:]) {
        self.defaultPacks = defaultPacks
        self.apps = apps
    }
}

public struct SlmConfigSchema: Codable, Sendable, Equatable {
    public var mode: EngineModeSchema
    public var activeModelID: String?

    enum CodingKeys: String, CodingKey {
        case mode
        case activeModelID = "active_model_id"
    }

    public init(mode: EngineModeSchema = .deterministicOnly, activeModelID: String? = nil) {
        self.mode = mode
        self.activeModelID = activeModelID
    }
}

public struct MacosConfigSchema: Codable, Sendable, Equatable {
    public var masterEnabled: Bool?
    public var language: String?
    public var overlay: OverlayConfigSchema
    public var privacy: PrivacyConfigSchema
    public var routing: RoutingConfigSchema
    public var slm: SlmConfigSchema
    public var disabledPacks: [String]
    public var disabledRules: [String]

    enum CodingKeys: String, CodingKey {
        case masterEnabled = "master_enabled"
        case language
        case overlay, privacy, routing, slm
        case disabledPacks = "disabled_packs"
        case disabledRules = "disabled_rules"
    }

    public init(
        masterEnabled: Bool? = true,
        language: String? = nil,
        overlay: OverlayConfigSchema = OverlayConfigSchema(),
        privacy: PrivacyConfigSchema = PrivacyConfigSchema(),
        routing: RoutingConfigSchema = RoutingConfigSchema(),
        slm: SlmConfigSchema = SlmConfigSchema(),
        disabledPacks: [String] = [],
        disabledRules: [String] = []
    ) {
        self.masterEnabled = masterEnabled
        self.language = language
        self.overlay = overlay
        self.privacy = privacy
        self.routing = routing
        self.slm = slm
        self.disabledPacks = disabledPacks
        self.disabledRules = disabledRules
    }
}

// MARK: - App Routing View Schema

public struct AppRouteRecord: Codable, Sendable, Equatable, Identifiable {
    public let bundleID: String
    public let displayName: String
    public let subtitle: String
    public var mode: AppPrivacyModeSchema
    public var assignedPackID: String?
    public let isAutoMatched: Bool

    public var id: String { bundleID }

    enum CodingKeys: String, CodingKey {
        case bundleID = "bundle_id"
        case displayName = "display_name"
        case subtitle, mode
        case assignedPackID = "assigned_pack_id"
        case isAutoMatched = "is_auto_matched"
    }

    public init(
        bundleID: String,
        displayName: String,
        subtitle: String,
        mode: AppPrivacyModeSchema,
        assignedPackID: String?,
        isAutoMatched: Bool = true
    ) {
        self.bundleID = bundleID
        self.displayName = displayName
        self.subtitle = subtitle
        self.mode = mode
        self.assignedPackID = assignedPackID
        self.isAutoMatched = isAutoMatched
    }
}

// MARK: - `dictionary.toml` Schemas

public enum DictionaryEntryType: String, Codable, Sendable, CaseIterable {
    case jargon
    case name
    case brand
    case ignoreRule = "ignore_rule"

    public var displayTitle: String {
        switch self {
        case .jargon: "Jargon"
        case .name: "Name"
        case .brand: "Brand"
        case .ignoreRule: "Ignore rule"
        }
    }
}

public enum DictionaryScope: Codable, Sendable, Equatable, Hashable {
    case allApps
    case app(bundleID: String)

    public var displayTitle: String {
        switch self {
        case .allApps: "All apps"
        case .app(let bundleID): bundleID
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty || raw.caseInsensitiveCompare("all_apps") == .orderedSame {
            self = .allApps
        } else {
            self = .app(bundleID: raw)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .allApps:
            try container.encode("all_apps")
        case .app(let bundleID):
            try container.encode(bundleID)
        }
    }
}

public struct DictionaryEntrySchema: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let word: String
    public let entryType: DictionaryEntryType
    public let scope: DictionaryScope
    public let addedAt: String

    enum CodingKeys: String, CodingKey {
        case id, word
        case entryType = "entry_type"
        case scope
        case addedAt = "added_at"
    }

    public init(
        id: String,
        word: String,
        entryType: DictionaryEntryType,
        scope: DictionaryScope,
        addedAt: String
    ) {
        self.id = id
        self.word = word
        self.entryType = entryType
        self.scope = scope
        self.addedAt = addedAt
    }
}

public struct DictionaryStatsSchema: Codable, Sendable, Equatable {
    public let totalWords: Int
    public let falseFlagsAvoided: UInt64
    public let suggestedWords: [String]

    enum CodingKeys: String, CodingKey {
        case totalWords = "total_words"
        case falseFlagsAvoided = "false_flags_avoided"
        case suggestedWords = "suggested_words"
    }

    public init(totalWords: Int, falseFlagsAvoided: UInt64, suggestedWords: [String]) {
        self.totalWords = totalWords
        self.falseFlagsAvoided = falseFlagsAvoided
        self.suggestedWords = suggestedWords
    }

    public static let empty = DictionaryStatsSchema(totalWords: 0, falseFlagsAvoided: 0, suggestedWords: [])
}

// MARK: - `stats.json` / Overview Telemetry Schemas

public struct DailyCategoryStatsSchema: Codable, Sendable, Equatable, Identifiable {
    public let dayLabel: String
    public let grammar: Int
    public let clarity: Int
    public let style: Int

    public var id: String { dayLabel }

    enum CodingKeys: String, CodingKey {
        case dayLabel = "day_label"
        case grammar, clarity, style
    }

    public init(dayLabel: String, grammar: Int, clarity: Int, style: Int) {
        self.dayLabel = dayLabel
        self.grammar = grammar
        self.clarity = clarity
        self.style = style
    }
}

public struct RuleHitEntrySchema: Codable, Sendable, Equatable, Identifiable {
    public let ruleID: String
    public let ruleName: String
    public let category: CategorySchema
    public let hitCount: UInt64

    public var id: String { ruleID }

    enum CodingKeys: String, CodingKey {
        case ruleID = "rule_id"
        case ruleName = "rule_name"
        case category
        case hitCount = "hit_count"
    }

    public init(ruleID: String, ruleName: String, category: CategorySchema, hitCount: UInt64) {
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.category = category
        self.hitCount = hitCount
    }
}

public struct TelemetrySnapshotSchema: Codable, Sendable, Equatable {
    public let wordsCheckedToday: UInt64
    public let wordsCheckedYesterday: UInt64
    public let suggestionsShown: UInt64
    public let suggestionsAccepted: UInt64
    public let avgLatencyMs: UInt64
    public let p99LatencyMs: UInt64
    public let bytesSent: UInt64
    public let weeklyIssues: [DailyCategoryStatsSchema]
    public let topRules: [RuleHitEntrySchema]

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
    }

    public init(
        wordsCheckedToday: UInt64,
        wordsCheckedYesterday: UInt64,
        suggestionsShown: UInt64,
        suggestionsAccepted: UInt64,
        avgLatencyMs: UInt64,
        p99LatencyMs: UInt64,
        bytesSent: UInt64 = 0,
        weeklyIssues: [DailyCategoryStatsSchema],
        topRules: [RuleHitEntrySchema]
    ) {
        self.wordsCheckedToday = wordsCheckedToday
        self.wordsCheckedYesterday = wordsCheckedYesterday
        self.suggestionsShown = suggestionsShown
        self.suggestionsAccepted = suggestionsAccepted
        self.avgLatencyMs = avgLatencyMs
        self.p99LatencyMs = p99LatencyMs
        self.bytesSent = bytesSent
        self.weeklyIssues = weeklyIssues
        self.topRules = topRules
    }

    public static func empty() -> TelemetrySnapshotSchema {
        let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return TelemetrySnapshotSchema(
            wordsCheckedToday: 0,
            wordsCheckedYesterday: 0,
            suggestionsShown: 0,
            suggestionsAccepted: 0,
            avgLatencyMs: 0,
            p99LatencyMs: 0,
            bytesSent: 0,
            weeklyIssues: days.map { DailyCategoryStatsSchema(dayLabel: $0, grammar: 0, clarity: 0, style: 0) },
            topRules: []
        )
    }
}

// MARK: - Local AI Engine Schemas

public enum LocalModelStateSchema: Sendable, Equatable {
    case notDownloaded
    case downloading(progress: Double)
    case downloaded
    case loaded
}

public struct LocalModelDescriptor: Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let quantization: String
    public let diskSizeLabel: String
    public let estimatedSpeedLabel: String?
    public let useCase: String
    public var state: LocalModelStateSchema

    public init(
        id: String,
        displayName: String,
        quantization: String,
        diskSizeLabel: String,
        estimatedSpeedLabel: String?,
        useCase: String,
        state: LocalModelStateSchema
    ) {
        self.id = id
        self.displayName = displayName
        self.quantization = quantization
        self.diskSizeLabel = diskSizeLabel
        self.estimatedSpeedLabel = estimatedSpeedLabel
        self.useCase = useCase
        self.state = state
    }
}

public struct HardwareProfileSchema: Sendable, Equatable {
    public let chipFamily: String
    public let unifiedMemoryGB: Int
    public let metalAvailable: Bool
    public let modelRamUsedGB: Double

    public init(
        chipFamily: String,
        unifiedMemoryGB: Int,
        metalAvailable: Bool,
        modelRamUsedGB: Double
    ) {
        self.chipFamily = chipFamily
        self.unifiedMemoryGB = unifiedMemoryGB
        self.metalAvailable = metalAvailable
        self.modelRamUsedGB = modelRamUsedGB
    }

    public static let unknown = HardwareProfileSchema(
        chipFamily: "Apple Silicon",
        unifiedMemoryGB: 0,
        metalAvailable: false,
        modelRamUsedGB: 0
    )
}

// MARK: - Navigation Tabs (Shared Settings Shell)

public enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case overview
    case rulePacks
    case appRouting
    case localAI
    case customDictionary
    case privacyPermissions

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overview: "Overview"
        case .rulePacks: "Rule Packs"
        case .appRouting: "App Routing"
        case .localAI: "Local AI Engine"
        case .customDictionary: "Custom Dictionary"
        case .privacyPermissions: "Privacy & Permissions"
        }
    }

    public var systemImage: String {
        switch self {
        case .overview: "gauge.with.dots.needle.67percent"
        case .rulePacks: "square.stack.3d.up"
        case .appRouting: "arrow.triangle.branch"
        case .localAI: "cpu"
        case .customDictionary: "book"
        case .privacyPermissions: "shield.lefthalf.filled"
        }
    }
}

import Foundation

/// Contract implemented by the `wtw-ffi` bridge in Phase 2.
public protocol EngineServiceProtocol: Sendable {
    var engineVersion: String { get }
    func lint(text: String, packIDs: [String]) -> LintResultSchema
    func fetchPacks() -> [PackSummarySchema]
    func fetchRules(packID: String) -> [RuleSummarySchema]
}

/// Contract for persisting `~/.config/whats_the_word/macos.toml`.
public protocol ConfigStoreProtocol: Sendable {
    func loadConfig() -> MacosConfigSchema
    func saveConfig(_ config: MacosConfigSchema)
    func loadAppRoutes() -> [AppRouteRecord]
}

/// Contract for persisting `~/.config/whats_the_word/dictionary.toml`.
public protocol DictionaryStoreProtocol: Sendable {
    func loadEntries() -> [DictionaryEntrySchema]
    func loadStats() -> DictionaryStatsSchema
    func addEntry(_ entry: DictionaryEntrySchema)
    func removeEntry(id: String)
}

/// Contract for local-only metrics (`stats.json` / future SQLite).
public protocol TelemetryStoreProtocol: Sendable {
    func loadSnapshot() -> TelemetrySnapshotSchema
}

/// Contract for macOS Accessibility permission checks (`AXIsProcessTrustedWithOptions`).
public protocol PermissionServiceProtocol: Sendable {
    func isAccessibilityTrusted() -> Bool
    func requestAccessibilityPermission()
}

/// Contract for `wtw-slm` (`llama.cpp` + Metal) hardware & model catalog.
public protocol LocalAIServiceProtocol: Sendable {
    func detectHardware() -> HardwareProfileSchema
    func listModels() -> [LocalModelDescriptor]
}

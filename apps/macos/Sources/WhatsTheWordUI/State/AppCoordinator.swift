import Foundation
import SwiftUI

/// Single source of navigation and shared contract state connecting all macOS screens.
@MainActor
public final class AppCoordinator: ObservableObject {
    // MARK: - Dependencies (Swappable in Phase 2 for UniFFI / AX / SLM)
    public let engineService: any EngineServiceProtocol
    public let configStore: any ConfigStoreProtocol
    public let dictionaryStore: any DictionaryStoreProtocol
    public let telemetryStore: any TelemetryStoreProtocol
    public let permissionService: any PermissionServiceProtocol
    public let localAIService: any LocalAIServiceProtocol

    // MARK: - Navigation & Overlay State
    @Published public var selectedSettingsTab: SettingsTab = .overview
    @Published public var isSettingsWindowPresented = false
    @Published public var isOnboardingPresented = false
    @Published public var isInspectorDrawerExpanded = false
    @Published public var isPopoverPresented = false
    @Published public var selectedIssueID: String?

    // MARK: - Connected Domain State
    @Published public var config: MacosConfigSchema
    @Published public var packs: [PackSummarySchema] = []
    @Published public var selectedPackID: String?
    @Published public var rulesByPack: [String: [RuleSummarySchema]] = [:]
    @Published public var appRoutes: [AppRouteRecord] = []
    @Published public var activeFrontmostApp: AppRouteRecord?
    @Published public var diagnostics: [DiagnosticSchema] = []
    @Published public var lastLintLatencyMs: UInt64 = 0
    @Published public var scratchpadText = ""
    @Published public var scratchpadResult: LintResultSchema = .empty
    @Published public var dictionaryEntries: [DictionaryEntrySchema] = []
    @Published public var dictionaryStats: DictionaryStatsSchema = .empty
    @Published public var telemetry: TelemetrySnapshotSchema = .empty()
    @Published public var hardware: HardwareProfileSchema = .unknown
    @Published public var models: [LocalModelDescriptor] = []
    @Published public var accessibilityGranted = false

    public init(
        engineService: any EngineServiceProtocol,
        configStore: any ConfigStoreProtocol,
        dictionaryStore: any DictionaryStoreProtocol,
        telemetryStore: any TelemetryStoreProtocol,
        permissionService: any PermissionServiceProtocol,
        localAIService: any LocalAIServiceProtocol
    ) {
        self.engineService = engineService
        self.configStore = configStore
        self.dictionaryStore = dictionaryStore
        self.telemetryStore = telemetryStore
        self.permissionService = permissionService
        self.localAIService = localAIService
        self.config = configStore.loadConfig()
    }

    public static func makeStub() -> AppCoordinator {
        AppCoordinator(
            engineService: StubEngineService(),
            configStore: StubConfigStore(),
            dictionaryStore: StubDictionaryStore(),
            telemetryStore: StubTelemetryStore(),
            permissionService: StubPermissionService(),
            localAIService: StubLocalAIService()
        )
    }

    /// Loads initial snapshot from connected protocols (no real I/O in stub mode).
    public func bootstrap() {
        config = configStore.loadConfig()
        packs = engineService.fetchPacks()
        selectedPackID = selectedPackID ?? packs.first?.id
        if let packID = selectedPackID {
            rulesByPack[packID] = engineService.fetchRules(packID: packID)
        }
        appRoutes = configStore.loadAppRoutes()
        activeFrontmostApp = appRoutes.first(where: { $0.mode == .active })
        dictionaryEntries = dictionaryStore.loadEntries()
        dictionaryStats = dictionaryStore.loadStats()
        telemetry = telemetryStore.loadSnapshot()
        hardware = localAIService.detectHardware()
        models = localAIService.listModels()
        accessibilityGranted = permissionService.isAccessibilityTrusted()
    }

    // MARK: - Computed Connections Across Screens

    public var selectedDiagnostic: DiagnosticSchema? {
        diagnostics.first(where: { $0.id == selectedIssueID }) ?? diagnostics.first
    }

    public var selectedPack: PackSummarySchema? {
        packs.first(where: { $0.id == selectedPackID })
    }

    public var availableDictionaryScopes: [DictionaryScope] {
        [.allApps] + appRoutes
            .filter { $0.mode != .hardBlocked }
            .map { .app(bundleID: $0.bundleID) }
    }

    // MARK: - Navigation & Action Stubs (Zero Business Logic)

    public func openSettings(tab: SettingsTab) {
        selectedSettingsTab = tab
        isSettingsWindowPresented = true
    }

    public func toggleInspectorDrawer() {
        isInspectorDrawerExpanded.toggle()
    }

    public func closeInspectorDrawer() {
        isInspectorDrawerExpanded = false
        selectedIssueID = nil
    }

    public func selectIssue(id: String?) {
        selectedIssueID = id
    }

    public func requestAccessibilityPermission() {
        permissionService.requestAccessibilityPermission()
    }

    public func toggleMasterChecking() {
        // Wired in Phase 3
    }

    public func togglePauseForCurrentApp() {
        // Wired in Phase 3
    }

    public func applySelectedFix() {
        // Wired in Phase 3
    }

    public func ignoreSelectedIssue() {
        // Wired in Phase 3
    }

    public func acceptAllFixes() {
        // Wired in Phase 3
    }

    public func addSelectedToDictionary() {
        // Wired in Phase 3 -> dictionaryStore.addEntry(...)
    }
}

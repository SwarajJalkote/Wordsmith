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
    @Published public var hoveredIssueID: String?
    @Published public var overlayDocumentTitle = ""
    @Published public var overlayRecipientLine = ""
    @Published public var overlayText = ""
    @Published public var overlayAnchorFrames: [String: CGRect] = [:]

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
        if let selectedIssueID {
            return diagnostics.first(where: { $0.id == selectedIssueID })
        }
        return nil
    }

    public var primaryDiagnostic: DiagnosticSchema? {
        selectedDiagnostic ?? diagnostics.first
    }

    public var grammarDiagnosticCount: Int {
        diagnostics.filter { $0.category == .grammar }.count
    }

    public var clarityDiagnosticCount: Int {
        diagnostics.filter { $0.category == .clarity }.count
    }

    public var styleDiagnosticCount: Int {
        diagnostics.filter { $0.category == .style }.count
    }

    public var selectedPack: PackSummarySchema? {
        packs.first(where: { $0.id == selectedPackID })
    }

    public var availableDictionaryScopes: [DictionaryScope] {
        [.allApps] + appRoutes
            .filter { $0.mode != .hardBlocked }
            .map { .app(bundleID: $0.bundleID) }
    }

    // MARK: - Navigation & Overlay Actions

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
        hoveredIssueID = nil
        isPopoverPresented = false
    }

    public func selectIssue(id: String?) {
        selectedIssueID = id
        isPopoverPresented = (id != nil)
    }

    public func setHoveredIssue(id: String?) {
        hoveredIssueID = id
    }

    public func updateOverlayAnchorFrames(_ frames: [String: CGRect]) {
        overlayAnchorFrames = frames
    }

    public func activeAnchorFrame() -> CGRect {
        guard let selectedIssueID else { return .zero }
        return overlayAnchorFrames[selectedIssueID] ?? .zero
    }

    public func handleOverlayEscape() {
        if selectedIssueID != nil || isPopoverPresented {
            selectedIssueID = nil
            hoveredIssueID = nil
            isPopoverPresented = false
        } else {
            closeInspectorDrawer()
        }
    }

    public func loadWritingOverlaySample() {
        overlayDocumentTitle = WritingOverlaySample.documentTitle
        overlayRecipientLine = WritingOverlaySample.recipientLine
        overlayText = WritingOverlaySample.bodyText
        diagnostics = WritingOverlaySample.makeDiagnostics(in: overlayText)
        lastLintLatencyMs = WritingOverlaySample.sampleLatencyMs
        isInspectorDrawerExpanded = true
        selectIssue(id: diagnostics.first?.id)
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
        guard let target = selectedDiagnostic ?? diagnostics.first else { return }
        applyFix(for: target.id)
    }

    public func applyFix(for issueID: String) {
        guard let index = diagnostics.firstIndex(where: { $0.id == issueID }) else { return }
        let target = diagnostics[index]
        guard let replacement = target.replacement else { return }

        if !overlayText.isEmpty, let range = stringRange(for: target.span, in: overlayText) {
            let oldByteLen = target.span.byteEnd - target.span.byteStart
            let newByteLen = replacement.utf8.count
            let byteDelta = newByteLen - oldByteLen

            let oldUtf16Len = target.span.utf16End - target.span.utf16Start
            let newUtf16Len = replacement.utf16.count
            let utf16Delta = newUtf16Len - oldUtf16Len

            overlayText.replaceSubrange(range, with: replacement)
            diagnostics.remove(at: index)

            if byteDelta != 0 || utf16Delta != 0 {
                diagnostics = diagnostics.map { diag in
                    guard diag.span.byteStart >= target.span.byteEnd else { return diag }
                    let shifted = SpanSchema(
                        byteStart: diag.span.byteStart + byteDelta,
                        byteEnd: diag.span.byteEnd + byteDelta,
                        utf16Start: diag.span.utf16Start + utf16Delta,
                        utf16End: diag.span.utf16End + utf16Delta,
                        line: diag.span.line,
                        column: diag.span.column
                    )
                    return DiagnosticSchema(
                        ruleID: diag.ruleID,
                        ruleName: diag.ruleName,
                        packID: diag.packID,
                        category: diag.category,
                        severity: diag.severity,
                        span: shifted,
                        matchedText: diag.matchedText,
                        message: diag.message,
                        replacement: diag.replacement,
                        suggestions: diag.suggestions,
                        slmPrompt: diag.slmPrompt
                    )
                }
            }
        } else {
            diagnostics.remove(at: index)
        }

        if hoveredIssueID == issueID {
            hoveredIssueID = nil
        }

        if diagnostics.isEmpty {
            selectedIssueID = nil
            isPopoverPresented = false
        } else {
            let nextIndex = min(index, diagnostics.count - 1)
            selectedIssueID = diagnostics[nextIndex].id
            isPopoverPresented = true
        }
    }

    public func ignoreSelectedIssue() {
        guard let targetID = selectedIssueID ?? diagnostics.first?.id else { return }
        ignoreIssue(id: targetID)
    }

    public func ignoreIssue(id issueID: String) {
        guard let index = diagnostics.firstIndex(where: { $0.id == issueID }) else { return }
        diagnostics.remove(at: index)
        if hoveredIssueID == issueID {
            hoveredIssueID = nil
        }
        if diagnostics.isEmpty {
            selectedIssueID = nil
            isPopoverPresented = false
        } else {
            let nextIndex = min(index, diagnostics.count - 1)
            selectedIssueID = diagnostics[nextIndex].id
            isPopoverPresented = true
        }
    }

    public func acceptAllFixes() {
        let fixable = diagnostics
            .filter { $0.replacement != nil }
            .sorted { $0.span.byteStart > $1.span.byteStart }

        for diag in fixable {
            guard let replacement = diag.replacement else { continue }
            if !overlayText.isEmpty, let range = stringRange(for: diag.span, in: overlayText) {
                overlayText.replaceSubrange(range, with: replacement)
            }
        }

        diagnostics.removeAll { $0.replacement != nil }
        hoveredIssueID = nil
        selectedIssueID = diagnostics.first?.id
        isPopoverPresented = (selectedIssueID != nil)
    }

    public func addSelectedToDictionary() {
        // Wired in Phase 3 -> dictionaryStore.addEntry(...)
    }

    private func stringRange(for span: SpanSchema, in text: String) -> Range<String.Index>? {
        let utf8 = text.utf8
        guard span.byteStart >= 0,
              span.byteEnd >= span.byteStart,
              span.byteEnd <= utf8.count else {
            return nil
        }
        let start = utf8.index(utf8.startIndex, offsetBy: span.byteStart)
        let end = utf8.index(utf8.startIndex, offsetBy: span.byteEnd)
        return start..<end
    }
}

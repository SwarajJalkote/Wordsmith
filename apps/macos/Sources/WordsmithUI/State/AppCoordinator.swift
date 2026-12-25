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
    public let contextRouter: ContextRouter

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

    // MARK: - Phase 4 Settings Form State (no @State macros needed on CLT)
    @Published public var ruleSearchQuery = ""
    @Published public var dictionarySearchQuery = ""
    @Published public var newDictionaryWord = ""
    @Published public var newDictionaryType: DictionaryEntryType = .jargon
    @Published public var newDictionaryScope: DictionaryScope = .allApps
    @Published public var newOverrideBundleID = ""
    @Published public var newOverrideDisplayName = ""
    @Published public var statusFeedbackMessage: String?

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
    /// Off-by-default BYOK cloud AI policy (API keys live in macOS Keychain `com.wordsmith.byok`, never in `macos.toml`).
    @Published public var byokEnabled = false
    @Published public var byokProvider = "gemini_flash_lite" {
        didSet { refreshByokKeyStatus() }
    }
    @Published public var byokKeyInput = ""
    @Published public var byokKeySaved = false
    @Published public var byokStatusLabel = "No key stored · Local: 0 bytes sent"
    public let byokSecretStore: any ByokSecretStoreProtocol
    /// Zero-Docker local Ollama auto-detection & 1-click pull state.
    @Published public var ollamaStatus: OllamaStatusSnapshot = .checking
    @Published public var ollamaPulling = false
    @Published public var ollamaPullFraction: Double = 0
    @Published public var ollamaPullLabel = ""

    public init(
        engineService: any EngineServiceProtocol,
        configStore: any ConfigStoreProtocol,
        dictionaryStore: any DictionaryStoreProtocol,
        telemetryStore: any TelemetryStoreProtocol,
        permissionService: any PermissionServiceProtocol,
        localAIService: any LocalAIServiceProtocol,
        byokSecretStore: any ByokSecretStoreProtocol = MacosKeychainSecretStore()
    ) {
        self.engineService = engineService
        self.configStore = configStore
        self.dictionaryStore = dictionaryStore
        self.telemetryStore = telemetryStore
        self.permissionService = permissionService
        self.localAIService = localAIService
        self.byokSecretStore = byokSecretStore
        let loaded = configStore.loadConfig()
        self.config = loaded
        self.contextRouter = ContextRouter(config: loaded)
    }

    public static func makeStub() -> AppCoordinator {
        AppCoordinator(
            engineService: StubEngineService(),
            configStore: StubConfigStore(),
            dictionaryStore: StubDictionaryStore(),
            telemetryStore: StubTelemetryStore(),
            permissionService: StubPermissionService(),
            localAIService: StubLocalAIService(),
            byokSecretStore: InMemoryByokSecretStore()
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
        refreshByokKeyStatus()
    }

    public func refreshByokKeyStatus() {
        let saved = byokSecretStore.hasKey(provider: byokProvider)
        byokKeySaved = saved
        byokStatusLabel = saved
            ? "Key saved in macOS Keychain"
            : "No key stored · Local: 0 bytes sent"
    }

    public func saveByokKey() {
        let trimmed = byokKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try byokSecretStore.setKey(provider: byokProvider, secret: trimmed)
            byokKeyInput = ""
            refreshByokKeyStatus()
        } catch {
            byokStatusLabel = "Keychain error: \(error.localizedDescription)"
        }
    }

    public func removeByokKey() {
        _ = byokSecretStore.deleteKey(provider: byokProvider)
        refreshByokKeyStatus()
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
        accessibilityGranted = permissionService.isAccessibilityTrusted()
    }

    public func refreshAccessibilityStatus() {
        accessibilityGranted = permissionService.isAccessibilityTrusted()
    }

    public func toggleMasterChecking() {
        let current = config.masterEnabled ?? true
        config.masterEnabled = !current
        contextRouter.updateConfig(config)
        configStore.saveConfig(config)
    }

    public func togglePauseForCurrentApp() {
        guard let current = activeFrontmostApp else { return }
        toggleAppMode(bundleID: current.bundleID)
    }

    public func selectQuickPack(_ packID: String) {
        selectedPackID = packID
        rulesByPack[packID] = engineService.fetchRules(packID: packID)
        if let current = activeFrontmostApp, current.mode != .hardBlocked {
            assignPack(packID, forBundleID: current.bundleID)
        }
    }

    public func assignPack(_ packID: String, forBundleID bundleID: String) {
        guard let idx = appRoutes.firstIndex(where: { $0.bundleID == bundleID }),
              appRoutes[idx].mode != .hardBlocked else { return }
        appRoutes[idx].assignedPackID = packID
        if activeFrontmostApp?.bundleID == bundleID {
            activeFrontmostApp = appRoutes[idx]
        }
        config.routing.apps[bundleID] = packID == "general" ? ["general"] : ["general", packID]
        contextRouter.updateConfig(config)
        configStore.saveConfig(config)
    }

    public func toggleAppMode(bundleID: String) {
        guard let idx = appRoutes.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        guard appRoutes[idx].mode != .hardBlocked else { return }

        if appRoutes[idx].mode == .shieldedPaused {
            appRoutes[idx].mode = .active
            if !config.privacy.enabledShieldedBundleIDs.contains(bundleID) {
                config.privacy.enabledShieldedBundleIDs.append(bundleID)
            }
            contextRouter.setTemporarilyPaused(false, bundleID: bundleID)
        } else if appRoutes[idx].mode == .active {
            appRoutes[idx].mode = .paused
            if !config.privacy.ignoredBundleIDs.contains(bundleID) {
                config.privacy.ignoredBundleIDs.append(bundleID)
            }
            contextRouter.setTemporarilyPaused(true, bundleID: bundleID)
        } else {
            appRoutes[idx].mode = .active
            config.privacy.ignoredBundleIDs.removeAll { $0 == bundleID }
            contextRouter.setTemporarilyPaused(false, bundleID: bundleID)
        }

        if activeFrontmostApp?.bundleID == bundleID {
            activeFrontmostApp = appRoutes[idx]
        }
        contextRouter.updateConfig(config)
        configStore.saveConfig(config)
    }

    public func addApplicationOverride(bundleID: String, displayName: String, packID: String) {
        let trimmedID = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { return }
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = name.isEmpty ? trimmedID : name
        if let idx = appRoutes.firstIndex(where: { $0.bundleID == trimmedID }) {
            if appRoutes[idx].mode != .hardBlocked {
                appRoutes[idx].assignedPackID = packID
            }
        } else {
            let mode: AppPrivacyModeSchema = contextRouter.isHardBlocked(bundleID: trimmedID) ? .hardBlocked : .active
            appRoutes.append(
                AppRouteRecord(
                    bundleID: trimmedID,
                    displayName: resolvedName,
                    subtitle: trimmedID,
                    mode: mode,
                    assignedPackID: mode == .hardBlocked ? nil : packID,
                    isAutoMatched: false
                )
            )
        }
        if !contextRouter.isHardBlocked(bundleID: trimmedID) {
            config.routing.apps[trimmedID] = packID == "general" ? ["general"] : ["general", packID]
            contextRouter.updateConfig(config)
            configStore.saveConfig(config)
        }
        newOverrideBundleID = ""
        newOverrideDisplayName = ""
    }

    // MARK: - Rule Packs & Scratchpad (Phase 4)

    public func selectPack(id: String) {
        selectedPackID = id
        if rulesByPack[id] == nil {
            rulesByPack[id] = engineService.fetchRules(packID: id)
        }
        refreshScratchpad()
    }

    public func setPackEnabled(packID: String, enabled: Bool) {
        guard let idx = packs.firstIndex(where: { $0.id == packID }) else { return }
        packs[idx].enabled = enabled
        if enabled {
            config.disabledPacks.removeAll { $0 == packID }
        } else if !config.disabledPacks.contains(packID) {
            config.disabledPacks.append(packID)
        }
        contextRouter.updateConfig(config)
        configStore.saveConfig(config)
        refreshScratchpad()
    }

    public func setRuleEnabled(packID: String, ruleID: String, enabled: Bool) {
        if var rules = rulesByPack[packID], let idx = rules.firstIndex(where: { $0.id == ruleID }) {
            rules[idx].enabled = enabled
            rulesByPack[packID] = rules
        }
        if enabled {
            config.disabledRules.removeAll { $0 == ruleID }
        } else if !config.disabledRules.contains(ruleID) {
            config.disabledRules.append(ruleID)
        }
        configStore.saveConfig(config)
        refreshScratchpad()
    }

    public func refreshScratchpad() {
        let activeIDs = packs.filter(\.enabled).map(\.id)
        scratchpadResult = engineService.lint(text: scratchpadText, packIDs: activeIDs)
    }

    // MARK: - Dictionary Actions (Phase 3 & 4)

    public func addDictionaryEntry(
        word: String,
        entryType: DictionaryEntryType,
        scope: DictionaryScope
    ) {
        let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let exists = dictionaryEntries.contains {
            $0.word.caseInsensitiveCompare(trimmed) == .orderedSame
                && $0.entryType == entryType
                && $0.scope == scope
        }
        guard !exists else { return }

        let entry = DictionaryEntrySchema(
            id: "\(entryType.rawValue)-\(UUID().uuidString.prefix(8))",
            word: trimmed,
            entryType: entryType,
            scope: scope,
            addedAt: Self.isoToday()
        )
        dictionaryEntries.insert(entry, at: 0)
        dictionaryStore.addEntry(entry)
        dictionaryStats = DictionaryStatsSchema(
            totalWords: dictionaryEntries.count,
            falseFlagsAvoided: dictionaryStats.falseFlagsAvoided,
            suggestedWords: dictionaryStats.suggestedWords.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        )
        newDictionaryWord = ""
    }

    public func removeDictionaryEntry(id: String) {
        dictionaryEntries.removeAll { $0.id == id }
        dictionaryStore.removeEntry(id: id)
        dictionaryStats = DictionaryStatsSchema(
            totalWords: dictionaryEntries.count,
            falseFlagsAvoided: dictionaryStats.falseFlagsAvoided,
            suggestedWords: dictionaryStats.suggestedWords
        )
    }

    public func acceptSuggestedWord(_ word: String) {
        addDictionaryEntry(word: word, entryType: .brand, scope: .allApps)
    }

    public func addSelectedToDictionary() {
        guard let diag = selectedDiagnostic ?? diagnostics.first else { return }
        addDictionaryEntry(word: diag.matchedText, entryType: .jargon, scope: .allApps)
        ignoreIssue(id: diag.id)
    }

    // MARK: - Local AI Mode & Model Actions (Phase 4)

    public func setEngineMode(_ mode: EngineModeSchema) {
        config.slm.mode = mode
        configStore.saveConfig(config)
    }

    public func setLanguage(_ code: String?) {
        let trimmed = code?.trimmingCharacters(in: .whitespacesAndNewlines)
        config.language = (trimmed == nil || trimmed == "" || trimmed == "auto") ? nil : trimmed
        contextRouter.updateConfig(config)
        configStore.saveConfig(config)
    }

    public func refreshOllamaStatus() {
        Task { @MainActor in
            if let client = try? LocalOllamaClient() {
                self.ollamaStatus = await client.probe()
            }
        }
    }

    public func pullRecommendedOllamaModel() {
        guard !ollamaPulling, let client = try? LocalOllamaClient() else { return }
        ollamaPulling = true
        ollamaPullFraction = 0
        ollamaPullLabel = "Starting download of \(LocalOllamaClient.recommendedModel)…"
        Task { @MainActor in
            defer { self.ollamaPulling = false }
            do {
                try await client.pullModel(LocalOllamaClient.recommendedModel) { progress in
                    Task { @MainActor in
                        self.ollamaPullFraction = progress.fraction
                        self.ollamaPullLabel = "\(progress.status) (\(Int(progress.fraction * 100))%)"
                    }
                }
                self.ollamaStatus = await client.probe()
            } catch {
                self.ollamaPullLabel = "Download failed: \(error.localizedDescription)"
            }
        }
    }

    public func setActiveLocalModel(id: String?) {
        config.slm.activeModelID = id
        for idx in models.indices {
            if models[idx].id == id {
                models[idx].state = .loaded
            } else if case .loaded = models[idx].state {
                models[idx].state = .downloaded
            }
        }
        configStore.saveConfig(config)
    }

    public func removeLocalModel(id: String) {
        if let idx = models.firstIndex(where: { $0.id == id }) {
            models[idx].state = .notDownloaded
        }
        if config.slm.activeModelID == id {
            config.slm.activeModelID = nil
            configStore.saveConfig(config)
        }
    }

    private static func isoToday() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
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

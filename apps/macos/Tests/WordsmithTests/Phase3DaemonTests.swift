import Foundation
import Testing
@testable import WordsmithUI

private final class MockAXReader: AccessibilityReading, @unchecked Sendable {
    var snapshot: TextFieldSnapshot?
    var allowDirectReplace = true
    var lastReplacedWith: String?

    func readFocusedTextField() -> TextFieldSnapshot? { snapshot }

    func replaceFocusedText(expectedText: String, with newText: String) -> Bool {
        guard allowDirectReplace, snapshot?.text == expectedText else { return false }
        lastReplacedWith = newText
        return true
    }
}

private final class MockPasteboard: PasteboardProviding, @unchecked Sendable {
    var value: String?
    func readString() -> String? { value }
    func writeString(_ value: String) { self.value = value }
    func clear() { value = nil }
}

private struct MockLintEngine: EngineServiceProtocol {
    let engineVersion = "0.1.0"
    func lint(text: String, packIDs: [String]) -> LintResultSchema {
        LintResultSchema(
            diagnostics: [
                DiagnosticSchema(
                    ruleID: "GRM-0142",
                    ruleName: "subject-verb-we-has",
                    packID: "general",
                    category: .grammar,
                    severity: .error,
                    span: SpanSchema(byteStart: 0, byteEnd: 6, utf16Start: 0, utf16End: 6, line: 1, column: 1),
                    matchedText: "We has",
                    message: "Use have.",
                    replacement: "We have",
                    suggestions: ["We have"],
                    slmPrompt: nil
                )
            ],
            latencyUs: 250,
            wordCount: text.split(separator: " ").count,
            activePacks: packIDs
        )
    }
    func fetchPacks() -> [PackSummarySchema] { [] }
    func fetchRules(packID: String) -> [RuleSummarySchema] { [] }
}

@Suite("Phase 3 — AX Monitor, Router, Replacer & Overlay Actions")
@MainActor
struct Phase3DaemonTests {
    @Test("ContextRouter locks hard-blocked apps and enforces shielded default")
    func routerPrivacyTiers() {
        let cfg = MacosConfigSchema(
            masterEnabled: true,
            privacy: PrivacyConfigSchema(
                hardBlockedBundleIDs: ["com.1password.1password"],
                shieldedBundleIDs: ["com.apple.Terminal"],
                ignoredBundleIDs: [],
                enabledShieldedBundleIDs: []
            ),
            routing: RoutingConfigSchema(
                defaultPacks: ["general"],
                apps: ["com.tinyspeck.slackmacgap": ["general", "chat-and-prompts"]]
            )
        )
        let router = ContextRouter(config: cfg)

        #expect(router.resolve(bundleID: "com.1password.1password").mode == .hardBlocked)
        #expect(router.togglePause(for: "com.1password.1password") == .hardBlocked)
        #expect(router.resolve(bundleID: "com.apple.Terminal").mode == .shieldedPaused)

        let slack = router.resolve(bundleID: "com.tinyspeck.slackmacgap")
        #expect(slack.mode == .active)
        #expect(slack.packIDs == ["general", "chat-and-prompts"])

        #expect(router.togglePause(for: "com.tinyspeck.slackmacgap") == .paused)
        #expect(router.togglePause(for: "com.tinyspeck.slackmacgap") == .active)
    }

    @Test("AccessibilityMonitor skips AXSecureTextField and hard-blocked apps")
    func monitorPrivacyFiltering() {
        let reader = MockAXReader()
        let router = ContextRouter(config: StubConfigStore().loadConfig())
        let monitor = AccessibilityMonitor(reader: reader, router: router, engine: MockLintEngine())

        reader.snapshot = TextFieldSnapshot(bundleID: "com.apple.mail", appName: "Mail", text: "secret", isSecureField: true)
        #expect(monitor.pollNow() == .skippedSecureField(bundleID: "com.apple.mail"))

        reader.snapshot = TextFieldSnapshot(bundleID: "com.1password.1password", appName: "1Password", text: "We has", isSecureField: false)
        #expect(monitor.pollNow() == .skippedByPrivacy(bundleID: "com.1password.1password", mode: .hardBlocked))

        reader.snapshot = TextFieldSnapshot(bundleID: "com.apple.mail", appName: "Mail", text: "We has a bug", isSecureField: false)
        if case .linted(let bundleID, _, _, let result) = monitor.pollNow() {
            #expect(bundleID == "com.apple.mail")
            #expect(result.diagnostics.first?.ruleID == "GRM-0142")
        } else {
            Issue.record("Expected .linted event for Mail")
        }
    }

    @Test("TextReplacementEngine enforces stale-text guard and restores clipboard on fallback")
    func textReplacementSafetyAndFallback() {
        let reader = MockAXReader()
        let pasteboard = MockPasteboard()
        pasteboard.value = "original-clipboard"

        let replacer = TextReplacementEngine(reader: reader, pasteboard: pasteboard, triggerPaste: { true })

        reader.snapshot = TextFieldSnapshot(bundleID: "com.apple.mail", appName: "Mail", text: "changed text", isSecureField: false)
        #expect(replacer.replace(expectedText: "We has", with: "We have") == .abortedStaleText)

        reader.snapshot = TextFieldSnapshot(bundleID: "com.apple.mail", appName: "Mail", text: "We has", isSecureField: false)
        #expect(replacer.replace(expectedText: "We has", with: "We have") == .replacedViaAccessibility)
        #expect(reader.lastReplacedWith == "We have")

        // Fallback when direct AX write fails must restore original clipboard
        reader.allowDirectReplace = false
        #expect(replacer.replace(expectedText: "We has", with: "We have") == .replacedViaClipboardFallback)
        #expect(pasteboard.value == "original-clipboard")
    }

    @Test("Coordinator menu bar & popover actions update state cleanly")
    func coordinatorPhase3Actions() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()
        coordinator.loadWritingOverlaySample()

        let initialMaster = coordinator.config.masterEnabled ?? true
        coordinator.toggleMasterChecking()
        #expect(coordinator.config.masterEnabled == !initialMaster)

        coordinator.togglePauseForCurrentApp()
        #expect(coordinator.activeFrontmostApp?.mode == .paused)
        coordinator.togglePauseForCurrentApp()
        #expect(coordinator.activeFrontmostApp?.mode == .active)

        let beforeDictCount = coordinator.dictionaryEntries.count
        let beforeDiagCount = coordinator.diagnostics.count
        coordinator.addSelectedToDictionary()
        #expect(coordinator.dictionaryEntries.count == beforeDictCount + 1)
        #expect(coordinator.diagnostics.count == beforeDiagCount - 1)
    }
}

import Foundation
import Testing
@testable import WordsmithUI

@Suite("Phase 4 — Settings Window Tabs & Actions")
@MainActor
struct Phase4SettingsTests {
    @Test("Rule pack & rule toggles update coordinator config and scratchpad")
    func rulePackAndRuleToggles() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()
        coordinator.rulesByPack["tech-docs"] = [
            RuleSummarySchema(
                id: "TD001",
                name: "avoid-weasel-words",
                packID: "tech-docs",
                category: .clarity,
                severity: .warning,
                message: "Avoid filler.",
                enabled: true,
                hitCount: 12
            )
        ]

        coordinator.selectPack(id: "tech-docs")
        #expect(coordinator.selectedPackID == "tech-docs")

        coordinator.setPackEnabled(packID: "tech-docs", enabled: false)
        #expect(coordinator.config.disabledPacks.contains("tech-docs"))
        coordinator.setPackEnabled(packID: "tech-docs", enabled: true)
        #expect(!coordinator.config.disabledPacks.contains("tech-docs"))

        coordinator.setRuleEnabled(packID: "tech-docs", ruleID: "TD001", enabled: false)
        #expect(coordinator.config.disabledRules.contains("TD001"))
        #expect(coordinator.rulesByPack["tech-docs"]?.first?.enabled == false)
    }

    @Test("App Routing enforces hard-blocked lock, shielded opt-in, and custom overrides")
    func appRoutingMutations() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()

        // Hard-blocked app cannot be unlocked
        coordinator.toggleAppMode(bundleID: "com.1password.1password")
        #expect(coordinator.appRoutes.first(where: { $0.bundleID == "com.1password.1password" })?.mode == .hardBlocked)

        // Shielded app can be opted in by user
        coordinator.toggleAppMode(bundleID: "com.apple.Terminal")
        #expect(coordinator.appRoutes.first(where: { $0.bundleID == "com.apple.Terminal" })?.mode == .active)
        #expect(coordinator.config.privacy.enabledShieldedBundleIDs.contains("com.apple.Terminal"))

        // Add custom app override
        coordinator.addApplicationOverride(bundleID: "com.notion.id", displayName: "Notion", packID: "tech-docs")
        #expect(coordinator.appRoutes.contains(where: { $0.bundleID == "com.notion.id" && $0.assignedPackID == "tech-docs" }))
        #expect(coordinator.config.routing.apps["com.notion.id"] == ["general", "tech-docs"])
    }

    @Test("Local AI engine mode and model selection persist cleanly")
    func localAIEngineState() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()

        coordinator.setEngineMode(.hybridLocalAI)
        #expect(coordinator.config.slm.mode == .hybridLocalAI)

        coordinator.setActiveLocalModel(id: "qwen-2.5-1.5b-q4")
        #expect(coordinator.config.slm.activeModelID == "qwen-2.5-1.5b-q4")
        #expect(coordinator.models.first(where: { $0.id == "qwen-2.5-1.5b-q4" })?.state == .loaded)

        coordinator.removeLocalModel(id: "qwen-2.5-1.5b-q4")
        #expect(coordinator.config.slm.activeModelID == nil)
        #expect(coordinator.models.first(where: { $0.id == "qwen-2.5-1.5b-q4" })?.state == .notDownloaded)
    }

    @Test("Custom dictionary CRUD, deduplication, and suggested word acceptance")
    func customDictionaryActions() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()
        coordinator.dictionaryStats = DictionaryStatsSchema(
            totalWords: 0,
            falseFlagsAvoided: 12,
            suggestedWords: ["Tauri"]
        )

        coordinator.addDictionaryEntry(word: "SQLCipher", entryType: .brand, scope: .allApps)
        coordinator.addDictionaryEntry(word: "sqlcipher", entryType: .brand, scope: .allApps) // duplicate ignored
        #expect(coordinator.dictionaryEntries.count == 1)

        coordinator.acceptSuggestedWord("Tauri")
        #expect(coordinator.dictionaryEntries.count == 2)
        #expect(coordinator.dictionaryStats.suggestedWords.isEmpty)

        let idToRemove = coordinator.dictionaryEntries[0].id
        coordinator.removeDictionaryEntry(id: idToRemove)
        #expect(coordinator.dictionaryEntries.count == 1)
    }
}

import Testing
@testable import WhatsTheWordUI

@Suite("AppCoordinator Wiring")
@MainActor
struct AppCoordinatorWiringTests {
    @Test("All six settings tabs are exposed in sidebar order")
    func allSixSettingsTabsAreExposedInSidebarOrder() {
        #expect(
            SettingsTab.allCases ==
            [.overview, .rulePacks, .appRouting, .localAI, .customDictionary, .privacyPermissions]
        )
    }

    @Test("Coordinator wires settings navigation from menu bar and overview")
    func coordinatorWiresSettingsNavigation() {
        let coordinator = AppCoordinator.makeStub()
        #expect(coordinator.selectedSettingsTab == .overview)

        coordinator.openSettings(tab: .rulePacks)
        #expect(coordinator.isSettingsWindowPresented)
        #expect(coordinator.selectedSettingsTab == .rulePacks)
    }

    @Test("Overlay selection and inspector drawer toggle connect cleanly")
    func overlaySelectionAndDrawerToggle() {
        let coordinator = AppCoordinator.makeStub()
        #expect(!coordinator.isInspectorDrawerExpanded)

        coordinator.toggleInspectorDrawer()
        #expect(coordinator.isInspectorDrawerExpanded)

        coordinator.selectIssue(id: "GRM-0142")
        #expect(coordinator.selectedIssueID == "GRM-0142")

        coordinator.closeInspectorDrawer()
        #expect(!coordinator.isInspectorDrawerExpanded)
        #expect(coordinator.selectedIssueID == nil)
    }

    @Test("Stub services populate connected state contracts")
    func stubServicesPopulateConnectedStateContracts() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()

        #expect(coordinator.telemetry.bytesSent == 0)
        #expect(coordinator.appRoutes.first(where: { $0.bundleID == "com.1password.1password" })?.mode == .hardBlocked)
        #expect(coordinator.appRoutes.first(where: { $0.bundleID == "com.apple.Terminal" })?.mode == .shieldedPaused)
        #expect(!coordinator.packs.isEmpty)
        #expect(!coordinator.models.isEmpty)
        #expect(coordinator.selectedPackID == coordinator.packs.first?.id)
    }

    @Test("Available dictionary scopes include All Apps and routed apps")
    func availableDictionaryScopes() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()

        let scopes = coordinator.availableDictionaryScopes
        #expect(scopes.first == .allApps)
        #expect(scopes.contains(.app(bundleID: "com.tinyspeck.slackmacgap")))
    }
}

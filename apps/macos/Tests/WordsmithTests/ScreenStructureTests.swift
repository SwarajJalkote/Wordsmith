import SwiftUI
import Testing
@testable import WordsmithUI

@Suite("Screen Structure")
@MainActor
struct ScreenStructureTests {
    @Test("All screen views instantiate with shared AppCoordinator")
    func allScreenViewsInstantiateWithSharedCoordinator() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()

        // Overlay surfaces
        _ = StatusPillView(coordinator: coordinator)
        _ = SuggestionPopoverView(coordinator: coordinator)
        _ = IssueInspectorDrawerView(coordinator: coordinator)
        _ = WritingOverlayView(coordinator: coordinator)

        // Menu bar & Onboarding
        _ = MenuBarPopoverView(coordinator: coordinator)
        _ = AccessibilityOnboardingView(coordinator: coordinator)

        // Settings shell + all 6 tabs
        _ = SettingsShellView(coordinator: coordinator)
        _ = OverviewView(coordinator: coordinator)
        _ = RulePacksView(coordinator: coordinator)
        _ = AppRoutingView(coordinator: coordinator)
        _ = LocalAIEngineView(coordinator: coordinator)
        _ = CustomDictionaryView(coordinator: coordinator)
        _ = PrivacyPermissionsView(coordinator: coordinator)
    }
}

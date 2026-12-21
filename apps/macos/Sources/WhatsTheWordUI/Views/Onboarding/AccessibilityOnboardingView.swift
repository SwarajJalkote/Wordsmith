import SwiftUI

/// First-run Accessibility permission onboarding flow.
public struct AccessibilityOnboardingView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                BrandMarkView(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to What'sTheWord")
                        .font(.system(size: 20, weight: .semibold))
                    Text("100% local, zero-telemetry writing assistant for macOS.")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
            }

            CardContainer {
                VStack(alignment: .leading, spacing: 10) {
                    Label(
                        coordinator.accessibilityGranted
                            ? "Accessibility Permission Granted"
                            : "Enable macOS Accessibility Permission",
                        systemImage: coordinator.accessibilityGranted ? "checkmark.circle.fill" : "hand.raised.fill"
                    )
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(coordinator.accessibilityGranted ? DesignTokens.Colors.successTextDark : DesignTokens.Colors.ink)

                    Text("What'sTheWord uses Accessibility APIs to inspect only the focused text field after a typing pause. Password fields (AXSecureTextField), 1Password, and Terminal are protected automatically.")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .padding(16)
            }

            HStack {
                Spacer()
                Button("Grant Accessibility Access") {
                    coordinator.requestAccessibilityPermission()
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.Colors.accent)
            }
        }
        .padding(28)
        .frame(width: 520)
        .background(DesignTokens.Colors.surfaceSubtle)
    }
}

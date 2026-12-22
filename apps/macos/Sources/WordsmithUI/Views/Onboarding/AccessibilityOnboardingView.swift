import SwiftUI

/// First-run Accessibility permission onboarding flow (`T3.1`).
public struct AccessibilityOnboardingView: View {
    @ObservedObject public var coordinator: AppCoordinator
    public let onDismiss: (() -> Void)?

    public init(coordinator: AppCoordinator, onDismiss: (() -> Void)? = nil) {
        self.coordinator = coordinator
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                BrandMarkView(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to Wordsmith")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                    Text("100% local, zero-telemetry writing assistant for macOS.")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Spacer()
                LocalOfflineBadgeView(label: "0 bytes sent", showsLockIcon: true)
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

                    Text("Wordsmith uses Accessibility APIs to inspect only the focused text field after a short typing pause. Password fields (AXSecureTextField), 1Password, and Terminal are protected automatically.")
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)

                    Divider()

                    HStack(spacing: 16) {
                        Label("Zero network requests", systemImage: "wifi.slash")
                        Label("Hard-blocked password managers", systemImage: "lock.shield.fill")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.Colors.successText)
                }
                .padding(16)
            }

            HStack(spacing: 10) {
                Button("Refresh Status") {
                    coordinator.refreshAccessibilityStatus()
                }
                .buttonStyle(.bordered)

                Spacer()

                if coordinator.accessibilityGranted {
                    Button("Continue") {
                        coordinator.isOnboardingPresented = false
                        onDismiss?()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DesignTokens.Colors.accent)
                } else {
                    Button("Later") {
                        coordinator.isOnboardingPresented = false
                        onDismiss?()
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)

                    Button("Grant Accessibility Access") {
                        coordinator.requestAccessibilityPermission()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(DesignTokens.Colors.accent)
                }
            }
        }
        .padding(28)
        .frame(width: 560)
        .background(DesignTokens.Colors.surfaceSubtle)
    }
}

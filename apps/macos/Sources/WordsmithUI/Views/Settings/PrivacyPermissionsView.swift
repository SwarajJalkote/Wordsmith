import SwiftUI

/// Settings Tab 6 — Privacy & Permissions (reuses shared Settings shell; no HTML prototype yet).
public struct PrivacyPermissionsView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Privacy & Permissions")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Review macOS permissions, hard-blocked applications, shortcuts, and local storage.")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                CardContainer {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("macOS Accessibility Permission")
                                .font(.system(size: 14, weight: .semibold))
                            Text(coordinator.accessibilityGranted ? "Granted" : "Not granted yet")
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                        Spacer()
                        Button("Request Permission") {
                            coordinator.requestAccessibilityPermission()
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(16)
                }

                CardContainer {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Hard-Blocked Bundle IDs")
                            .font(.system(size: 14, weight: .semibold))
                        ForEach(coordinator.config.privacy.hardBlockedBundleIDs, id: \.self) { bundleID in
                            Text(bundleID)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                CardContainer {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Keyboard Shortcuts")
                            .font(.system(size: 14, weight: .semibold))
                        HStack {
                            Text("Accept fix")
                            Spacer()
                            KeycapBadgeView(keys: coordinator.config.overlay.acceptFixShortcut)
                        }
                        HStack {
                            Text("Rewrite with local AI")
                            Spacer()
                            KeycapBadgeView(keys: coordinator.config.overlay.rewriteWithSlmShortcut)
                        }
                    }
                    .padding(16)
                }
            }
            .padding(24)
        }
    }
}

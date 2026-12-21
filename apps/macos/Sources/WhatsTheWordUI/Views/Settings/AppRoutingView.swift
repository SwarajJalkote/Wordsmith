import SwiftUI

/// Settings Tab 3 — App Routing & Privacy (`app_routing_window.html`).
public struct AppRoutingView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("App Routing & Privacy")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Automatically switch rule packs or pause checking based on the app you're typing in.")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                // Dual verification banner
                HStack(spacing: 20) {
                    Label(
                        coordinator.accessibilityGranted
                            ? "macOS Accessibility Permission Granted"
                            : "Accessibility Permission Required",
                        systemImage: coordinator.accessibilityGranted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.successTextDark)

                    Spacer()

                    Label("AXSecureTextField Protection: Always On", systemImage: "lock.shield.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.successTextDark)
                }
                .padding(14)
                .background(DesignTokens.Colors.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DesignTokens.Colors.success.opacity(0.25), lineWidth: 1))

                // Routing table
                CardContainer {
                    VStack(spacing: 0) {
                        ForEach(coordinator.appRoutes) { route in
                            HStack(spacing: 16) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(route.displayName)
                                        .font(.system(size: 14, weight: .medium))
                                    Text(route.subtitle)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                Text(route.mode.displayTitle)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(modeTint(route.mode).opacity(0.12), in: Capsule())
                                    .foregroundStyle(modeTint(route.mode))

                                Text(route.mode == .hardBlocked ? "Never Inspect" : (route.assignedPackID ?? "Disabled"))
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    .frame(width: 160, alignment: .leading)

                                Text(route.mode == .hardBlocked ? "Locked" : (route.mode == .active ? "Pause" : "Enable"))
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(route.mode == .hardBlocked ? DesignTokens.Colors.textMuted : DesignTokens.Colors.accent)
                                    .frame(width: 64, alignment: .trailing)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            Divider()
                        }
                    }
                }

                HStack {
                    Button("Add Application Override") {}
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Colors.accent)
                    Spacer()
                    Text("Unlisted apps use your default pack. Overrides are stored on this Mac only.")
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                }
            }
            .padding(24)
        }
    }

    private func modeTint(_ mode: AppPrivacyModeSchema) -> Color {
        switch mode {
        case .active: DesignTokens.Colors.successText
        case .paused, .shieldedPaused: DesignTokens.Colors.textSecondary
        case .hardBlocked: DesignTokens.Colors.error
        }
    }
}

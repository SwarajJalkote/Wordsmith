import SwiftUI

/// Settings Tab 6 — Privacy & Permissions (reuses shared Settings shell, `T4.7`).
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
                        .foregroundStyle(DesignTokens.Colors.ink)
                    Text("Review macOS permissions, hard-blocked applications, shielded defaults, shortcuts, and local storage.")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                // Accessibility Permission card
                CardContainer {
                    HStack(spacing: 14) {
                        Image(systemName: coordinator.accessibilityGranted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(coordinator.accessibilityGranted ? DesignTokens.Colors.success : DesignTokens.Colors.warning)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("macOS Accessibility Permission")
                                .font(.system(size: 14, weight: .semibold))
                            Text(coordinator.accessibilityGranted ? "Granted — reads only the focused text field after typing pauses." : "Not granted yet — required for live cross-app checking.")
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                        Spacer()
                        Button("Refresh") {
                            coordinator.refreshAccessibilityStatus()
                        }
                        .buttonStyle(.bordered)
                        Button("Request Permission") {
                            coordinator.requestAccessibilityPermission()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Colors.accent)
                    }
                    .padding(16)
                }

                // Hard-blocked apps viewer
                CardContainer {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Hard-Blocked Applications", systemImage: "lock.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(DesignTokens.Colors.error)
                            Spacer()
                            Text("Cannot be disabled")
                                .font(.system(size: 11))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                        }
                        ForEach(coordinator.config.privacy.hardBlockedBundleIDs, id: \.self) { bundleID in
                            HStack {
                                Text(bundleID)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                Spacer()
                                Text("Never Inspect")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(DesignTokens.Colors.error)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Shielded apps
                CardContainer {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Shielded by Default", systemImage: "shield.lefthalf.filled")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Terminals and sensitive editors are paused by default unless you explicitly opt in.")
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                        ForEach(coordinator.config.privacy.shieldedBundleIDs, id: \.self) { bundleID in
                            let enabled = coordinator.config.privacy.enabledShieldedBundleIDs.contains(bundleID)
                            HStack {
                                Text(bundleID)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                Spacer()
                                Text(enabled ? "Opted in" : "Paused")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(enabled ? DesignTokens.Colors.successText : DesignTokens.Colors.textMuted)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                // Keyboard Shortcuts & Local Profile
                HStack(alignment: .top, spacing: 16) {
                    CardContainer {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Keyboard Shortcuts")
                                .font(.system(size: 14, weight: .semibold))
                            HStack {
                                Text("Quick fix")
                                    .font(.system(size: 13))
                                Spacer()
                                KeycapBadgeView(keys: coordinator.config.overlay.acceptFixShortcut)
                            }
                            HStack {
                                Text("Accept all")
                                    .font(.system(size: 13))
                                Spacer()
                                KeycapBadgeView(keys: "⌥⌘A")
                            }
                            HStack {
                                Text("Rewrite with local AI")
                                    .font(.system(size: 13))
                                Spacer()
                                KeycapBadgeView(keys: coordinator.config.overlay.rewriteWithSlmShortcut)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    CardContainer {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Local Profile Storage")
                                .font(.system(size: 14, weight: .semibold))
                            Text("~/.config/wordsmith/")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(DesignTokens.Colors.accent)
                            Text("Contains macos.toml, dictionary.toml, and stats.json. Zero network sync.")
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(24)
        }
    }
}

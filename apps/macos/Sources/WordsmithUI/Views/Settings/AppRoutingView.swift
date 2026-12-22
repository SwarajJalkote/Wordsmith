import SwiftUI

/// Settings Tab 3 — App Routing & Privacy (`uxpilot/app_routing_window.html`, `T4.4`).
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
                        .foregroundStyle(DesignTokens.Colors.ink)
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
                        HStack(spacing: 16) {
                            Text("APPLICATION").frame(maxWidth: .infinity, alignment: .leading)
                            Text("MODE").frame(width: 110, alignment: .leading)
                            Text("ASSIGNED RULE PACK").frame(width: 180, alignment: .leading)
                            Text("ACTION").frame(width: 80, alignment: .trailing)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(DesignTokens.Colors.surfaceSubtle)
                        Divider()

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
                                    .font(.system(size: 11, weight: .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(modeTint(route.mode).opacity(0.12), in: Capsule())
                                    .foregroundStyle(modeTint(route.mode))
                                    .frame(width: 110, alignment: .leading)

                                Group {
                                    if route.mode == .hardBlocked {
                                        Text("Never Inspect")
                                            .font(.system(size: 12))
                                            .foregroundStyle(DesignTokens.Colors.textMuted)
                                    } else {
                                        Picker("Pack", selection: Binding(
                                            get: { route.assignedPackID ?? "general" },
                                            set: { newPack in coordinator.assignPack(newPack, forBundleID: route.bundleID) }
                                        )) {
                                            ForEach(coordinator.packs) { pack in
                                                Text(pack.name).tag(pack.id)
                                            }
                                        }
                                        .pickerStyle(.menu)
                                        .labelsHidden()
                                    }
                                }
                                .frame(width: 180, alignment: .leading)

                                Group {
                                    if route.mode == .hardBlocked {
                                        Label("Locked", systemImage: "lock.fill")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(DesignTokens.Colors.textMuted)
                                    } else {
                                        Button(route.mode == .active ? "Pause" : "Enable") {
                                            coordinator.toggleAppMode(bundleID: route.bundleID)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                }
                                .frame(width: 80, alignment: .trailing)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(route.mode == .hardBlocked ? DesignTokens.Colors.error.opacity(0.03) : Color.clear)
                            Divider()
                        }
                    }
                }

                // Add Application Override bar
                CardContainer {
                    HStack(spacing: 12) {
                        TextField("Bundle ID (e.g. com.notion.id)", text: $coordinator.newOverrideBundleID)
                            .textFieldStyle(.roundedBorder)
                        TextField("Display Name", text: $coordinator.newOverrideDisplayName)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                        Button("+ Add Application Override") {
                            coordinator.addApplicationOverride(
                                bundleID: coordinator.newOverrideBundleID,
                                displayName: coordinator.newOverrideDisplayName,
                                packID: coordinator.selectedPackID ?? "general"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DesignTokens.Colors.accent)
                        .disabled(coordinator.newOverrideBundleID.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(14)
                }

                Text("Unlisted apps use your default pack. Overrides are stored on this Mac only.")
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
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

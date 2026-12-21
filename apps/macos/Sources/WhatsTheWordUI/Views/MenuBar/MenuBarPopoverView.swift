import SwiftUI

/// Menu bar `NSPopover` panel (`menu-bar-popup.html`).
public struct MenuBarPopoverView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header + master switch
            HStack {
                HStack(spacing: 10) {
                    BrandMarkView(size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("What'sTheWord")
                            .font(.system(size: 15, weight: .semibold))
                        Text((coordinator.config.masterEnabled ?? true) ? "Checking as you type" : "Paused everywhere")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { coordinator.config.masterEnabled ?? true },
                    set: { _ in coordinator.toggleMasterChecking() }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }

            LocalOfflineBadgeView(label: "Offline • \(coordinator.telemetry.bytesSent) bytes sent")

            // Active context card
            CardContainer {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CURRENTLY WATCHING")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                            Text(coordinator.activeFrontmostApp?.displayName ?? "No active app")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        Spacer()
                        Text("auto")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 4))
                    }

                    Button {
                        coordinator.togglePauseForCurrentApp()
                    } label: {
                        Label("Pause in \(coordinator.activeFrontmostApp?.displayName ?? "App")", systemImage: "pause.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(12)
            }

            // Quick rule pack list
            VStack(alignment: .leading, spacing: 6) {
                Text("RULE PACKS")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
                ForEach(coordinator.packs) { pack in
                    HStack {
                        Image(systemName: coordinator.selectedPackID == pack.id ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(coordinator.selectedPackID == pack.id ? DesignTokens.Colors.accent : DesignTokens.Colors.textMuted)
                        Text(pack.name)
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("\(pack.ruleCount)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    .padding(.vertical, 2)
                }
            }

            // Privacy strip
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(DesignTokens.Colors.success)
                Text("Auto-paused on password fields & 1Password")
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DesignTokens.Colors.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

            Divider()

            // Footer telemetry + actions
            Text("\(coordinator.telemetry.wordsCheckedToday) words checked locally today • Avg \(coordinator.telemetry.avgLatencyMs)ms")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            HStack {
                Button {
                    coordinator.openSettings(tab: .overview)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "gear")
                        Text("Open Settings")
                        KeycapBadgeView(keys: "⌘,")
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                HStack(spacing: 4) {
                    Text("Quit")
                    KeycapBadgeView(keys: "⌘Q")
                }
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            .font(.system(size: 12))
        }
        .padding(16)
        .frame(width: DesignTokens.Layout.menuBarPopoverWidth)
        .background(.ultraThinMaterial)
    }
}

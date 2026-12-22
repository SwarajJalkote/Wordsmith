import AppKit
import SwiftUI

/// Menu bar `NSPopover` panel (`uxpilot/menu-bar-popup.html`, Section 2.3).
public struct MenuBarPopoverView: View {
    @ObservedObject public var coordinator: AppCoordinator
    public let onOpenSettings: (() -> Void)?

    public init(coordinator: AppCoordinator, onOpenSettings: (() -> Void)? = nil) {
        self.coordinator = coordinator
        self.onOpenSettings = onOpenSettings
    }

    private var isMasterEnabled: Bool {
        coordinator.config.masterEnabled ?? true
    }

    private var currentAppIsPaused: Bool {
        coordinator.activeFrontmostApp?.mode == .paused || coordinator.activeFrontmostApp?.mode == .shieldedPaused
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header + master switch (`#panel-header`)
            HStack {
                HStack(spacing: 10) {
                    BrandMarkView(size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Wordsmith")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Text(isMasterEnabled ? "Checking as you type" : "Paused everywhere")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { isMasterEnabled },
                    set: { _ in coordinator.toggleMasterChecking() }
                ))
                .toggleStyle(.switch)
                .tint(DesignTokens.Colors.accent)
                .labelsHidden()
            }

            LocalOfflineBadgeView(label: "Offline • \(coordinator.telemetry.bytesSent) bytes sent")

            // Active context card (`#context-card`)
            CardContainer {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CURRENTLY WATCHING")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                            HStack(spacing: 6) {
                                Text(coordinator.activeFrontmostApp?.displayName ?? "No active app")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(DesignTokens.Colors.ink)
                                Circle()
                                    .fill(currentAppIsPaused || !isMasterEnabled ? DesignTokens.Colors.textMuted : DesignTokens.Colors.success)
                                    .frame(width: 7, height: 7)
                            }
                        }
                        Spacer()
                        Text(coordinator.activeFrontmostApp?.isAutoMatched == false ? "custom" : "auto")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 4))
                    }

                    if let app = coordinator.activeFrontmostApp, app.mode != .hardBlocked {
                        Picker("Pack", selection: Binding(
                            get: { app.assignedPackID ?? coordinator.selectedPackID ?? "general" },
                            set: { newPack in coordinator.assignPack(newPack, forBundleID: app.bundleID) }
                        )) {
                            ForEach(coordinator.packs) { pack in
                                Text(pack.name).tag(pack.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button {
                        coordinator.togglePauseForCurrentApp()
                    } label: {
                        Label(
                            currentAppIsPaused
                                ? "Resume in \(coordinator.activeFrontmostApp?.displayName ?? "App")"
                                : "Pause in \(coordinator.activeFrontmostApp?.displayName ?? "App")",
                            systemImage: currentAppIsPaused ? "play.fill" : "pause.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(coordinator.activeFrontmostApp == nil || coordinator.activeFrontmostApp?.mode == .hardBlocked)
                }
                .padding(12)
            }

            // Quick rule pack switcher (`#pack-switcher`)
            VStack(alignment: .leading, spacing: 4) {
                Text("RULE PACKS")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
                    .padding(.bottom, 2)
                ForEach(coordinator.packs) { pack in
                    let isSelected = coordinator.selectedPackID == pack.id
                    Button {
                        coordinator.selectQuickPack(pack.id)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.textMuted)
                            Text(pack.name)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(DesignTokens.Colors.ink)
                            Spacer()
                            Text("\(pack.ruleCount)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(DesignTokens.Colors.sidebarBackground, in: Capsule())
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            isSelected ? DesignTokens.Colors.accentSoft.opacity(0.75) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Privacy strip (`#privacy-strip`)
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

            // Footer telemetry + actions (`#panel-footer`)
            Text("\(coordinator.telemetry.wordsCheckedToday) words checked locally today • Avg \(coordinator.telemetry.avgLatencyMs)ms")
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            HStack {
                Button {
                    coordinator.openSettings(tab: .overview)
                    onOpenSettings?()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gear")
                        Text("Open Settings")
                        KeycapBadgeView(keys: "⌘,")
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    HStack(spacing: 5) {
                        Text("Quit")
                        KeycapBadgeView(keys: "⌘Q")
                    }
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 12))
        }
        .padding(16)
        .frame(width: DesignTokens.Layout.menuBarPopoverWidth)
        .background(.ultraThinMaterial)
    }
}

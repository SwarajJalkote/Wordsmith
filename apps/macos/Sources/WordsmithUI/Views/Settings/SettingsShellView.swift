import SwiftUI

/// Shared desktop Settings shell (`220px` sidebar + bottom Rust Engine status card, `T4.1`).
public struct SettingsShellView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var isEngineActive: Bool {
        coordinator.config.masterEnabled ?? true
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DesignTokens.Colors.surfaceSubtle)
        }
        .frame(
            minWidth: 960,
            idealWidth: DesignTokens.Layout.settingsMaxWidth,
            minHeight: DesignTokens.Layout.settingsMinHeight
        )
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                BrandMarkView(size: 28)
                Text("Wordsmith")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.ink)
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)

            VStack(spacing: 2) {
                ForEach(SettingsTab.allCases) { tab in
                    let isSelected = coordinator.selectedSettingsTab == tab
                    Button {
                        coordinator.selectedSettingsTab = tab
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: tab.systemImage)
                                .frame(width: 16)
                            Text(tab.title)
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .foregroundStyle(isSelected ? Color.white : DesignTokens.Colors.textSecondary)
                        .background(
                            isSelected ? DesignTokens.Colors.accent : Color.clear,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Bottom engine status card (`#engine-card`)
            CardContainer {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "gearshape.2")
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Text("Rust Engine")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Text(coordinator.engineService.engineVersion)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isEngineActive ? DesignTokens.Colors.success : DesignTokens.Colors.textMuted)
                            .frame(width: 6, height: 6)
                        Text(isEngineActive ? "Local Mode Active" : "Checking Paused")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isEngineActive ? DesignTokens.Colors.successText : DesignTokens.Colors.textSecondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
        }
        .frame(width: DesignTokens.Layout.settingsSidebarWidth)
        .background(DesignTokens.Colors.sidebarBackground)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch coordinator.selectedSettingsTab {
        case .overview:
            OverviewView(coordinator: coordinator)
        case .rulePacks:
            RulePacksView(coordinator: coordinator)
        case .appRouting:
            AppRoutingView(coordinator: coordinator)
        case .localAI:
            LocalAIEngineView(coordinator: coordinator)
        case .customDictionary:
            CustomDictionaryView(coordinator: coordinator)
        case .privacyPermissions:
            PrivacyPermissionsView(coordinator: coordinator)
        }
    }
}

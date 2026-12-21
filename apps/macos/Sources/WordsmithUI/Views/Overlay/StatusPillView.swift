import SwiftUI

/// Compact floating status pill (`screen-overlay.html` `#status-pill`).
public struct StatusPillView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        Button {
            coordinator.toggleInspectorDrawer()
        } label: {
            HStack(spacing: 8) {
                BrandMarkView(size: 24)
                Text("\(coordinator.diagnostics.count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(DesignTokens.Colors.error, in: Capsule())
                Text(coordinator.selectedPack?.name ?? "General")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(DesignTokens.Colors.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

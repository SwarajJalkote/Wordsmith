import SwiftUI

/// Expanded floating issue inspector panel (`uxpilot_code.html` `#overlay-panel`).
public struct IssueInspectorDrawerView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var grammarCount: Int {
        coordinator.diagnostics.filter { $0.category == .grammar }.count
    }

    private var clarityCount: Int {
        coordinator.diagnostics.filter { $0.category == .clarity }.count
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 8) {
                    BrandMarkView(size: 24)
                    Text("What'sTheWord")
                        .font(.system(size: 14, weight: .semibold))
                }
                Spacer()
                LocalOfflineBadgeView()
            }
            .padding(12)
            Divider()

            HStack(spacing: 0) {
                summaryCell(value: "\(grammarCount)", label: "Grammar", color: DesignTokens.Colors.error)
                Divider().frame(height: 36)
                summaryCell(value: "\(clarityCount)", label: "Clarity", color: DesignTokens.Colors.warning)
                Divider().frame(height: 36)
                summaryCell(value: "\(coordinator.lastLintLatencyMs)ms", label: "Latency", color: DesignTokens.Colors.ink)
            }
            .padding(.vertical, 8)
            Divider()

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(coordinator.diagnostics) { diag in
                        Button {
                            coordinator.selectIssue(id: diag.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    CategoryDotView(category: diag.category)
                                    Text(diag.category.displayTitle)
                                        .font(.system(size: 12, weight: .medium))
                                    Spacer()
                                    Text(diag.ruleID)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                }
                                Text(diag.message)
                                    .font(.system(size: 12))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    .lineLimit(2)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                coordinator.selectedIssueID == diag.id
                                    ? DesignTokens.Colors.accent.opacity(0.08)
                                    : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
            }

            Divider()
            HStack {
                Button("Accept") { coordinator.applySelectedFix() }
                    .buttonStyle(.plain)
                Spacer()
                Button("Accept all") { coordinator.acceptAllFixes() }
                    .buttonStyle(.plain)
                Spacer()
                Button("Close") { coordinator.closeInspectorDrawer() }
                    .buttonStyle(.plain)
            }
            .font(.system(size: 12))
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .padding(12)
        }
        .frame(width: DesignTokens.Layout.inspectorDrawerWidth)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DesignTokens.Colors.border, lineWidth: 1))
    }

    private func summaryCell(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}

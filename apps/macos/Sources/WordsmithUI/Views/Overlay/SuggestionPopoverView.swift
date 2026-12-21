import SwiftUI

/// Caret-anchored suggestion popover (`screen-overlay.html` `#popover`).
public struct SuggestionPopoverView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let diag = coordinator.selectedDiagnostic {
                HStack {
                    HStack(spacing: 6) {
                        CategoryDotView(category: diag.category)
                        Text("\(diag.category.displayTitle) • \(diag.packID)")
                            .font(.system(size: 12, weight: .medium))
                    }
                    Spacer()
                    Text(diag.ruleName)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    LocalOfflineBadgeView(label: "Local • \(coordinator.lastLintLatencyMs)ms")
                }

                HStack(spacing: 8) {
                    Text(diag.matchedText)
                        .strikethrough()
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10))
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                    if let replacement = diag.replacement {
                        Text(replacement)
                            .fontWeight(.semibold)
                            .foregroundStyle(DesignTokens.Colors.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(DesignTokens.Colors.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DesignTokens.Colors.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(DesignTokens.Colors.border, lineWidth: 1))

                Text(diag.message)
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                Text("No active suggestion selected.")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
            }

            HStack(spacing: 8) {
                Button {
                    coordinator.applySelectedFix()
                } label: {
                    HStack(spacing: 6) {
                        Text("Apply")
                        KeycapBadgeView(keys: "⌘↩")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.Colors.accent)

                Button {
                    coordinator.ignoreSelectedIssue()
                } label: {
                    HStack(spacing: 6) {
                        Text("Ignore")
                        KeycapBadgeView(keys: "Esc")
                    }
                }
                .buttonStyle(.bordered)

                Spacer()

                Button {
                    coordinator.addSelectedToDictionary()
                } label: {
                    Image(systemName: "text.badge.plus")
                }
                .buttonStyle(.plain)
                .help("Add to Dictionary")
            }
        }
        .padding(16)
        .frame(width: DesignTokens.Layout.suggestionPopoverWidth)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DesignTokens.Colors.border, lineWidth: 1))
    }
}

import SwiftUI

/// Caret-anchored suggestion popover (`uxpilot/screen-overlay.html` `#popover`, `420px`).
public struct SuggestionPopoverView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let diag = coordinator.selectedDiagnostic {
                let categoryColor = DesignTokens.Colors.forCategory(diag.category)
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        CategoryDotView(category: diag.category)
                        Text("\(diag.category.displayTitle) • \(coordinator.selectedPack?.name ?? diag.packID)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(categoryColor)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(categoryColor.opacity(0.10), in: Capsule())

                    Spacer()

                    Text(diag.ruleName)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 4))

                    LocalOfflineBadgeView(label: "Local • \(coordinator.lastLintLatencyMs)ms")
                }

                // Diff box (`#pop-diff`)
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
                            .padding(.vertical, 3)
                            .background(DesignTokens.Colors.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .font(.system(size: 14))
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DesignTokens.Colors.surfaceSubtle, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(DesignTokens.Colors.border, lineWidth: 1))

                Text(diag.message)
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("No active suggestion selected.")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
            }

            // Actions (`#pop-actions`)
            HStack(spacing: 8) {
                Button {
                    coordinator.applySelectedFix()
                } label: {
                    HStack(spacing: 6) {
                        Text("Apply")
                            .fontWeight(.medium)
                        Text("⌘↩")
                            .font(.system(size: 10, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 4))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.Colors.accent)
                .disabled(coordinator.selectedDiagnostic == nil)

                Button {
                    coordinator.ignoreSelectedIssue()
                } label: {
                    HStack(spacing: 6) {
                        Text("Ignore")
                        KeycapBadgeView(keys: "Esc")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(coordinator.selectedDiagnostic == nil)

                Spacer()

                Button {
                    coordinator.addSelectedToDictionary()
                } label: {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .buttonStyle(.plain)
                .help("Add to Dictionary")
                .disabled(coordinator.selectedDiagnostic == nil)
            }
        }
        .padding(16)
        .frame(width: DesignTokens.Layout.suggestionPopoverWidth)
        .background(DesignTokens.Colors.surface.opacity(0.84))
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(DesignTokens.Colors.border, lineWidth: 1))
        .shadow(color: DesignTokens.Colors.ink.opacity(0.16), radius: 24, x: 0, y: 12)
    }
}

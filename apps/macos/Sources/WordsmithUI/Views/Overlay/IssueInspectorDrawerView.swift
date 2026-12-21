import SwiftUI

/// Expanded floating issue inspector panel (`uxpilot_code.html` `#overlay-panel`).
public struct IssueInspectorDrawerView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header (`#panel-header`)
            HStack {
                HStack(spacing: 8) {
                    BrandMarkView(size: 24)
                    Text("Wordsmith")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                }
                Spacer()
                LocalOfflineBadgeView(label: "100% Local · Offline", showsLockIcon: true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) {
                Divider().background(DesignTokens.Colors.border.opacity(0.8))
            }

            // Summary Grid (`#summary`)
            HStack(spacing: 0) {
                summaryCell(
                    value: "\(coordinator.grammarDiagnosticCount)",
                    label: "Grammar",
                    color: DesignTokens.Colors.error,
                    isMono: false
                )
                Divider()
                    .frame(height: 44)
                    .background(DesignTokens.Colors.border.opacity(0.8))
                summaryCell(
                    value: "\(coordinator.clarityDiagnosticCount)",
                    label: "Clarity",
                    color: DesignTokens.Colors.warning,
                    isMono: false
                )
                Divider()
                    .frame(height: 44)
                    .background(DesignTokens.Colors.border.opacity(0.8))
                summaryCell(
                    value: "\(coordinator.lastLintLatencyMs)ms",
                    label: "Latency",
                    color: DesignTokens.Colors.ink,
                    isMono: true
                )
            }
            .overlay(alignment: .bottom) {
                Divider().background(DesignTokens.Colors.border.opacity(0.8))
            }

            // Issue List (`#issue-list`)
            ScrollView {
                if coordinator.diagnostics.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(DesignTokens.Colors.success)
                        Text("All clear")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Text("No grammar or clarity issues found.")
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                } else {
                    LazyVStack(spacing: 4) {
                        ForEach(coordinator.diagnostics) { diag in
                            InspectorIssueRowView(
                                diagnostic: diag,
                                isActive: coordinator.selectedIssueID == diag.id,
                                isHovered: coordinator.hoveredIssueID == diag.id,
                                onSelect: { coordinator.selectIssue(id: diag.id) },
                                onHoverChange: { isHovering in
                                    if isHovering {
                                        coordinator.setHoveredIssue(id: diag.id)
                                    } else if coordinator.hoveredIssueID == diag.id {
                                        coordinator.setHoveredIssue(id: nil)
                                    }
                                }
                            )
                        }
                    }
                    .padding(8)
                }
            }
            .frame(maxHeight: 420)

            // Footer (`#panel-footer`)
            HStack(spacing: 12) {
                footerActionButton(keys: "⌘↩", label: "Accept", disabled: coordinator.primaryDiagnostic == nil) {
                    coordinator.applySelectedFix()
                }
                Spacer(minLength: 4)
                footerActionButton(keys: "⌥⌘A", label: "Accept all", disabled: coordinator.diagnostics.isEmpty) {
                    coordinator.acceptAllFixes()
                }
                Spacer(minLength: 4)
                footerActionButton(keys: "Esc", label: "Close", disabled: false) {
                    coordinator.closeInspectorDrawer()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(DesignTokens.Colors.surface.opacity(0.5))
            .overlay(alignment: .top) {
                Divider().background(DesignTokens.Colors.border.opacity(0.8))
            }
        }
        .frame(width: DesignTokens.Layout.inspectorDrawerWidth)
        .background(DesignTokens.Colors.surface.opacity(0.75))
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(DesignTokens.Colors.surface.opacity(0.8), lineWidth: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(DesignTokens.Colors.border, lineWidth: 1)
        )
        .shadow(color: DesignTokens.Colors.accent.opacity(0.18), radius: 24, x: 0, y: 12)
    }

    private func summaryCell(value: String, label: String, color: Color, isMono: Bool) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: isMono ? .medium : .semibold, design: isMono ? .monospaced : .default))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private func footerActionButton(keys: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                KeycapBadgeView(keys: keys)
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}

private struct InspectorIssueRowView: View {
    let diagnostic: DiagnosticSchema
    let isActive: Bool
    let isHovered: Bool
    let onSelect: () -> Void
    let onHoverChange: (Bool) -> Void

    private var categoryColor: Color {
        DesignTokens.Colors.forCategory(diagnostic.category)
    }

    private var backgroundColor: Color {
        if isActive {
            return DesignTokens.Colors.accentSoft.opacity(0.85)
        }
        if isHovered {
            return DesignTokens.Colors.surfaceSubtle.opacity(0.95)
        }
        return .clear
    }

    private var borderColor: Color {
        if isActive {
            return DesignTokens.Colors.accent.opacity(0.35)
        }
        if isHovered {
            return DesignTokens.Colors.border
        }
        return .clear
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    HStack(spacing: 6) {
                        CategoryDotView(category: diagnostic.category)
                        Text(diagnostic.category.displayTitle)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(categoryColor)
                    }
                    Spacer()
                    Text(diagnostic.ruleID)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                }

                diffText
                    .font(.system(size: 13))
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(backgroundColor, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(borderColor, lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isActive ? DesignTokens.Colors.accent.opacity(0.12) : .clear, lineWidth: 3)
            )
            .overlay(alignment: .leading) {
                if isActive {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(DesignTokens.Colors.accent)
                        .frame(width: 3)
                        .padding(.vertical, 10)
                        .offset(x: -1)
                }
            }
        }
        .buttonStyle(.plain)
        .onHover(perform: onHoverChange)
    }

    @ViewBuilder
    private var diffText: some View {
        if let replacement = diagnostic.replacement {
            let matched = Text(diagnostic.matchedText)
                .strikethrough()
                .foregroundColor(DesignTokens.Colors.textMuted)
            let arrow = Text(" → ")
                .foregroundColor(DesignTokens.Colors.textMuted)
            let fixed = Text(replacement)
                .fontWeight(.semibold)
                .foregroundColor(isActive ? DesignTokens.Colors.accent : DesignTokens.Colors.ink)
            matched + arrow + fixed
        } else {
            Text(diagnostic.message)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(2)
        }
    }
}

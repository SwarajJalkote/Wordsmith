import SwiftUI

/// Compact inline popover anchored to the active underlined span (`uxpilot_code.html` `#popover`, `300px`).
public struct InspectorPopoverView: View {
    public let diagnostic: DiagnosticSchema
    public let latencyMs: UInt64
    public let onAccept: () -> Void
    public let onDismiss: () -> Void

    public init(
        diagnostic: DiagnosticSchema,
        latencyMs: UInt64,
        onAccept: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.diagnostic = diagnostic
        self.latencyMs = latencyMs
        self.onAccept = onAccept
        self.onDismiss = onDismiss
    }

    private var categoryColor: Color {
        DesignTokens.Colors.forCategory(diagnostic.category)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header (`#pop-label` & `#pop-rule`)
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(categoryColor)
                        .frame(width: 6, height: 6)
                    Text(diagnostic.category.displayTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(categoryColor)
                }
                Spacer()
                Text("\(diagnostic.ruleID) · \(latencyMs)ms")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
            }

            // Explanation (`#pop-msg`)
            Text(diagnostic.message)
                .font(.system(size: 13))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            // Diff + Accept Button (`#pop-from` / `#pop-to`)
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Text(diagnostic.matchedText)
                        .strikethrough()
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                        .lineLimit(1)
                    if let replacement = diagnostic.replacement {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10))
                            .foregroundStyle(DesignTokens.Colors.textMuted)
                        Text(replacement)
                            .fontWeight(.semibold)
                            .foregroundStyle(DesignTokens.Colors.accent)
                            .lineLimit(1)
                    }
                }
                .font(.system(size: 14))

                Spacer(minLength: 4)

                Button(action: onAccept) {
                    HStack(spacing: 5) {
                        Text("Accept")
                            .font(.system(size: 12, weight: .medium))
                        Text("⌘↩")
                            .font(.system(size: 10, design: .monospaced))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 4))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(DesignTokens.Colors.accent, in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(DesignTokens.Colors.accentSoft, in: RoundedRectangle(cornerRadius: 8))

            // Dismiss footer
            HStack {
                Spacer()
                Button(action: onDismiss) {
                    HStack(spacing: 5) {
                        Text("Dismiss")
                            .font(.system(size: 11))
                            .foregroundStyle(DesignTokens.Colors.textMuted)
                        Text("Esc")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 4))
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(DesignTokens.Colors.border, lineWidth: 1)
                            )
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: DesignTokens.Layout.inspectorPopoverWidth)
        .background(DesignTokens.Colors.surface.opacity(0.92))
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(DesignTokens.Colors.border, lineWidth: 1)
        )
        .shadow(color: DesignTokens.Colors.ink.opacity(0.18), radius: 20, x: 0, y: 8)
    }
}

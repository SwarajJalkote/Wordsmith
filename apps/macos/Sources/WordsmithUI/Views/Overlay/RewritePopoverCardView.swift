import SwiftUI

/// `⌘⇧K` on-device SLM rewrite card (`T5.3`).
public struct RewritePopoverCardView: View {
    public let originalText: String
    public let rewrittenText: String
    public let modelName: String
    public let onApply: () -> Void
    public let onRetry: () -> Void
    public let onCancel: () -> Void

    public init(
        originalText: String,
        rewrittenText: String,
        modelName: String,
        onApply: @escaping () -> Void,
        onRetry: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.originalText = originalText
        self.rewrittenText = rewrittenText
        self.modelName = modelName
        self.onApply = onApply
        self.onRetry = onRetry
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Local Rewrite", systemImage: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.accent)
                Spacer()
                LocalOfflineBadgeView(label: modelName, showsLockIcon: true)
            }

            Text(originalText)
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.Colors.textMuted)
                .strikethrough()
                .lineLimit(2)

            Text(rewrittenText)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DesignTokens.Colors.ink)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DesignTokens.Colors.accentSoft, in: RoundedRectangle(cornerRadius: 8))

            HStack(spacing: 8) {
                Button(action: onApply) {
                    HStack(spacing: 5) {
                        Text("Apply")
                        KeycapBadgeView(keys: "⌘↩")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.Colors.accent)

                Button("Retry", action: onRetry)
                    .buttonStyle(.bordered)

                Spacer()

                Button(action: onCancel) {
                    HStack(spacing: 5) {
                        Text("Cancel")
                        KeycapBadgeView(keys: "Esc")
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
        }
        .padding(14)
        .frame(width: DesignTokens.Layout.suggestionPopoverWidth)
        .background(DesignTokens.Colors.surface.opacity(0.9))
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DesignTokens.Colors.border, lineWidth: 1))
    }
}

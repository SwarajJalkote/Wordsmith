import SwiftUI

/// Indigo `W` app badge shared across menu bar, status pill, popover, and Settings sidebar.
public struct BrandMarkView: View {
    public let size: CGFloat

    public init(size: CGFloat = 28) {
        self.size = size
    }

    public var body: some View {
        Text("W")
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(DesignTokens.Colors.accent, in: RoundedRectangle(cornerRadius: size * 0.28))
    }
}

public struct CategoryDotView: View {
    public let category: CategorySchema

    public init(category: CategorySchema) {
        self.category = category
    }

    public var color: Color {
        switch category {
        case .grammar: DesignTokens.Colors.error
        case .clarity: DesignTokens.Colors.warning
        case .style: DesignTokens.Colors.accent
        }
    }

    public var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
    }
}

public struct KeycapBadgeView: View {
    public let keys: String

    public init(keys: String) {
        self.keys = keys
    }

    public var body: some View {
        Text(keys)
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(DesignTokens.Colors.border, lineWidth: 1))
    }
}

public struct LocalOfflineBadgeView: View {
    public let label: String

    public init(label: String = "100% Local · Offline") {
        self.label = label
    }

    public var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(DesignTokens.Colors.success)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.Colors.successText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(DesignTokens.Colors.success.opacity(0.10), in: Capsule())
    }
}

public struct CardContainer<Content: View>: View {
    @ViewBuilder public let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        content()
            .background(DesignTokens.Colors.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(DesignTokens.Colors.border, lineWidth: 1))
    }
}

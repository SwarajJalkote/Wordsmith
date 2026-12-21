import SwiftUI

/// Visual tokens extracted directly from `uxpilot/*.html`.
public enum DesignTokens {
    public enum Colors {
        public static let accent = Color(hex: 0x4F46E5)
        public static let accentHover = Color(hex: 0x4338CA)
        public static let error = Color(hex: 0xDC2626)
        public static let warning = Color(hex: 0xD97706)
        public static let warningText = Color(hex: 0xB45309)
        public static let success = Color(hex: 0x10B981)
        public static let successText = Color(hex: 0x047857)
        public static let successTextDark = Color(hex: 0x065F46)

        public static let ink = Color(hex: 0x111827)
        public static let textSecondary = Color(hex: 0x6B7280)
        public static let textMuted = Color(hex: 0x9CA3AF)

        public static let surface = Color.white
        public static let surfaceSubtle = Color(hex: 0xF9FAFB)
        public static let sidebarBackground = Color(hex: 0xF3F4F6)
        public static let border = Color(hex: 0xE5E7EB)
        public static let divider = Color(hex: 0xF0F1F3)
    }

    public enum Layout {
        public static let settingsSidebarWidth: CGFloat = 220
        public static let settingsMaxWidth: CGFloat = 1320
        public static let settingsMinHeight: CGFloat = 820
        public static let menuBarPopoverWidth: CGFloat = 360
        public static let inspectorDrawerWidth: CGFloat = 360
        public static let suggestionPopoverWidth: CGFloat = 420
        public static let rulePackListWidth: CGFloat = 340
        public static let dictionarySidebarWidth: CGFloat = 300
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

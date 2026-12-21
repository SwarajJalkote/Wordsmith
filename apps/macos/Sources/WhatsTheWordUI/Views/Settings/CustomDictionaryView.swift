import SwiftUI

/// Settings Tab 5 — Custom Dictionary (`custom-dictionary-page.html`).
public struct CustomDictionaryView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom Dictionary")
                            .font(.system(size: 22, weight: .semibold))
                        Text("Teach What'sTheWord your names, jargon and brands so they're never flagged.")
                            .font(.system(size: 14))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    Spacer()
                    Button("Import") {}
                        .buttonStyle(.bordered)
                    Button("Export") {}
                        .buttonStyle(.bordered)
                }

                HStack(alignment: .top, spacing: 20) {
                    // Main dictionary table card
                    CardContainer {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("Word")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Text("Type").frame(width: 100, alignment: .leading)
                                Text("Scope").frame(width: 120, alignment: .leading)
                                Text("Added").frame(width: 90, alignment: .leading)
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DesignTokens.Colors.textMuted)
                            .padding(12)
                            .background(DesignTokens.Colors.surfaceSubtle)
                            Divider()

                            if coordinator.dictionaryEntries.isEmpty {
                                Text("No custom dictionary entries yet (stored locally as dictionary.toml).")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.Colors.textMuted)
                                    .padding(20)
                            } else {
                                ForEach(coordinator.dictionaryEntries) { entry in
                                    HStack {
                                        Text(entry.word)
                                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Text(entry.entryType.displayTitle)
                                            .font(.system(size: 11, weight: .medium))
                                            .frame(width: 100, alignment: .leading)
                                        Text(entry.scope.displayTitle)
                                            .font(.system(size: 12))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                            .frame(width: 120, alignment: .leading)
                                        Text(entry.addedAt)
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(DesignTokens.Colors.textMuted)
                                            .frame(width: 90, alignment: .leading)
                                    }
                                    .padding(12)
                                    Divider()
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // Right sidebar (`300px`)
                    VStack(spacing: 14) {
                        CardContainer {
                            HStack(spacing: 16) {
                                VStack(alignment: .leading) {
                                    Text("\(coordinator.dictionaryStats.totalWords)")
                                        .font(.system(size: 24, weight: .medium, design: .monospaced))
                                    Text("Words")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                }
                                Spacer()
                                VStack(alignment: .leading) {
                                    Text("\(coordinator.dictionaryStats.falseFlagsAvoided)")
                                        .font(.system(size: 24, weight: .medium, design: .monospaced))
                                    Text("False flags avoided")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                }
                            }
                            .padding(16)
                        }

                        CardContainer {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Stored only on this Mac")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(DesignTokens.Colors.successTextDark)
                                Text("Saved in your local profile as dictionary.toml. Never synced to a server.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DesignTokens.Colors.successText)
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        CardContainer {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Suggested from your writing", systemImage: "lightbulb.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                if coordinator.dictionaryStats.suggestedWords.isEmpty {
                                    Text("No suggestions yet.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                } else {
                                    ForEach(coordinator.dictionaryStats.suggestedWords, id: \.self) { word in
                                        HStack {
                                            Text(word).font(.system(size: 13, design: .monospaced))
                                            Spacer()
                                            Text("Add")
                                                .font(.system(size: 12, weight: .medium))
                                                .foregroundStyle(DesignTokens.Colors.accent)
                                        }
                                    }
                                }
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .frame(width: DesignTokens.Layout.dictionarySidebarWidth)
                }
            }
            .padding(24)
        }
    }
}

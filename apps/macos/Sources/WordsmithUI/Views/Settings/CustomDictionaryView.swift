import SwiftUI

/// Settings Tab 5 — Custom Dictionary (`uxpilot/custom-dictionary-page.html`, `T4.6`).
public struct CustomDictionaryView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var filteredEntries: [DictionaryEntrySchema] {
        let query = coordinator.dictionarySearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return coordinator.dictionaryEntries }
        return coordinator.dictionaryEntries.filter {
            $0.word.lowercased().contains(query)
                || $0.entryType.displayTitle.lowercased().contains(query)
                || $0.scope.displayTitle.lowercased().contains(query)
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Custom Dictionary")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Text("Teach Wordsmith your names, jargon and brands so they're never flagged.")
                            .font(.system(size: 14))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    Spacer()
                    Button("Import") {
                        coordinator.statusFeedbackMessage = "Import connects via WtwFFIService dictionary TOML/text importers."
                    }
                    .buttonStyle(.bordered)
                    Button("Export") {
                        coordinator.statusFeedbackMessage = "Export connects via WtwFFIService dictionary TOML/text exporters."
                    }
                    .buttonStyle(.bordered)
                }

                HStack(alignment: .top, spacing: 20) {
                    // Main dictionary card
                    CardContainer {
                        VStack(alignment: .leading, spacing: 0) {
                            // Add entry form (`#add-form`)
                            HStack(spacing: 10) {
                                TextField("Add a word or phrase...", text: $coordinator.newDictionaryWord)
                                    .textFieldStyle(.roundedBorder)

                                Picker("Type", selection: $coordinator.newDictionaryType) {
                                    ForEach(DictionaryEntryType.allCases, id: \.self) { type in
                                        Text(type.displayTitle).tag(type)
                                    }
                                }
                                .frame(width: 115)
                                .labelsHidden()

                                Picker("Scope", selection: $coordinator.newDictionaryScope) {
                                    ForEach(coordinator.availableDictionaryScopes, id: \.self) { scope in
                                        Text(scope.displayTitle).tag(scope)
                                    }
                                }
                                .frame(width: 145)
                                .labelsHidden()

                                Button("+ Add Word") {
                                    coordinator.addDictionaryEntry(
                                        word: coordinator.newDictionaryWord,
                                        entryType: coordinator.newDictionaryType,
                                        scope: coordinator.newDictionaryScope
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DesignTokens.Colors.accent)
                                .disabled(coordinator.newDictionaryWord.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                            .padding(12)
                            Divider()

                            // Search bar (`#dict-search`)
                            HStack {
                                HStack(spacing: 6) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                    TextField("Search dictionary...", text: $coordinator.dictionarySearchQuery)
                                        .textFieldStyle(.plain)
                                        .font(.system(size: 13))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 8))

                                Spacer()
                                Text("\(filteredEntries.count) entries")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(DesignTokens.Colors.textMuted)
                            }
                            .padding(12)
                            Divider()

                            // Header
                            HStack {
                                Text("WORD").frame(maxWidth: .infinity, alignment: .leading)
                                Text("TYPE").frame(width: 100, alignment: .leading)
                                Text("SCOPE").frame(width: 140, alignment: .leading)
                                Text("ADDED").frame(width: 90, alignment: .leading)
                                Color.clear.frame(width: 28)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(DesignTokens.Colors.textMuted)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(DesignTokens.Colors.surfaceSubtle)
                            Divider()

                            if filteredEntries.isEmpty {
                                Text("No matching dictionary entries yet (stored locally as dictionary.toml).")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DesignTokens.Colors.textMuted)
                                    .padding(20)
                            } else {
                                ForEach(filteredEntries) { entry in
                                    HStack {
                                        Text(entry.word)
                                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Text(entry.entryType.displayTitle)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(badgeColor(entry.entryType))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(badgeColor(entry.entryType).opacity(0.12), in: Capsule())
                                            .frame(width: 100, alignment: .leading)
                                        Text(entry.scope.displayTitle)
                                            .font(.system(size: 12))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                            .lineLimit(1)
                                            .frame(width: 140, alignment: .leading)
                                        Text(entry.addedAt)
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(DesignTokens.Colors.textMuted)
                                            .frame(width: 90, alignment: .leading)
                                        Button {
                                            coordinator.removeDictionaryEntry(id: entry.id)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.system(size: 12))
                                                .foregroundStyle(DesignTokens.Colors.textMuted)
                                        }
                                        .buttonStyle(.plain)
                                        .frame(width: 28)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    Divider()
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // Right sidebar (`300px`)
                    VStack(spacing: 14) {
                        CardContainer {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("DICTIONARY")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(DesignTokens.Colors.textMuted)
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
                            }
                            .padding(16)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(DesignTokens.Colors.success, in: Circle())
                                Text("Stored only on this Mac")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(DesignTokens.Colors.successTextDark)
                            }
                            Text("Saved in your local profile as dictionary.toml. Never synced to a server.")
                                .font(.system(size: 12))
                                .foregroundStyle(DesignTokens.Colors.successText)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(DesignTokens.Colors.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DesignTokens.Colors.success.opacity(0.25), lineWidth: 1))

                        CardContainer {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Suggested from your writing", systemImage: "lightbulb.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(DesignTokens.Colors.ink)
                                if coordinator.dictionaryStats.suggestedWords.isEmpty {
                                    Text("No suggestions yet.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                } else {
                                    ForEach(coordinator.dictionaryStats.suggestedWords, id: \.self) { word in
                                        HStack {
                                            Text(word).font(.system(size: 13, design: .monospaced))
                                            Spacer()
                                            Button("Add") {
                                                coordinator.acceptSuggestedWord(word)
                                            }
                                            .buttonStyle(.plain)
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

    private func badgeColor(_ type: DictionaryEntryType) -> Color {
        switch type {
        case .jargon: DesignTokens.Colors.warningText
        case .name: DesignTokens.Colors.accent
        case .brand: DesignTokens.Colors.successText
        case .ignoreRule: DesignTokens.Colors.textSecondary
        }
    }
}

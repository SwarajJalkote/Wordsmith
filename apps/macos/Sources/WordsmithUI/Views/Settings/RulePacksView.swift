import SwiftUI

/// Settings Tab 2 — Domain Rule Packs + Live Scratchpad (`uxpilot/rule_packs_window.html`, `T4.3`).
public struct RulePacksView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var filteredPacks: [PackSummarySchema] {
        let query = coordinator.ruleSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return coordinator.packs }
        return coordinator.packs.filter {
            $0.name.lowercased().contains(query)
                || $0.description.lowercased().contains(query)
                || $0.id.lowercased().contains(query)
        }
    }

    private var filteredRules: [RuleSummarySchema] {
        let rules = coordinator.selectedPackID.flatMap { coordinator.rulesByPack[$0] } ?? []
        let query = coordinator.ruleSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return rules }
        return rules.filter {
            $0.name.lowercased().contains(query)
                || $0.message.lowercased().contains(query)
                || $0.id.lowercased().contains(query)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Topbar
            HStack(spacing: 12) {
                Text("Domain Rule Packs")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.ink)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                    TextField("Search rules or packs...", text: $coordinator.ruleSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(width: 240)
                .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 8))

                Button("+ Import TOML Pack") {
                    coordinator.statusFeedbackMessage = "TOML pack import connects via WtwFFIService.importPackToml(toml:source:)."
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.Colors.accent)
            }
            .padding(20)
            .background(DesignTokens.Colors.surface)
            Divider()

            HStack(alignment: .top, spacing: 0) {
                // Left pack list (`340px`)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("\(filteredPacks.count) PACKS")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                            Spacer()
                            Text("\(filteredPacks.reduce(0) { $0 + $1.ruleCount }) rules")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                        }
                        .padding(.horizontal, 4)

                        ForEach(filteredPacks) { pack in
                            let isSelected = coordinator.selectedPackID == pack.id
                            Button {
                                coordinator.selectPack(id: pack.id)
                            } label: {
                                CardContainer {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(pack.name)
                                                    .font(.system(size: 14, weight: .semibold))
                                                    .foregroundStyle(DesignTokens.Colors.ink)
                                                Text("\(pack.ruleCount) rules • \(pack.enabled ? (isSelected ? "Active" : "Enabled") : "Disabled")")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(pack.enabled && isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.textMuted)
                                            }
                                            Spacer()
                                            Toggle("", isOn: Binding(
                                                get: { pack.enabled },
                                                set: { newValue in coordinator.setPackEnabled(packID: pack.id, enabled: newValue) }
                                            ))
                                            .toggleStyle(.switch)
                                            .tint(DesignTokens.Colors.accent)
                                            .labelsHidden()
                                        }
                                        Text(pack.description)
                                            .font(.system(size: 12))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                            .lineLimit(2)
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(isSelected ? DesignTokens.Colors.accent.opacity(0.6) : .clear, lineWidth: 1.5)
                                    )
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
                .frame(width: DesignTokens.Layout.rulePackListWidth)
                Divider()

                // Right detail pane + live scratchpad
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let pack = coordinator.selectedPack {
                            HStack(spacing: 8) {
                                Text(pack.name)
                                    .font(.system(size: 17, weight: .semibold))
                                Text(pack.source)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 4))
                                Spacer()
                                HStack(spacing: 10) {
                                    severityLegend("Error", color: DesignTokens.Colors.error)
                                    severityLegend("Clarity", color: DesignTokens.Colors.warning)
                                    severityLegend("Style", color: DesignTokens.Colors.accent)
                                }
                            }
                        }

                        // Rule list container
                        CardContainer {
                            VStack(alignment: .leading, spacing: 0) {
                                if filteredRules.isEmpty {
                                    Text("No rules match or pack rules are not loaded from wtw-ffi yet.")
                                        .font(.system(size: 13))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                        .padding(16)
                                } else {
                                    ForEach(filteredRules) { rule in
                                        HStack(spacing: 10) {
                                            CategoryDotView(category: rule.category)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(rule.name)
                                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                                                Text(rule.message)
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                            }
                                            Spacer()
                                            Text("\(rule.hitCount) hits")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(DesignTokens.Colors.textMuted)
                                            Toggle("", isOn: Binding(
                                                get: { rule.enabled },
                                                set: { enabled in
                                                    coordinator.setRuleEnabled(packID: rule.packID, ruleID: rule.id, enabled: enabled)
                                                }
                                            ))
                                            .toggleStyle(.switch)
                                            .tint(DesignTokens.Colors.accent)
                                            .labelsHidden()
                                        }
                                        .padding(12)
                                        Divider()
                                    }
                                }
                            }
                        }

                        // Live Scratchpad container
                        CardContainer {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Label("Live Scratchpad", systemImage: "flask")
                                        .font(.system(size: 13, weight: .semibold))
                                    Spacer()
                                    Text("\(coordinator.scratchpadResult.diagnostics.count) matches")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    LocalOfflineBadgeView(label: "Local • \(max(1, coordinator.scratchpadResult.latencyUs / 1000))ms")
                                    Button("Check") {
                                        coordinator.refreshScratchpad()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                                TextEditor(text: $coordinator.scratchpadText)
                                    .font(.system(size: 14))
                                    .frame(minHeight: 120)
                                    .padding(4)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.Colors.divider, lineWidth: 1))

                                if !coordinator.scratchpadResult.diagnostics.isEmpty {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(coordinator.scratchpadResult.diagnostics) { diag in
                                                HStack(spacing: 5) {
                                                    CategoryDotView(category: diag.category)
                                                    Text(diag.ruleName)
                                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                                    Text("\"\(diag.matchedText)\"")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                                }
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 4)
                                                .background(DesignTokens.Colors.sidebarBackground, in: Capsule())
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(16)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    private func severityLegend(_ label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }
}

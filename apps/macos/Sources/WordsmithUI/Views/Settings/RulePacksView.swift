import SwiftUI

/// Settings Tab 2 — Domain Rule Packs + Live Scratchpad (`rule_packs_window.html`).
public struct RulePacksView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Topbar
            HStack(spacing: 12) {
                Text("Domain Rule Packs")
                    .font(.system(size: 20, weight: .semibold))
                Spacer()
                Text("Search rules or packs...")
                    .font(.system(size: 13))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(width: 240, alignment: .leading)
                    .background(DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 8))
                Button("Import TOML Pack") {}
                    .buttonStyle(.borderedProminent)
                    .tint(DesignTokens.Colors.accent)
            }
            .padding(20)
            .background(DesignTokens.Colors.surface)
            Divider()

            HStack(alignment: .top, spacing: 0) {
                // Left pack list (`340px`)
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(coordinator.packs) { pack in
                            Button {
                                coordinator.selectedPackID = pack.id
                            } label: {
                                CardContainer {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(pack.name)
                                                .font(.system(size: 14, weight: .semibold))
                                            Spacer()
                                            Text("\(pack.ruleCount) rules")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                                        }
                                        Text(pack.description)
                                            .font(.system(size: 12))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
                .frame(width: DesignTokens.Layout.rulePackListWidth)
                Divider()

                // Right detail pane + scratchpad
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
                            }
                        }

                        // Rule list container
                        CardContainer {
                            VStack(alignment: .leading, spacing: 0) {
                                let rules = coordinator.selectedPackID.flatMap { coordinator.rulesByPack[$0] } ?? []
                                if rules.isEmpty {
                                    Text("No rules loaded yet (wired to wtw-ffi in Phase 2).")
                                        .font(.system(size: 13))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                        .padding(16)
                                } else {
                                    ForEach(rules) { rule in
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
                                    LocalOfflineBadgeView(label: "Local • \(coordinator.scratchpadResult.latencyUs / 1000)ms")
                                }
                                TextEditor(text: $coordinator.scratchpadText)
                                    .font(.system(size: 14))
                                    .frame(minHeight: 120)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(DesignTokens.Colors.divider, lineWidth: 1))
                            }
                            .padding(16)
                        }
                    }
                    .padding(20)
                }
            }
        }
    }
}

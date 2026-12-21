import Charts
import SwiftUI

/// Settings Tab 1 — Overview dashboard (`overview_page.html`).
public struct OverviewView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var activePackCount: Int {
        coordinator.packs.filter(\.enabled).count
    }

    private var loadedRuleCount: Int {
        coordinator.packs.filter(\.enabled).reduce(0) { $0 + $1.ruleCount }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Overview")
                            .font(.system(size: 22, weight: .semibold))
                        Text("Your writing assistant at a glance. Everything below was computed on this Mac.")
                            .font(.system(size: 14))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    Spacer()
                    Toggle("Checking", isOn: Binding(
                        get: { coordinator.config.masterEnabled ?? true },
                        set: { _ in coordinator.toggleMasterChecking() }
                    ))
                    .toggleStyle(.switch)
                }

                // Privacy banner
                HStack(spacing: 12) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(DesignTokens.Colors.success, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Protected & 100% Local")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.successTextDark)
                        Text("No network requests from the checker. Password fields are never read.")
                            .font(.system(size: 12))
                            .foregroundStyle(DesignTokens.Colors.successText)
                    }
                    Spacer()
                    Text("\(coordinator.telemetry.bytesSent) bytes sent")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(DesignTokens.Colors.successText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(DesignTokens.Colors.surface, in: Capsule())
                        .overlay(Capsule().stroke(DesignTokens.Colors.success.opacity(0.3), lineWidth: 1))
                }
                .padding(14)
                .background(DesignTokens.Colors.success.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DesignTokens.Colors.success.opacity(0.25), lineWidth: 1))

                // 4 KPI Cards
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4), spacing: 16) {
                    kpiCard(
                        title: "Words checked today",
                        value: "\(coordinator.telemetry.wordsCheckedToday)",
                        subtitle: "Yesterday: \(coordinator.telemetry.wordsCheckedYesterday)"
                    )
                    kpiCard(
                        title: "Suggestions accepted",
                        value: "\(coordinator.telemetry.suggestionsAccepted)",
                        subtitle: "of \(coordinator.telemetry.suggestionsShown) shown"
                    )
                    kpiCard(
                        title: "Avg latency",
                        value: "\(coordinator.telemetry.avgLatencyMs)ms",
                        subtitle: "p99 · \(coordinator.telemetry.p99LatencyMs)ms"
                    )
                    kpiCard(
                        title: "Active packs",
                        value: "\(activePackCount)",
                        subtitle: "\(loadedRuleCount) rules loaded"
                    )
                }

                // Weekly Chart + Top Rules
                HStack(alignment: .top, spacing: 20) {
                    CardContainer {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Issues caught this week")
                                .font(.system(size: 15, weight: .semibold))
                            Chart(coordinator.telemetry.weeklyIssues) { day in
                                BarMark(x: .value("Day", day.dayLabel), y: .value("Count", day.grammar))
                                    .foregroundStyle(DesignTokens.Colors.error)
                                BarMark(x: .value("Day", day.dayLabel), y: .value("Count", day.clarity))
                                    .foregroundStyle(DesignTokens.Colors.warning)
                                BarMark(x: .value("Day", day.dayLabel), y: .value("Count", day.style))
                                    .foregroundStyle(DesignTokens.Colors.accent)
                            }
                            .frame(height: 260)
                        }
                        .padding(20)
                    }
                    .frame(maxWidth: .infinity)

                    CardContainer {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Top rules")
                                    .font(.system(size: 15, weight: .semibold))
                                Spacer()
                                Button("Manage packs") {
                                    coordinator.openSettings(tab: .rulePacks)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(DesignTokens.Colors.accent)
                                .font(.system(size: 12, weight: .medium))
                            }

                            if coordinator.telemetry.topRules.isEmpty {
                                Text("No rule hits recorded yet.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DesignTokens.Colors.textMuted)
                            } else {
                                ForEach(coordinator.telemetry.topRules) { rule in
                                    HStack(spacing: 8) {
                                        CategoryDotView(category: rule.category)
                                        Text(rule.ruleName)
                                            .font(.system(size: 13, design: .monospaced))
                                        Spacer()
                                        Text("\(rule.hitCount)")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    }
                                }
                            }

                            Divider()

                            Text("CURRENTLY WATCHING")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                            ForEach(coordinator.appRoutes.prefix(4)) { route in
                                Text("\(route.displayName) • \(route.mode.displayTitle)")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                            }
                        }
                        .padding(20)
                    }
                    .frame(width: 300)
                }
            }
            .padding(24)
        }
    }

    private func kpiCard(title: String, value: String, subtitle: String) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Text(value)
                    .font(.system(size: 26, weight: .medium, design: .monospaced))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(DesignTokens.Colors.textMuted)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

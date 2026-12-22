import Charts
import SwiftUI

/// Settings Tab 1 — Overview dashboard (`uxpilot/overview_page.html`, `T4.2`).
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

    private var acceptanceSubtitle: String {
        let shown = coordinator.telemetry.suggestionsShown
        guard shown > 0 else { return "of 0 shown · 0%" }
        let pct = Int((Double(coordinator.telemetry.suggestionsAccepted) / Double(shown) * 100.0).rounded())
        return "of \(shown) shown · \(pct)%"
    }

    private var wordDeltaSubtitle: String {
        let today = Int(coordinator.telemetry.wordsCheckedToday)
        let yesterday = Int(coordinator.telemetry.wordsCheckedYesterday)
        guard yesterday > 0 else { return "Yesterday: \(yesterday)" }
        let delta = Int((Double(today - yesterday) / Double(yesterday) * 100.0).rounded())
        let sign = delta >= 0 ? "+" : ""
        return "\(sign)\(delta)% vs yesterday"
    }

    private var chartSeries: [OverviewChartPoint] {
        var points: [OverviewChartPoint] = []
        for day in coordinator.telemetry.weeklyIssues {
            points.append(OverviewChartPoint(day: day.dayLabel, category: "Grammar", count: day.grammar))
            points.append(OverviewChartPoint(day: day.dayLabel, category: "Clarity", count: day.clarity))
            points.append(OverviewChartPoint(day: day.dayLabel, category: "Style", count: day.style))
        }
        return points
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Overview")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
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
                    .tint(DesignTokens.Colors.accent)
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
                        subtitle: wordDeltaSubtitle,
                        highlightSubtitle: coordinator.telemetry.wordsCheckedToday >= coordinator.telemetry.wordsCheckedYesterday && coordinator.telemetry.wordsCheckedYesterday > 0
                    )
                    kpiCard(
                        title: "Suggestions accepted",
                        value: "\(coordinator.telemetry.suggestionsAccepted)",
                        subtitle: acceptanceSubtitle,
                        highlightSubtitle: false
                    )
                    kpiCard(
                        title: "Avg latency",
                        value: "\(coordinator.telemetry.avgLatencyMs)ms",
                        subtitle: "p99 · \(coordinator.telemetry.p99LatencyMs)ms",
                        highlightSubtitle: false
                    )
                    kpiCard(
                        title: "Active packs",
                        value: "\(activePackCount)",
                        subtitle: "\(loadedRuleCount) rules loaded",
                        highlightSubtitle: false
                    )
                }

                // Weekly Stacked Chart + Top Rules
                HStack(alignment: .top, spacing: 20) {
                    CardContainer {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Issues caught this week")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text("By category")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                }
                                Spacer()
                                HStack(spacing: 12) {
                                    legendItem("Grammar", color: DesignTokens.Colors.error)
                                    legendItem("Clarity", color: DesignTokens.Colors.warning)
                                    legendItem("Style", color: DesignTokens.Colors.accent)
                                }
                            }

                            Chart(chartSeries) { point in
                                BarMark(
                                    x: .value("Day", point.day),
                                    y: .value("Issues", point.count)
                                )
                                .foregroundStyle(by: .value("Category", point.category))
                            }
                            .chartForegroundStyleScale([
                                "Grammar": DesignTokens.Colors.error,
                                "Clarity": DesignTokens.Colors.warning,
                                "Style": DesignTokens.Colors.accent
                            ])
                            .chartLegend(.hidden)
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
                                    .padding(.vertical, 8)
                            } else {
                                ForEach(coordinator.telemetry.topRules) { rule in
                                    HStack(spacing: 8) {
                                        CategoryDotView(category: rule.category)
                                        Text(rule.ruleName)
                                            .font(.system(size: 13, design: .monospaced))
                                            .lineLimit(1)
                                        Spacer()
                                        Text("\(rule.hitCount)")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    }
                                    .padding(.vertical, 2)
                                }
                            }

                            Divider()

                            Text("CURRENTLY WATCHING")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DesignTokens.Colors.textMuted)

                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(coordinator.appRoutes.prefix(4)) { route in
                                    HStack(spacing: 6) {
                                        Image(systemName: route.mode == .hardBlocked ? "lock.fill" : "app.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(route.mode == .hardBlocked ? DesignTokens.Colors.textMuted : DesignTokens.Colors.accent)
                                        Text(route.mode == .hardBlocked ? "\(route.displayName) paused" : route.displayName)
                                            .font(.system(size: 12))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(DesignTokens.Colors.sidebarBackground, in: Capsule())
                                }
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

    private func legendItem(_ title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }

    private func kpiCard(title: String, value: String, subtitle: String, highlightSubtitle: Bool) -> some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Text(value)
                    .font(.system(size: 26, weight: .medium, design: .monospaced))
                    .foregroundStyle(DesignTokens.Colors.ink)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(highlightSubtitle ? DesignTokens.Colors.successText : DesignTokens.Colors.textMuted)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct OverviewChartPoint: Identifiable {
    let day: String
    let category: String
    let count: Int
    var id: String { "\(day)-\(category)" }
}

import SwiftUI

/// Settings Tab 4 — Local AI Engine (`local_ai_engine_window.html`).
public struct LocalAIEngineView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Local AI Engine")
                        .font(.system(size: 22, weight: .semibold))
                    Text("Fast deterministic Rust linting runs always. Optionally enable a quantized local model for tone and phrasing rewrites.")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                // Mode selector
                HStack(spacing: 16) {
                    modeCard(
                        title: "Deterministic Only",
                        subtitle: "Rust linter • <5ms latency • 0 MB GPU",
                        mode: .deterministicOnly
                    )
                    modeCard(
                        title: "Hybrid Local AI",
                        subtitle: "Rust linter + On-device SLM for full-sentence rewrites",
                        mode: .hybridLocalAI
                    )
                }

                // Hardware telemetry bar
                CardContainer {
                    HStack(spacing: 16) {
                        Label(
                            "Detected: \(coordinator.hardware.chipFamily) (\(coordinator.hardware.unifiedMemoryGB) GB Unified Memory)",
                            systemImage: "cpu"
                        )
                        .font(.system(size: 13))
                        Divider().frame(height: 20)
                        LocalOfflineBadgeView(
                            label: coordinator.hardware.metalAvailable ? "Metal Acceleration Ready" : "Metal Pending"
                        )
                        Spacer()
                        Text(String(format: "Model RAM %.1f / %d GB", coordinator.hardware.modelRamUsedGB, coordinator.hardware.unifiedMemoryGB))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    .padding(14)
                }

                // Model catalog
                VStack(alignment: .leading, spacing: 12) {
                    Text("MODEL CATALOG")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DesignTokens.Colors.textMuted)

                    ForEach(coordinator.models) { model in
                        CardContainer {
                            HStack(spacing: 14) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(model.displayName)
                                            .font(.system(size: 15, weight: .semibold))
                                        Text("(\(model.quantization))")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    }
                                    Text("\(model.diskSizeLabel) • \(model.useCase)")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                }
                                Spacer()
                                Button("Download") {}
                                    .buttonStyle(.bordered)
                            }
                            .padding(16)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    private func modeCard(title: String, subtitle: String, mode: EngineModeSchema) -> some View {
        let isSelected = coordinator.config.slm.mode == mode
        return Button {
            coordinator.config.slm.mode = mode
        } label: {
            CardContainer {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isSelected ? DesignTokens.Colors.accent : Color.clear, lineWidth: 2)
                )
            }
        }
        .buttonStyle(.plain)
    }
}

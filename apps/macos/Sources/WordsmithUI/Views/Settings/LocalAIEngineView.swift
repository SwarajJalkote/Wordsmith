import SwiftUI

/// Settings Tab 4 — Local AI Engine (`uxpilot/local_ai_engine_window.html`, `T4.5`).
public struct LocalAIEngineView: View {
    @ObservedObject public var coordinator: AppCoordinator

    public init(coordinator: AppCoordinator) {
        self.coordinator = coordinator
    }

    private var isHybridMode: Bool {
        coordinator.config.slm.mode == .hybridLocalAI
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Local AI Engine")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                    Text("Fast deterministic Rust linting runs always. Optionally enable a quantized local model for tone and phrasing rewrites.")
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                // 1-Click Local AI (Ollama — Zero Docker)
                CardContainer {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("1-Click Local AI (Ollama — Zero Docker)")
                                    .font(.system(size: 14, weight: .semibold))
                                if coordinator.ollamaStatus.connected && coordinator.ollamaStatus.hasRecommendedModel {
                                    Text("Connected — \(LocalOllamaClient.recommendedModel) ready locally (0 external bytes).")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.successText)
                                } else if coordinator.ollamaStatus.connected {
                                    Text("Ollama running — click once to download \(LocalOllamaClient.recommendedModel) (1.4 GB).")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                } else {
                                    Text("Ollama not detected on this Mac. Install once for local AI rewrites, or keep using instant built-in checks.")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                }
                            }
                            Spacer()
                            Button("Recheck") {
                                coordinator.refreshOllamaStatus()
                            }
                            .buttonStyle(.bordered)
                        }

                        if coordinator.ollamaStatus.connected && !coordinator.ollamaStatus.hasRecommendedModel {
                            HStack(spacing: 10) {
                                Button(coordinator.ollamaPulling ? "Downloading…" : "Download \(LocalOllamaClient.recommendedModel) (1.4 GB)") {
                                    coordinator.pullRecommendedOllamaModel()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DesignTokens.Colors.accent)
                                .disabled(coordinator.ollamaPulling)
                            }
                        } else if !coordinator.ollamaStatus.connected {
                            HStack(spacing: 10) {
                                if let url = URL(string: "https://ollama.com/download") {
                                    Link("Install Ollama (Recommended)", destination: url)
                                        .buttonStyle(.borderedProminent)
                                        .tint(DesignTokens.Colors.accent)
                                }
                                Button("Bundled .gguf Engine (Coming Soon)") {}
                                    .buttonStyle(.bordered)
                                    .disabled(true)
                            }
                        }

                        if coordinator.ollamaPulling || !coordinator.ollamaPullLabel.isEmpty {
                            ProgressView(value: coordinator.ollamaPullFraction)
                                .tint(DesignTokens.Colors.accent)
                            Text(coordinator.ollamaPullLabel)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                    }
                    .padding(16)
                }

                // Mode selector
                HStack(spacing: 16) {
                    modeCard(
                        title: "Deterministic Only",
                        badge: "Recommended",
                        subtitle: "Rust linter • <5ms latency • 0 MB GPU",
                        mode: .deterministicOnly,
                        icon: "bolt.fill"
                    )
                    modeCard(
                        title: "Hybrid Local AI",
                        badge: nil,
                        subtitle: "Rust linter + On-device SLM for full-sentence rewrites • Runs on Apple Silicon",
                        mode: .hybridLocalAI,
                        icon: "sparkles"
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
                        HStack(spacing: 8) {
                            Text("Model RAM")
                                .font(.system(size: 11))
                                .foregroundStyle(DesignTokens.Colors.textMuted)
                            ProgressView(
                                value: coordinator.hardware.unifiedMemoryGB > 0
                                    ? min(1, coordinator.hardware.modelRamUsedGB / Double(coordinator.hardware.unifiedMemoryGB))
                                    : 0
                            )
                            .tint(DesignTokens.Colors.accent)
                            .frame(width: 90)
                            Text(String(format: "%.1f / %d GB", coordinator.hardware.modelRamUsedGB, coordinator.hardware.unifiedMemoryGB))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                    }
                    .padding(14)
                }

                // Model catalog
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("MODEL CATALOG")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DesignTokens.Colors.textMuted)
                        Spacer()
                        Label("Models run fully on-device", systemImage: "lock.fill")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(DesignTokens.Colors.successText)
                    }

                    ForEach(coordinator.models) { model in
                        let isLoaded = model.state == .loaded || coordinator.config.slm.activeModelID == model.id
                        CardContainer {
                            HStack(spacing: 14) {
                                Image(systemName: isLoaded ? "cube.fill" : "cube")
                                    .font(.system(size: 16))
                                    .foregroundStyle(isLoaded ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                                    .frame(width: 36, height: 36)
                                    .background(isLoaded ? DesignTokens.Colors.accentSoft : DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 8))

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(model.displayName)
                                            .font(.system(size: 15, weight: .semibold))
                                        Text("(\(model.quantization))")
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                                        if isLoaded {
                                            Text("Active")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(DesignTokens.Colors.successText)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(DesignTokens.Colors.success.opacity(0.12), in: Capsule())
                                        }
                                    }
                                    let speed = model.estimatedSpeedLabel.map { " • \($0)" } ?? ""
                                    Text("\(model.diskSizeLabel)\(speed) • \(model.useCase)")
                                        .font(.system(size: 12))
                                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                                }
                                Spacer()
                                modelActionControls(model: model, isLoaded: isLoaded)
                            }
                            .padding(16)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isLoaded ? DesignTokens.Colors.accent.opacity(0.45) : .clear, lineWidth: 1.5)
                            )
                        }
                    }
                }
                .opacity(isHybridMode ? 1.0 : 0.48)
                .allowsHitTesting(isHybridMode)

                // Optional BYOK Cloud AI (off by default; zero outbound calls unless user opts in)
                CardContainer {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("Optional Cloud AI (BYOK)")
                                        .font(.system(size: 14, weight: .semibold))
                                    Text("Off by default")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(DesignTokens.Colors.textMuted)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(DesignTokens.Colors.sidebarBackground, in: Capsule())
                                }
                                Text("Bring your own fast/low-cost API key stored in macOS Keychain (com.wordsmith.byok). Password fields and blocked apps are always excluded.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                            }
                            Spacer()
                            Toggle("", isOn: $coordinator.byokEnabled)
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                        HStack(spacing: 12) {
                            Picker("Provider", selection: $coordinator.byokProvider) {
                                Text("Gemini Flash-Lite").tag("gemini_flash_lite")
                                Text("OpenAI Nano / Mini").tag("openai_mini")
                                Text("Claude Haiku").tag("claude_haiku")
                                Text("Groq (Llama 3.1 8B)").tag("groq")
                                Text("OpenAI-Compatible").tag("openai_compatible")
                            }
                            .frame(maxWidth: 260)
                            .disabled(!coordinator.byokEnabled)
                            Spacer()
                            LocalOfflineBadgeView(label: coordinator.byokKeySaved ? "Keychain Ready" : "Local: 0 bytes sent")
                        }
                        HStack(spacing: 10) {
                            SecureField("Paste API key (stored in macOS Keychain)", text: $coordinator.byokKeyInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Save Key") {
                                coordinator.saveByokKey()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DesignTokens.Colors.accent)
                            .disabled(coordinator.byokKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            Button("Remove Key") {
                                coordinator.removeByokKey()
                            }
                            .buttonStyle(.bordered)
                            .disabled(!coordinator.byokKeySaved)
                        }
                        Text(coordinator.byokStatusLabel)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(coordinator.byokKeySaved ? DesignTokens.Colors.successText : DesignTokens.Colors.textMuted)
                    }
                    .padding(16)
                }
            }
            .padding(24)
        }
    }

    @ViewBuilder
    private func modelActionControls(model: LocalModelDescriptor, isLoaded: Bool) -> some View {
        switch model.state {
        case .loaded:
            HStack(spacing: 8) {
                LocalOfflineBadgeView(label: "Loaded")
                Button("Delete") {
                    coordinator.removeLocalModel(id: model.id)
                }
                .buttonStyle(.bordered)
                .tint(DesignTokens.Colors.error)
            }
        case .downloaded:
            HStack(spacing: 8) {
                Button("Activate") {
                    coordinator.setActiveLocalModel(id: model.id)
                }
                .buttonStyle(.borderedProminent)
                .tint(DesignTokens.Colors.accent)
                Button("Delete") {
                    coordinator.removeLocalModel(id: model.id)
                }
                .buttonStyle(.bordered)
            }
        case .downloading(let progress):
            HStack(spacing: 8) {
                ProgressView(value: progress).frame(width: 90)
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 11, design: .monospaced))
            }
        case .notDownloaded:
            Button(isLoaded ? "Loaded" : "Select") {
                coordinator.setActiveLocalModel(id: model.id)
            }
            .buttonStyle(.borderedProminent)
            .tint(DesignTokens.Colors.accent)
        }
    }

    private func modeCard(title: String, badge: String?, subtitle: String, mode: EngineModeSchema, icon: String) -> some View {
        let isSelected = coordinator.config.slm.mode == mode
        return Button {
            coordinator.setEngineMode(mode)
        } label: {
            CardContainer {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: icon)
                            .font(.system(size: 14))
                            .foregroundStyle(isSelected ? .white : DesignTokens.Colors.textSecondary)
                            .frame(width: 30, height: 30)
                            .background(isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.sidebarBackground, in: RoundedRectangle(cornerRadius: 8))
                        Spacer()
                        Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.textMuted)
                    }
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DesignTokens.Colors.successText)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(DesignTokens.Colors.success.opacity(0.12), in: Capsule())
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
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

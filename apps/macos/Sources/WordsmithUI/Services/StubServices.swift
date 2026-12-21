import Foundation

// Pure structural stubs matching `uxpilot/` screen structure. No business logic, AX hooks, file I/O, or networking.

public struct StubEngineService: EngineServiceProtocol {
    public let engineVersion = "v0.4"

    public init() {}

    public func lint(text: String, packIDs: [String]) -> LintResultSchema {
        .empty
    }

    public func fetchPacks() -> [PackSummarySchema] {
        [
            PackSummarySchema(
                id: "general",
                name: "General Prose",
                domain: "general",
                version: "0.1.0",
                description: "Core grammar, spelling, clarity, and punctuation rules",
                alwaysOn: true,
                enabled: true,
                ruleCount: 0,
                source: "general/base.toml"
            ),
            PackSummarySchema(
                id: "tech-docs",
                name: "Technical Docs",
                domain: "technical-documentation",
                version: "0.1.0",
                description: "Active voice, API naming, concise steps",
                alwaysOn: false,
                enabled: true,
                ruleCount: 0,
                source: "tech-docs/clarity.toml"
            ),
            PackSummarySchema(
                id: "legal",
                name: "Legal & Contracts",
                domain: "legal",
                version: "0.1.0",
                description: "Ambiguous obligations, defined-term drift",
                alwaysOn: false,
                enabled: true,
                ruleCount: 0,
                source: "legal/contracts.toml"
            ),
            PackSummarySchema(
                id: "academic",
                name: "Academic Writing",
                domain: "academic",
                version: "0.1.0",
                description: "Hedging, citation style, passive balance",
                alwaysOn: false,
                enabled: false,
                ruleCount: 0,
                source: "academic/writing.toml"
            ),
            PackSummarySchema(
                id: "prompt-optimizer",
                name: "AI Prompt Optimizer",
                domain: "ai-prompts",
                version: "0.1.0",
                description: "Removes filler, sharpens constraints",
                alwaysOn: false,
                enabled: true,
                ruleCount: 0,
                source: "prompt-optimizer/prompts.toml"
            )
        ]
    }

    public func fetchRules(packID: String) -> [RuleSummarySchema] {
        []
    }
}

public struct StubConfigStore: ConfigStoreProtocol {
    public init() {}

    public func loadConfig() -> MacosConfigSchema {
        MacosConfigSchema(
            masterEnabled: true,
            privacy: PrivacyConfigSchema(
                hardBlockedBundleIDs: ["com.1password.1password"],
                shieldedBundleIDs: ["com.apple.Terminal", "com.googlecode.iterm2"]
            )
        )
    }

    public func saveConfig(_ config: MacosConfigSchema) {}

    public func loadAppRoutes() -> [AppRouteRecord] {
        [
            AppRouteRecord(
                bundleID: "md.obsidian",
                displayName: "Obsidian",
                subtitle: "md.obsidian",
                mode: .active,
                assignedPackID: "tech-docs"
            ),
            AppRouteRecord(
                bundleID: "com.tinyspeck.slackmacgap",
                displayName: "Slack",
                subtitle: "com.tinyspeck.slackmacgap",
                mode: .active,
                assignedPackID: "chat-and-prompts"
            ),
            AppRouteRecord(
                bundleID: "com.apple.mail",
                displayName: "Apple Mail",
                subtitle: "com.apple.mail",
                mode: .active,
                assignedPackID: "professional-email"
            ),
            AppRouteRecord(
                bundleID: "com.1password.1password",
                displayName: "1Password",
                subtitle: "com.1password.1password",
                mode: .hardBlocked,
                assignedPackID: nil
            ),
            AppRouteRecord(
                bundleID: "com.apple.Terminal",
                displayName: "Terminal / iTerm2",
                subtitle: "2 apps",
                mode: .shieldedPaused,
                assignedPackID: nil
            )
        ]
    }
}

public struct StubDictionaryStore: DictionaryStoreProtocol {
    public init() {}

    public func loadEntries() -> [DictionaryEntrySchema] { [] }
    public func loadStats() -> DictionaryStatsSchema { .empty }
    public func addEntry(_ entry: DictionaryEntrySchema) {}
    public func removeEntry(id: String) {}
}

public struct StubTelemetryStore: TelemetryStoreProtocol {
    public init() {}

    public func loadSnapshot() -> TelemetrySnapshotSchema { .empty() }
}

public struct StubPermissionService: PermissionServiceProtocol {
    public init() {}

    public func isAccessibilityTrusted() -> Bool { false }
    public func requestAccessibilityPermission() {}
}

public struct StubLocalAIService: LocalAIServiceProtocol {
    public init() {}

    public func detectHardware() -> HardwareProfileSchema { .unknown }

    public func listModels() -> [LocalModelDescriptor] {
        [
            LocalModelDescriptor(
                id: "qwen-2.5-1.5b-q4",
                displayName: "Qwen-2.5-1.5B-Instruct",
                quantization: "Q4",
                diskSizeLabel: "1.1 GB disk",
                estimatedSpeedLabel: "~28ms/token",
                useCase: "Balanced tone & phrasing",
                state: .notDownloaded
            ),
            LocalModelDescriptor(
                id: "phi-4-mini-q4",
                displayName: "Phi-4-Mini",
                quantization: "Q4",
                diskSizeLabel: "2.3 GB disk",
                estimatedSpeedLabel: nil,
                useCase: "Best for legal & structured prose",
                state: .notDownloaded
            ),
            LocalModelDescriptor(
                id: "smollm2-360m-q8",
                displayName: "SmolLM2-360M",
                quantization: "Q8",
                diskSizeLabel: "380 MB disk",
                estimatedSpeedLabel: nil,
                useCase: "Ultra-lightweight",
                state: .notDownloaded
            )
        ]
    }
}

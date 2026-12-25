import Foundation
import WordsmithUI

/// Live macOS hardware profiler & recommended local AI model catalog (Ollama `qwen3:1.7b`).
struct MacosLocalAIService: LocalAIServiceProtocol {
    func detectHardware() -> HardwareProfileSchema {
        let memGB = Int((Double(ProcessInfo.processInfo.physicalMemory) / (1024 * 1024 * 1024)).rounded())
        #if arch(arm64)
        return HardwareProfileSchema(
            chipFamily: "Apple Silicon",
            unifiedMemoryGB: max(memGB, 1),
            metalAvailable: true,
            modelRamUsedGB: 0
        )
        #else
        return HardwareProfileSchema(
            chipFamily: "Intel x86_64",
            unifiedMemoryGB: max(memGB, 1),
            metalAvailable: false,
            modelRamUsedGB: 0
        )
        #endif
    }

    func listModels() -> [LocalModelDescriptor] {
        [
            LocalModelDescriptor(
                id: "qwen3:1.7b",
                displayName: "Qwen3 1.7B",
                quantization: "Q4_K_M",
                diskSizeLabel: "1.4 GB",
                estimatedSpeedLabel: "~40 tok/s",
                useCase: "Recommended · Best balance for grammar, clarity & tone via Ollama",
                state: .notDownloaded
            )
        ]
    }
}

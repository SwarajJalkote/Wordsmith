import Foundation
import Testing
@testable import WordsmithUI

@Suite("Local Ollama Client (Zero Docker)")
struct LocalOllamaClientTests {
    @Test("Rejects non-local endpoints and accepts loopback")
    func loopbackPrivacyLock() {
        #expect(LocalOllamaClient.isLocalEndpoint("http://127.0.0.1:11434"))
        #expect(LocalOllamaClient.isLocalEndpoint("http://localhost:11434"))
        #expect(LocalOllamaClient.isLocalEndpoint("http://[::1]:11434"))

        #expect(!LocalOllamaClient.isLocalEndpoint("https://api.example.com"))
        #expect(!LocalOllamaClient.isLocalEndpoint("http://192.168.1.50:11434"))
        #expect(throws: Error.self) {
            _ = try LocalOllamaClient(endpoint: "http://evil.example.com:11434")
        }
    }

    @Test("Parses /api/tags and detects qwen3:1.7b")
    func parsesTags() {
        let data = Data(#"{"models":[{"name":"qwen3:1.7b"}]}"#.utf8)
        let status = LocalOllamaClient.parseTags(endpoint: LocalOllamaClient.defaultEndpoint, data: data)
        #expect(status.connected)
        #expect(status.hasRecommendedModel)
        #expect(status.models == ["qwen3:1.7b"])
    }

    @Test("Parses NDJSON pull progress lines")
    func parsesPullLine() {
        let prog = LocalOllamaClient.parsePullLine(#"{"status":"downloading","completed":700,"total":1400}"#)
        #expect(prog?.status == "downloading")
        #expect(prog?.fraction == 0.5)
    }
}

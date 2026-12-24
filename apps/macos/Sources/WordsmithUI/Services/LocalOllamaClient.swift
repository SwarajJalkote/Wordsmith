import Foundation

public struct OllamaStatusSnapshot: Sendable, Equatable {
    public let connected: Bool
    public let endpoint: String
    public let models: [String]
    public let hasRecommendedModel: Bool
    public let error: String?

    public static let checking = OllamaStatusSnapshot(
        connected: false,
        endpoint: LocalOllamaClient.defaultEndpoint,
        models: [],
        hasRecommendedModel: false,
        error: nil
    )
}

public struct OllamaPullProgress: Sendable, Equatable {
    public let status: String
    public let completedBytes: Int64
    public let totalBytes: Int64

    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(completedBytes) / Double(totalBytes)))
    }
}

/// Zero-Docker client for a local Ollama instance (`http://127.0.0.1:11434`).
/// Hard-locked strictly to loopback hosts (`127.0.0.1`, `localhost`, `::1`).
public final class LocalOllamaClient: Sendable {
    public static let defaultEndpoint = "http://127.0.0.1:11434"
    public static let recommendedModel = "qwen3:1.7b"

    public let endpoint: String

    public init(endpoint: String = LocalOllamaClient.defaultEndpoint) throws {
        guard Self.isLocalEndpoint(endpoint) else {
            throw NSError(
                domain: "Wordsmith.LocalOllama",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Refusing non-local Ollama endpoint '\(endpoint)' (privacy lock)."]
            )
        }
        self.endpoint = endpoint.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    public static func isLocalEndpoint(_ raw: String) -> Bool {
        guard let url = URL(string: raw),
              url.scheme?.lowercased() == "http",
              let host = url.host?.lowercased() else {
            return false
        }
        return host == "127.0.0.1" || host == "localhost" || host == "::1" || host == "[::1]"
    }

    public static func parseTags(endpoint: String, data: Data, recommendedModel: String = LocalOllamaClient.recommendedModel) -> OllamaStatusSnapshot {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["models"] as? [[String: Any]] else {
            return OllamaStatusSnapshot(connected: true, endpoint: endpoint, models: [], hasRecommendedModel: false, error: nil)
        }
        let names = list.compactMap { $0["name"] as? String }.filter { !$0.isEmpty }
        let hasRec = names.contains { $0.lowercased().hasPrefix(recommendedModel.lowercased()) }
        return OllamaStatusSnapshot(connected: true, endpoint: endpoint, models: names, hasRecommendedModel: hasRec, error: nil)
    }

    public static func parsePullLine(_ line: String) -> OllamaPullProgress? {
        guard !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let status = obj["status"] as? String ?? ""
        let completed = (obj["completed"] as? NSNumber)?.int64Value ?? 0
        let total = (obj["total"] as? NSNumber)?.int64Value ?? 0
        return OllamaPullProgress(status: status, completedBytes: completed, totalBytes: total)
    }

    public func probe() async -> OllamaStatusSnapshot {
        guard let url = URL(string: "\(endpoint)/api/tags") else {
            return OllamaStatusSnapshot(connected: false, endpoint: endpoint, models: [], hasRecommendedModel: false, error: "Invalid URL")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 2
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return OllamaStatusSnapshot(connected: false, endpoint: endpoint, models: [], hasRecommendedModel: false, error: "Unexpected response")
            }
            return Self.parseTags(endpoint: endpoint, data: data)
        } catch {
            return OllamaStatusSnapshot(connected: false, endpoint: endpoint, models: [], hasRecommendedModel: false, error: error.localizedDescription)
        }
    }

    public func pullModel(
        _ model: String = LocalOllamaClient.recommendedModel,
        onProgress: @escaping @Sendable (OllamaPullProgress) -> Void
    ) async throws {
        guard let url = URL(string: "\(endpoint)/api/pull") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["name": model, "stream": true])
        let (bytes, _) = try await URLSession.shared.bytes(for: req)
        for try await line in bytes.lines {
            if let progress = Self.parsePullLine(line) {
                onProgress(progress)
            }
        }
    }
}

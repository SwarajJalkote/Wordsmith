import Foundation
import Security

public protocol ByokSecretStoreProtocol: Sendable {
    func setKey(provider: String, secret: String) throws
    func getKey(provider: String) -> String?
    func deleteKey(provider: String) -> Bool
    func hasKey(provider: String) -> Bool
}

public extension ByokSecretStoreProtocol {
    func hasKey(provider: String) -> Bool {
        guard let key = getKey(provider: provider) else { return false }
        return !key.isEmpty
    }
}

public enum ByokKeychainError: Error, Equatable, LocalizedError {
    case invalidProvider(String)
    case osStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .invalidProvider(let p): "Invalid provider identifier: '\(p)'"
        case .osStatus(let s): "macOS Keychain error (OSStatus \(s))"
        }
    }
}

public enum ByokKeychainKeys {
    public static let service = "com.wordsmith.byok"

    public static func account(for provider: String) throws -> String {
        let clean = provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        guard !clean.isEmpty, clean.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw ByokKeychainError.invalidProvider(provider)
        }
        return clean
    }
}

/// In-memory secret store used for unit tests and preview stubs.
public final class InMemoryByokSecretStore: ByokSecretStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]

    public init() {}

    public func setKey(provider: String, secret: String) throws {
        let account = try ByokKeychainKeys.account(for: provider)
        lock.lock(); defer { lock.unlock() }
        if secret.isEmpty {
            storage.removeValue(forKey: account)
        } else {
            storage[account] = secret
        }
    }

    public func getKey(provider: String) -> String? {
        guard let account = try? ByokKeychainKeys.account(for: provider) else { return nil }
        lock.lock(); defer { lock.unlock() }
        return storage[account]
    }

    @discardableResult
    public func deleteKey(provider: String) -> Bool {
        guard let account = try? ByokKeychainKeys.account(for: provider) else { return false }
        lock.lock(); defer { lock.unlock() }
        return storage.removeValue(forKey: account) != nil
    }
}

/// Production macOS Keychain secret store backed directly by `Security.framework`.
/// API keys are never written to `macos.toml` or plain-text files.
public struct MacosKeychainSecretStore: ByokSecretStoreProtocol {
    public init() {}

    public func setKey(provider: String, secret: String) throws {
        let account = try ByokKeychainKeys.account(for: provider)
        if secret.isEmpty {
            _ = deleteKey(provider: provider)
            return
        }
        let data = Data(secret.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: ByokKeychainKeys.service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        var addQuery = query
        attributes.forEach { addQuery[$0.key] = $0.value }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw ByokKeychainError.osStatus(addStatus)
        }
    }

    public func getKey(provider: String) -> String? {
        guard let account = try? ByokKeychainKeys.account(for: provider) else { return nil }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: ByokKeychainKeys.service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func deleteKey(provider: String) -> Bool {
        guard let account = try? ByokKeychainKeys.account(for: provider) else { return false }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: ByokKeychainKeys.service,
            kSecAttrAccount as String: account,
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}

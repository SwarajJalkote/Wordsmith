import Testing
@testable import WordsmithUI

@Suite("BYOK Keychain Secret Store")
struct ByokKeychainStoreTests {
    @Test("Validates and normalizes provider account names")
    func validatesProviders() throws {
        #expect(try ByokKeychainKeys.account(for: "Gemini_Flash_Lite") == "gemini_flash_lite")
        #expect(throws: ByokKeychainError.self) {
            _ = try ByokKeychainKeys.account(for: "bad/provider")
        }
        #expect(throws: ByokKeychainError.self) {
            _ = try ByokKeychainKeys.account(for: "")
        }
    }

    @Test("InMemory store round-trips, overwrites, and deletes keys")
    func inMemoryRoundTrip() throws {
        let store = InMemoryByokSecretStore()
        #expect(!store.hasKey(provider: "groq"))
        try store.setKey(provider: "groq", secret: "test-key-1")
        #expect(store.getKey(provider: "groq") == "test-key-1")
        try store.setKey(provider: "groq", secret: "")
        #expect(!store.hasKey(provider: "groq"))
    }

    @Test("Coordinator save and remove key updates Keychain status")
    @MainActor
    func coordinatorByokLifecycle() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.bootstrap()
        #expect(!coordinator.byokKeySaved)
        coordinator.byokKeyInput = "demo-secret-123"
        coordinator.saveByokKey()
        #expect(coordinator.byokKeySaved)
        #expect(coordinator.byokKeyInput.isEmpty)
        coordinator.removeByokKey()
        #expect(!coordinator.byokKeySaved)
    }
}

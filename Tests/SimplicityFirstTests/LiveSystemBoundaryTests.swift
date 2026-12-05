import Foundation
import SimplicityFirstCore
import Testing

@MainActor
struct LiveSystemBoundaryTests {
    @Test func topicPersistsInUserDefaultsAndAccessTokenNeverStoredInUserDefaults() {
        let suiteName = "com.simplicityfirst.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let keychainService = "com.simplicityfirst.tests.\(UUID().uuidString)"
        let tokenStore = KeychainTokenStore(service: keychainService, account: "test-token")
        defer { tokenStore.save(nil) }

        let boundary = LiveSystemBoundary(
            defaults: defaults,
            tokenStore: tokenStore,
            ntfyClient: NtfyClient()
        )

        boundary.saveTopic("sf-0123456789abcdef0123456789abcdef")
        #expect(boundary.loadTopic() == "sf-0123456789abcdef0123456789abcdef")

        boundary.saveAccessToken("tk_keychain_only_secret")
        #expect(boundary.loadAccessToken() == "tk_keychain_only_secret")

        // Verify the secret never leaked into UserDefaults.
        let storedValues = defaults.dictionaryRepresentation().values.compactMap { $0 as? String }
        #expect(!storedValues.contains(where: { $0.contains("tk_keychain_only_secret") }))

        // Verify update and deletion in Keychain.
        boundary.saveAccessToken("tk_rotated_secret")
        #expect(boundary.loadAccessToken() == "tk_rotated_secret")

        boundary.saveAccessToken(nil)
        #expect(boundary.loadAccessToken() == nil)
    }
}

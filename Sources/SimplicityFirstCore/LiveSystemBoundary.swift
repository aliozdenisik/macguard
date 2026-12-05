import Foundation

@MainActor
public final class LiveSystemBoundary: SystemBoundary {
    private static let topicKey = "simplicityFirst.ntfyTopic"

    private let defaults: UserDefaults
    private let tokenStore: KeychainTokenStore
    private let ntfyClient: NtfyClient

    public init(
        defaults: UserDefaults = .standard,
        tokenStore: KeychainTokenStore = KeychainTokenStore(),
        ntfyClient: NtfyClient = NtfyClient()
    ) {
        self.defaults = defaults
        self.tokenStore = tokenStore
        self.ntfyClient = ntfyClient
    }

    public func loadTopic() -> String? {
        defaults.string(forKey: Self.topicKey)
    }

    public func saveTopic(_ topic: String) {
        defaults.set(topic, forKey: Self.topicKey)
    }

    public func loadAccessToken() -> String? {
        tokenStore.load()
    }

    public func saveAccessToken(_ token: String?) {
        tokenStore.save(token)
    }

    public func sendAlert(topic: String, accessToken: String?, payload: AlertPayload) async throws {
        try await ntfyClient.send(topic: topic, accessToken: accessToken, payload: payload)
    }
}

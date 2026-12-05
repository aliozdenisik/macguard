import Foundation
import SimplicityFirstCore
import Testing

@MainActor
final class FakeSystemBoundary: SystemBoundary {
    var storedTopic: String?
    var storedAccessToken: String?
    var sentAlerts: [(topic: String, accessToken: String?, payload: AlertPayload)] = []
    var sendAlertError: Error?
    var sendAlertDelay: Duration?

    func loadTopic() -> String? { storedTopic }

    func saveTopic(_ topic: String) { storedTopic = topic }

    func loadAccessToken() -> String? { storedAccessToken }

    func saveAccessToken(_ token: String?) { storedAccessToken = token }

    func sendAlert(topic: String, accessToken: String?, payload: AlertPayload) async throws {
        if let delay = sendAlertDelay {
            try await Task.sleep(for: delay)
        }
        if let error = sendAlertError {
            throw error
        }
        sentAlerts.append((topic: topic, accessToken: accessToken, payload: payload))
    }
}

@MainActor
struct GuardCoordinatorTests {
    @Test func firstLaunchStartsDisarmedAndPersistsHighEntropyTopic() {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        #expect(coordinator.state == .disarmed)
        #expect(coordinator.topic.hasPrefix("sf-"))

        let hexPart = String(coordinator.topic.dropFirst(3))
        #expect(hexPart.count >= 32)
        #expect(hexPart.allSatisfy { $0.isHexDigit })
        #expect(boundary.storedTopic == coordinator.topic)

        let secondCoordinator = GuardCoordinator(boundary: FakeSystemBoundary())
        #expect(coordinator.topic != secondCoordinator.topic)
    }

    @Test func subsequentLaunchReusesPersistedTopic() {
        let boundary = FakeSystemBoundary()
        boundary.storedTopic = "sf-0123456789abcdef0123456789abcdef"

        let coordinator = GuardCoordinator(boundary: boundary)

        #expect(coordinator.topic == "sf-0123456789abcdef0123456789abcdef")
    }

    @Test func sendTestAlertDispatchesTestPayload() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        await coordinator.sendTestAlert().value

        #expect(boundary.sentAlerts.count == 1)
        let sent = boundary.sentAlerts[0]
        #expect(sent.topic == coordinator.topic)
        #expect(sent.accessToken == nil)
        #expect(sent.payload.title.localizedCaseInsensitiveContains("test"))
        #expect(sent.payload.message.localizedCaseInsensitiveContains("test"))
    }

    @Test func accessTokenStoredAndClearedThroughBoundaryAndSentWithAlerts() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.setAccessToken("tk_secret_token_123")
        #expect(boundary.storedAccessToken == "tk_secret_token_123")
        #expect(coordinator.hasAccessToken)

        await coordinator.sendTestAlert().value
        #expect(boundary.sentAlerts.last?.accessToken == "tk_secret_token_123")

        coordinator.setAccessToken("   ")
        #expect(boundary.storedAccessToken == nil)
        #expect(!coordinator.hasAccessToken)

        await coordinator.sendTestAlert().value
        #expect(boundary.sentAlerts.last?.accessToken == nil)
    }

    @Test func genuineSecurityAlertUsesPriority5() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        await coordinator.dispatchAlert(reason: "Power adapter disconnected").value

        #expect(boundary.sentAlerts.count == 1)
        let sent = boundary.sentAlerts[0]
        #expect(sent.payload.priority == 5)
        #expect(sent.payload.message == "Power adapter disconnected")
    }

    @Test func networkFailureIsHandledAsynchronouslyWithoutBlocking() async {
        let boundary = FakeSystemBoundary()
        boundary.sendAlertError = URLError(.notConnectedToInternet)
        let coordinator = GuardCoordinator(boundary: boundary)

        let task = coordinator.sendTestAlert()
        // Coordinator remains responsive immediately while task runs asynchronously.
        #expect(coordinator.state == .disarmed)
        await task.value

        #expect(boundary.sentAlerts.isEmpty)
        #expect(coordinator.lastAlertError != nil)
        #expect(coordinator.state == .disarmed)

        boundary.sendAlertError = nil
        await coordinator.sendTestAlert().value
        #expect(coordinator.lastAlertError == nil)
        #expect(boundary.sentAlerts.count == 1)
    }
}

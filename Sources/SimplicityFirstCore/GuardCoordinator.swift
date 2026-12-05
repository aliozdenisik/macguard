import Foundation

@MainActor
public final class GuardCoordinator {
    private let boundary: any SystemBoundary

    public private(set) var state: GuardState = .disarmed
    public let topic: String
    public private(set) var lastAlertError: String?
    public var onChange: (() -> Void)?

    public init(boundary: any SystemBoundary) {
        self.boundary = boundary
        if let existing = boundary.loadTopic(), !existing.isEmpty {
            self.topic = existing
        } else {
            let generated = TopicGenerator.generate()
            boundary.saveTopic(generated)
            self.topic = generated
        }
    }

    public var hasAccessToken: Bool {
        guard let token = boundary.loadAccessToken() else { return false }
        return !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func setAccessToken(_ token: String?) {
        let trimmed = token?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty ?? true) ? nil : trimmed
        boundary.saveAccessToken(normalized)
        onChange?()
    }

    @discardableResult
    public func sendTestAlert() -> Task<Void, Never> {
        dispatch(payload: .testAlert())
    }

    @discardableResult
    public func dispatchAlert(reason: String) -> Task<Void, Never> {
        dispatch(payload: .securityAlert(reason: reason))
    }

    private func dispatch(payload: AlertPayload) -> Task<Void, Never> {
        let topic = self.topic
        let token = boundary.loadAccessToken()
        let boundary = self.boundary

        return Task { [weak self] in
            do {
                try await boundary.sendAlert(topic: topic, accessToken: token, payload: payload)
                self?.lastAlertError = nil
            } catch {
                self?.lastAlertError = error.localizedDescription
            }
            self?.onChange?()
        }
    }
}

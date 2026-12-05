import Foundation

public enum GuardState: Equatable, Sendable {
    case disarmed

    public var displayTitle: String {
        switch self {
        case .disarmed: "Disarmed"
        }
    }
}

public struct AlertPayload: Equatable, Sendable {
    public let title: String
    public let message: String
    public let priority: Int
    public let tags: [String]

    public init(title: String, message: String, priority: Int, tags: [String] = []) {
        self.title = title
        self.message = message
        self.priority = priority
        self.tags = tags
    }

    public static func securityAlert(reason: String) -> AlertPayload {
        AlertPayload(
            title: "Simplicity First Alert",
            message: reason,
            priority: 5,
            tags: ["rotating_light", "lock"]
        )
    }

    public static func testAlert() -> AlertPayload {
        AlertPayload(
            title: "Simplicity First Test Alert",
            message: "Test alert from your MacBook. Pairing is working.",
            priority: 3,
            tags: ["white_check_mark"]
        )
    }
}

/// Single testing seam beneath `GuardCoordinator`.
/// Downstream tickets extend this protocol for timers, lock/unlock, triggers, camera, and siren.
@MainActor
public protocol SystemBoundary: AnyObject {
    func loadTopic() -> String?
    func saveTopic(_ topic: String)
    func loadAccessToken() -> String?
    func saveAccessToken(_ token: String?)
    func sendAlert(topic: String, accessToken: String?, payload: AlertPayload) async throws
}

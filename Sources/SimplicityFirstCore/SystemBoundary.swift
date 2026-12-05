import Foundation

public enum GuardState: Equatable, Sendable {
    case disarmed
    case arming(remainingSeconds: Int)
    case armed
    case gracePeriod

    public var displayTitle: String {
        switch self {
        case .disarmed: "Disarmed"
        case .arming(let seconds): "Arming (\(seconds)s)"
        case .armed: "Armed"
        case .gracePeriod: "Grace Period"
        }
    }
}

public enum InstantTriggerReason: String, Equatable, Sendable {
    case powerDisconnect
    case motion
    case lidAngle

    public var alertDescription: String {
        switch self {
        case .powerDisconnect: "Power adapter disconnected"
        case .motion: "Physical movement detected"
        case .lidAngle: "Laptop lid angle changed"
        }
    }
}

public enum InputTriggerSource: String, Equatable, Sendable {
    case keyboard
    case pointer

    public var alertDescription: String {
        switch self {
        case .keyboard: "Keyboard activity detected"
        case .pointer: "Mouse or trackpad activity detected"
        }
    }
}

public enum GuardTrigger: Equatable, Sendable {
    case instant(InstantTriggerReason)
    case input(InputTriggerSource)
}

@MainActor
public protocol CancellableTimer: AnyObject {
    func cancel()
}

public struct AlertPayload: Equatable, Sendable {
    public let title: String
    public let message: String
    public let priority: Int
    public let tags: [String]
    public let attachment: Data?
    public let filename: String?

    public init(
        title: String,
        message: String,
        priority: Int,
        tags: [String] = [],
        attachment: Data? = nil,
        filename: String? = nil
    ) {
        self.title = title
        self.message = message
        self.priority = priority
        self.tags = tags
        self.attachment = attachment
        self.filename = filename
    }

    public func withAttachment(_ data: Data, filename: String = "snapshot.jpg") -> AlertPayload {
        AlertPayload(
            title: title,
            message: message,
            priority: priority,
            tags: tags,
            attachment: data,
            filename: filename
        )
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
    var now: TimeInterval { get }
    var onScreenUnlocked: (@MainActor () -> Void)? { get set }
    var onTrigger: (@MainActor (GuardTrigger) -> Void)? { get set }

    func loadTopic() -> String?
    func saveTopic(_ topic: String)
    func loadAccessToken() -> String?
    func saveAccessToken(_ token: String?)
    func sendAlert(topic: String, accessToken: String?, payload: AlertPayload) async throws
    func captureFrontCameraSnapshot(timeout: TimeInterval, allowPermissionPrompt: Bool) async -> Data?
    func scheduleTimer(after seconds: TimeInterval, action: @escaping @MainActor () -> Void) -> any CancellableTimer
    func lockScreen()
    func startMonitoring()
    func stopMonitoring()
    func startSiren()
    func stopSiren()
}

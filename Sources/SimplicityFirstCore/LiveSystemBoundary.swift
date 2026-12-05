import Foundation

@MainActor
private final class LiveTimer: CancellableTimer {
    private var timer: Timer?

    init(after seconds: TimeInterval, action: @escaping @MainActor () -> Void) {
        self.timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
            Task { @MainActor in
                action()
            }
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
    }
}

@MainActor
public final class LiveSystemBoundary: SystemBoundary {
    private static let topicKey = "simplicityFirst.ntfyTopic"

    private let defaults: UserDefaults
    private let tokenStore: KeychainTokenStore
    private let ntfyClient: NtfyClient
    private let cameraCapture: @Sendable (TimeInterval, Bool) async -> Data?
    private let powerMonitor: PowerDisconnectMonitor
    private let inputMonitor: InputActivityMonitor
    private let sirenPlayer: LocalSirenPlayer
    private let motionAndLidMonitor: MotionAndLidMonitor
    private var unlockObserver: ScreenUnlockObserver?

    public var onScreenUnlocked: (@MainActor () -> Void)?
    public var onTrigger: (@MainActor (GuardTrigger) -> Void)?

    public var now: TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    public init(
        defaults: UserDefaults = .standard,
        tokenStore: KeychainTokenStore = KeychainTokenStore(),
        ntfyClient: NtfyClient = NtfyClient(),
        unlockNotificationCenter: NotificationCenter = DistributedNotificationCenter.default(),
        cameraCapture: @escaping @Sendable (TimeInterval, Bool) async -> Data? = { timeout, allowPrompt in
            await FrontCameraCapture.capture(timeout: timeout, allowPermissionPrompt: allowPrompt)
        }
    ) {
        self.defaults = defaults
        self.tokenStore = tokenStore
        self.ntfyClient = ntfyClient
        self.cameraCapture = cameraCapture
        self.powerMonitor = PowerDisconnectMonitor()
        self.inputMonitor = InputActivityMonitor()
        self.sirenPlayer = LocalSirenPlayer()
        self.motionAndLidMonitor = MotionAndLidMonitor()
        self.unlockObserver = ScreenUnlockObserver(center: unlockNotificationCenter) { [weak self] in
            self?.onScreenUnlocked?()
        }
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

    public func captureFrontCameraSnapshot(
        timeout: TimeInterval,
        allowPermissionPrompt: Bool
    ) async -> Data? {
        await cameraCapture(timeout, allowPermissionPrompt)
    }

    public func scheduleTimer(
        after seconds: TimeInterval,
        action: @escaping @MainActor () -> Void
    ) -> any CancellableTimer {
        LiveTimer(after: seconds, action: action)
    }

    public func lockScreen() {
        ScreenLocker.lockScreen()
    }

    public func startMonitoring() {
        powerMonitor.start { [weak self] in
            self?.onTrigger?(.instant(.powerDisconnect))
        }
        motionAndLidMonitor.start(
            onMotion: { [weak self] in
                self?.onTrigger?(.instant(.motion))
            },
            onLidAngleChange: { [weak self] in
                self?.onTrigger?(.instant(.lidAngle))
            }
        )
        inputMonitor.start { [weak self] source in
            self?.onTrigger?(.input(source))
        }
    }

    public func stopMonitoring() {
        powerMonitor.stop()
        motionAndLidMonitor.stop()
        inputMonitor.stop()
    }

    public func startSiren() {
        sirenPlayer.start()
    }

    public func stopSiren() {
        sirenPlayer.stop()
    }
}

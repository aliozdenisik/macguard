import Foundation

@MainActor
public final class GuardCoordinator {
    private static let armingDelaySeconds = 5
    private static let gracePeriodSeconds: TimeInterval = 5
    private static let alertCooldownSeconds: TimeInterval = 10
    private static let cameraCaptureTimeoutSeconds: TimeInterval = 2

    private let boundary: any SystemBoundary
    private var armingTimer: (any CancellableTimer)?
    private var gracePeriodTimer: (any CancellableTimer)?
    private var gracePeriodSource: InputTriggerSource?
    private var lastAlertTime: TimeInterval?
    private var lastAlertTask: Task<Void, Never>?

    public private(set) var state: GuardState = .disarmed
    public private(set) var isSirenEnabled = false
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

        boundary.onScreenUnlocked = { [weak self] in
            self?.handleScreenUnlocked()
        }
        boundary.onTrigger = { [weak self] trigger in
            self?.handleTrigger(trigger)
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

    public func setSirenEnabled(_ enabled: Bool) {
        isSirenEnabled = enabled
        onChange?()
    }

    public func toggleSiren() {
        setSirenEnabled(!isSirenEnabled)
    }

    public func arm() {
        guard state == .disarmed else { return }
        state = .arming(remainingSeconds: Self.armingDelaySeconds)
        scheduleArmingTick()
        onChange?()
    }

    public func cancelArming() {
        guard case .arming = state else { return }
        armingTimer?.cancel()
        armingTimer = nil
        state = .disarmed
        onChange?()
    }

    private func handleScreenUnlocked() {
        guard state != .disarmed else { return }
        armingTimer?.cancel()
        armingTimer = nil
        gracePeriodTimer?.cancel()
        gracePeriodTimer = nil
        gracePeriodSource = nil
        lastAlertTime = nil
        boundary.stopMonitoring()
        boundary.stopSiren()
        state = .disarmed
        onChange?()
    }

    private func handleTrigger(_ trigger: GuardTrigger) {
        switch (state, trigger) {
        case (.armed, .instant(let reason)):
            fireAlertIfOutsideCooldown(reason: reason.alertDescription)
        case (.armed, .input(let source)):
            startGracePeriod(source: source)
        case (.gracePeriod, .instant(let reason)):
            gracePeriodTimer?.cancel()
            gracePeriodTimer = nil
            gracePeriodSource = nil
            state = .armed
            fireAlertIfOutsideCooldown(reason: reason.alertDescription)
            onChange?()
        case (.gracePeriod, .input), (.disarmed, _), (.arming, _):
            break
        }
    }

    private func startGracePeriod(source: InputTriggerSource) {
        gracePeriodSource = source
        state = .gracePeriod
        gracePeriodTimer?.cancel()
        gracePeriodTimer = boundary.scheduleTimer(after: Self.gracePeriodSeconds) { [weak self] in
            self?.handleGracePeriodExpired()
        }
        onChange?()
    }

    private func handleGracePeriodExpired() {
        guard state == .gracePeriod else { return }
        let source = gracePeriodSource
        gracePeriodTimer = nil
        gracePeriodSource = nil
        state = .armed
        if let source {
            fireAlertIfOutsideCooldown(reason: source.alertDescription)
        }
        onChange?()
    }

    private func fireAlertIfOutsideCooldown(reason: String) {
        let now = boundary.now
        if let lastAlertTime, now - lastAlertTime < Self.alertCooldownSeconds {
            return
        }
        lastAlertTime = now
        dispatchAlert(reason: reason)
    }

    private func scheduleArmingTick() {
        armingTimer?.cancel()
        armingTimer = boundary.scheduleTimer(after: 1) { [weak self] in
            self?.handleArmingTick()
        }
    }

    private func handleArmingTick() {
        guard case .arming(let remaining) = state else { return }
        if remaining > 1 {
            state = .arming(remainingSeconds: remaining - 1)
            scheduleArmingTick()
        } else {
            armingTimer = nil
            state = .armed
            boundary.lockScreen()
            boundary.startMonitoring()
        }
        onChange?()
    }

    public func waitForPendingAlerts() async {
        await lastAlertTask?.value
    }

    @discardableResult
    public func sendTestAlert() -> Task<Void, Never> {
        dispatch(payload: .testAlert(), allowPermissionPrompt: true)
    }

    @discardableResult
    public func dispatchAlert(reason: String) -> Task<Void, Never> {
        if isSirenEnabled {
            boundary.startSiren()
        }
        return dispatch(payload: .securityAlert(reason: reason), allowPermissionPrompt: false)
    }

    private func dispatch(payload: AlertPayload, allowPermissionPrompt: Bool) -> Task<Void, Never> {
        let topic = self.topic
        let token = boundary.loadAccessToken()
        let boundary = self.boundary

        let task = Task { [weak self] in
            let snapshot = await boundary.captureFrontCameraSnapshot(
                timeout: Self.cameraCaptureTimeoutSeconds,
                allowPermissionPrompt: allowPermissionPrompt
            )
            do {
                if let snapshot, !snapshot.isEmpty {
                    do {
                        try await boundary.sendAlert(
                            topic: topic,
                            accessToken: token,
                            payload: payload.withAttachment(snapshot)
                        )
                    } catch {
                        try await boundary.sendAlert(topic: topic, accessToken: token, payload: payload)
                    }
                } else {
                    try await boundary.sendAlert(topic: topic, accessToken: token, payload: payload)
                }
                self?.lastAlertError = nil
            } catch {
                self?.lastAlertError = error.localizedDescription
            }
            self?.onChange?()
        }
        lastAlertTask = task
        return task
    }
}

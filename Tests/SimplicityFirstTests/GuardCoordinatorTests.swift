import Foundation
import SimplicityFirstCore
import Testing

@MainActor
final class FakeTimer: CancellableTimer {
    let fireTime: TimeInterval
    let action: @MainActor () -> Void
    var isCancelled = false

    init(fireTime: TimeInterval, action: @escaping @MainActor () -> Void) {
        self.fireTime = fireTime
        self.action = action
    }

    func cancel() {
        isCancelled = true
    }
}

@MainActor
final class FakeSystemBoundary: SystemBoundary {
    var storedTopic: String?
    var storedAccessToken: String?
    var sentAlerts: [(topic: String, accessToken: String?, payload: AlertPayload)] = []
    var sendAlertError: Error?
    var attachmentUploadError: Error?
    var sendAlertDelay: Duration?
    var snapshotProvider: (@MainActor (TimeInterval) async -> Data?)?
    var captureTimeouts: [TimeInterval] = []

    var currentTime: TimeInterval = 0
    var onScreenUnlocked: (@MainActor () -> Void)?
    var onTrigger: (@MainActor (GuardTrigger) -> Void)?
    var lockScreenCount = 0
    var isMonitoring = false
    var isSirenActive = false
    var startSirenCount = 0
    var stopSirenCount = 0
    var scheduledTimers: [FakeTimer] = []

    var now: TimeInterval { currentTime }

    func loadTopic() -> String? { storedTopic }

    func saveTopic(_ topic: String) { storedTopic = topic }

    func loadAccessToken() -> String? { storedAccessToken }

    func saveAccessToken(_ token: String?) { storedAccessToken = token }

    func sendAlert(topic: String, accessToken: String?, payload: AlertPayload) async throws {
        if let delay = sendAlertDelay {
            try await Task.sleep(for: delay)
        }
        if payload.attachment != nil, let error = attachmentUploadError {
            throw error
        }
        if let error = sendAlertError {
            throw error
        }
        sentAlerts.append((topic: topic, accessToken: accessToken, payload: payload))
    }

    func captureFrontCameraSnapshot(timeout: TimeInterval) async -> Data? {
        captureTimeouts.append(timeout)
        return await snapshotProvider?(timeout)
    }

    func scheduleTimer(
        after seconds: TimeInterval,
        action: @escaping @MainActor () -> Void
    ) -> any CancellableTimer {
        let timer = FakeTimer(fireTime: currentTime + seconds, action: action)
        scheduledTimers.append(timer)
        return timer
    }

    func lockScreen() {
        lockScreenCount += 1
    }

    func startMonitoring() {
        isMonitoring = true
    }

    func stopMonitoring() {
        isMonitoring = false
    }

    func startSiren() {
        isSirenActive = true
        startSirenCount += 1
    }

    func stopSiren() {
        isSirenActive = false
        stopSirenCount += 1
    }

    func advance(by seconds: TimeInterval) {
        let targetTime = currentTime + seconds
        while let nextIndex = scheduledTimers.enumerated()
            .filter({ !$0.element.isCancelled && $0.element.fireTime <= targetTime })
            .min(by: { $0.element.fireTime < $1.element.fireTime })?.offset
        {
            let timer = scheduledTimers.remove(at: nextIndex)
            currentTime = timer.fireTime
            timer.action()
        }
        currentTime = targetTime
    }

    func simulateScreenUnlock() {
        onScreenUnlocked?()
    }

    func simulateTrigger(_ trigger: GuardTrigger) {
        onTrigger?(trigger)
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

    @Test func armingStarts5SecondCountdownLocksScreenAndEntersArmed() {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        #expect(coordinator.state == .arming(remainingSeconds: 5))
        #expect(boundary.lockScreenCount == 0)
        #expect(!boundary.isMonitoring)

        boundary.advance(by: 2)
        #expect(coordinator.state == .arming(remainingSeconds: 3))
        #expect(boundary.lockScreenCount == 0)

        boundary.advance(by: 2.9)
        #expect(coordinator.state == .arming(remainingSeconds: 1))
        #expect(boundary.lockScreenCount == 0)

        boundary.advance(by: 0.1)
        #expect(coordinator.state == .armed)
        #expect(boundary.lockScreenCount == 1)
        #expect(boundary.isMonitoring)
    }

    @Test func cancelingArmingReturnsToDisarmedWithoutLockingOrMonitoring() {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 2)
        #expect(coordinator.state == .arming(remainingSeconds: 3))

        coordinator.cancelArming()
        #expect(coordinator.state == .disarmed)

        boundary.advance(by: 10)
        #expect(coordinator.state == .disarmed)
        #expect(boundary.lockScreenCount == 0)
        #expect(!boundary.isMonitoring)
    }

    @Test func unlockingWhileArmedTransitionsToDisarmedAndStopsMonitoring() {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        #expect(coordinator.state == .armed)
        #expect(boundary.isMonitoring)

        boundary.simulateScreenUnlock()
        #expect(coordinator.state == .disarmed)
        #expect(!boundary.isMonitoring)
    }

    @Test func unlockingDuringArmingCancelsCountdownWithoutLocking() {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 2)
        #expect(coordinator.state == .arming(remainingSeconds: 3))

        boundary.simulateScreenUnlock()
        #expect(coordinator.state == .disarmed)

        boundary.advance(by: 10)
        #expect(coordinator.state == .disarmed)
        #expect(boundary.lockScreenCount == 0)
        #expect(!boundary.isMonitoring)
    }

    @Test func powerDisconnectWhileArmedImmediatelyDispatchesPriority5Alert() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        #expect(coordinator.state == .armed)

        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()

        #expect(boundary.sentAlerts.count == 1)
        let sent = boundary.sentAlerts[0]
        #expect(sent.topic == coordinator.topic)
        #expect(sent.payload.priority == 5)
        #expect(sent.payload.message == InstantTriggerReason.powerDisconnect.alertDescription)
    }

    @Test func triggersWhileDisarmedOrArmingAreIgnored() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        boundary.simulateTrigger(.instant(.powerDisconnect))
        coordinator.arm()
        boundary.advance(by: 2)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()

        #expect(boundary.sentAlerts.isEmpty)
    }

    @Test func alertFailureOnPowerDisconnectDoesNotBlockGuardLifecycle() async {
        let boundary = FakeSystemBoundary()
        boundary.sendAlertError = URLError(.timedOut)
        boundary.sendAlertDelay = .milliseconds(20)
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))

        // Unlocking immediately disarms while the failing alert request is still in flight.
        boundary.simulateScreenUnlock()
        #expect(coordinator.state == .disarmed)
        #expect(!boundary.isMonitoring)

        await coordinator.waitForPendingAlerts()
        #expect(coordinator.lastAlertError != nil)
        #expect(coordinator.state == .disarmed)
    }

    @Test func alertCooldownSuppressesDuplicatesWithin10SecondsAndFiresFreshAlertAfter10Seconds() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)

        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)

        boundary.advance(by: 9.9)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)

        boundary.advance(by: 0.1)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 2)
    }

    @Test func disarmingResetsAlertCooldownForNextArmedSession() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)

        boundary.simulateScreenUnlock()
        coordinator.arm()
        boundary.advance(by: 5)
        // Only 5s have elapsed since the previous alert, but disarming cleared cooldown.
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 2)
    }

    @Test func securityAlertAndTestAlertAttachCapturedJpegSnapshot() async {
        let boundary = FakeSystemBoundary()
        let jpegBytes = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x11, 0x22])
        boundary.snapshotProvider = { _ in jpegBytes }
        let coordinator = GuardCoordinator(boundary: boundary)

        await coordinator.sendTestAlert().value
        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.sentAlerts[0].payload.attachment == jpegBytes)
        #expect(boundary.sentAlerts[0].payload.filename == "snapshot.jpg")
        #expect(boundary.captureTimeouts == [2])

        coordinator.arm()
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()

        #expect(boundary.sentAlerts.count == 2)
        #expect(boundary.sentAlerts[1].payload.priority == 5)
        #expect(boundary.sentAlerts[1].payload.attachment == jpegBytes)
        #expect(boundary.sentAlerts[1].payload.filename == "snapshot.jpg")
        #expect(boundary.captureTimeouts == [2, 2])
    }

    @Test func attachmentUploadFailureImmediatelyFallsBackToTextOnlyAlert() async {
        let boundary = FakeSystemBoundary()
        boundary.snapshotProvider = { _ in Data([0xFF, 0xD8, 0xFF, 0xE0]) }
        boundary.attachmentUploadError = NtfyClientError.httpStatus(413)
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()

        #expect(boundary.sentAlerts.count == 1)
        let sent = boundary.sentAlerts[0]
        #expect(sent.payload.priority == 5)
        #expect(sent.payload.message == InstantTriggerReason.powerDisconnect.alertDescription)
        #expect(sent.payload.attachment == nil)
        #expect(sent.payload.filename == nil)
        #expect(coordinator.lastAlertError == nil)
    }

    @Test func cameraCaptureFailureOrTimeoutImmediatelyFallsBackToTextOnlyWithoutBlockingLifecycle() async {
        let boundary = FakeSystemBoundary()
        boundary.snapshotProvider = { _ in
            try? await Task.sleep(for: .milliseconds(20))
            return nil
        }
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))

        // Unlocking disarms immediately even while camera capture is still in flight.
        boundary.simulateScreenUnlock()
        #expect(coordinator.state == .disarmed)
        #expect(!boundary.isMonitoring)

        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.sentAlerts[0].payload.priority == 5)
        #expect(boundary.sentAlerts[0].payload.attachment == nil)
        #expect(coordinator.lastAlertError == nil)
    }

    @Test func postCooldownReAlertCapturesFreshSnapshot() async {
        let boundary = FakeSystemBoundary()
        let firstSnapshot = Data([0xFF, 0xD8, 0x01])
        let secondSnapshot = Data([0xFF, 0xD8, 0x02])
        var captureIndex = 0
        boundary.snapshotProvider = { _ in
            defer { captureIndex += 1 }
            return captureIndex == 0 ? firstSnapshot : secondSnapshot
        }
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)

        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.sentAlerts[0].payload.attachment == firstSnapshot)

        // Suppressed during 10s cooldown: no extra capture or alert.
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.captureTimeouts.count == 1)

        // After 10s cooldown: fresh snapshot captured and attached.
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 2)
        #expect(boundary.sentAlerts[1].payload.attachment == secondSnapshot)
        #expect(boundary.captureTimeouts.count == 2)
    }

    @Test func sirenDefaultsToOffAndStaysSilentOnAlertWhenDisabled() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        #expect(!coordinator.isSirenEnabled)

        var changeCount = 0
        coordinator.onChange = { changeCount += 1 }
        coordinator.toggleSiren()
        #expect(coordinator.isSirenEnabled)
        #expect(changeCount == 1)

        coordinator.setSirenEnabled(false)
        #expect(!coordinator.isSirenEnabled)
        #expect(changeCount == 2)

        coordinator.arm()
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()

        #expect(boundary.sentAlerts.count == 1)
        #expect(!boundary.isSirenActive)
        #expect(boundary.startSirenCount == 0)
    }

    @Test func sirenStartsOnAlertWhenEnabledAndStopsImmediatelyOnDisarm() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.setSirenEnabled(true)
        coordinator.arm()
        boundary.advance(by: 5)
        #expect(!boundary.isSirenActive)

        boundary.simulateTrigger(.instant(.powerDisconnect))
        await coordinator.waitForPendingAlerts()

        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.isSirenActive)
        #expect(boundary.startSirenCount == 1)

        boundary.simulateScreenUnlock()
        #expect(coordinator.state == .disarmed)
        #expect(!boundary.isSirenActive)
        #expect(boundary.stopSirenCount == 1)
    }

    @Test func sendTestAlertDoesNotStartSirenEvenWhenEnabled() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.setSirenEnabled(true)
        await coordinator.sendTestAlert().value

        #expect(boundary.sentAlerts.count == 1)
        #expect(!boundary.isSirenActive)
        #expect(boundary.startSirenCount == 0)
    }

    @Test func inputTriggerDoesNotStartSirenDuringUnexpiredGracePeriod() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.setSirenEnabled(true)
        coordinator.arm()
        boundary.advance(by: 5)

        boundary.simulateTrigger(.input(.keyboard))
        boundary.advance(by: 4)
        #expect(!boundary.isSirenActive)
        #expect(boundary.startSirenCount == 0)

        boundary.simulateScreenUnlock()
        await coordinator.waitForPendingAlerts()
        #expect(coordinator.state == .disarmed)
        #expect(!boundary.isSirenActive)
        #expect(boundary.startSirenCount == 0)
    }

    @Test func motionAndLidAngleTriggersImmediatelyDispatchPriority5AlertsAndRespectCooldown() async {
        let boundary = FakeSystemBoundary()
        let coordinator = GuardCoordinator(boundary: boundary)

        coordinator.arm()
        boundary.advance(by: 5)
        #expect(coordinator.state == .armed)

        boundary.simulateTrigger(.instant(.motion))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.sentAlerts[0].payload.priority == 5)
        #expect(boundary.sentAlerts[0].payload.message == InstantTriggerReason.motion.alertDescription)

        // Continuing lid angle change within 10s Alert Cooldown is suppressed.
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.lidAngle))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 1)

        // After 10s cooldown elapses, lid angle trigger fires immediately with priority 5.
        boundary.advance(by: 5)
        boundary.simulateTrigger(.instant(.lidAngle))
        await coordinator.waitForPendingAlerts()
        #expect(boundary.sentAlerts.count == 2)
        #expect(boundary.sentAlerts[1].payload.priority == 5)
        #expect(boundary.sentAlerts[1].payload.message == InstantTriggerReason.lidAngle.alertDescription)
    }
}

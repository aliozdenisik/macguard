import AVFoundation
import CoreImage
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

    @Test func sacLockScreenImmediateSymbolIsAvailable() {
        // Verifies SACLockScreenImmediate resolves on this Mac without actually locking the screen.
        #expect(ScreenLocker.isAvailable())
    }

    @Test func screenUnlockObserverForwardsUnlockNotificationToBoundary() async {
        let localCenter = NotificationCenter()
        let boundary = LiveSystemBoundary(
            defaults: UserDefaults(suiteName: "com.simplicityfirst.tests.\(UUID().uuidString)")!,
            tokenStore: KeychainTokenStore(service: "com.simplicityfirst.tests.\(UUID().uuidString)", account: "test"),
            ntfyClient: NtfyClient(),
            unlockNotificationCenter: localCenter
        )

        var unlockedCount = 0
        boundary.onScreenUnlocked = {
            unlockedCount += 1
        }

        localCenter.post(name: ScreenUnlockObserver.screenIsUnlockedNotification, object: nil)
        await Task.yield()

        #expect(unlockedCount == 1)
    }

    @Test func powerSourceTrackerOnlyFiresOnACToBatteryTransition() {
        var pluggedIn = PowerSourceTracker(initiallyOnACPower: true)
        let stayOnAC = pluggedIn.update(isOnACPower: true)
        let unplugged = pluggedIn.update(isOnACPower: false)
        let stayOnBattery = pluggedIn.update(isOnACPower: false)
        let reconnected = pluggedIn.update(isOnACPower: true)
        let unpluggedAgain = pluggedIn.update(isOnACPower: false)
        #expect(!stayOnAC)
        #expect(unplugged)
        #expect(!stayOnBattery)
        #expect(!reconnected)
        #expect(unpluggedAgain)

        var onBattery = PowerSourceTracker(initiallyOnACPower: false)
        let batteryTick = onBattery.update(isOnACPower: false)
        let pluggedInLater = onBattery.update(isOnACPower: true)
        let unpluggedLater = onBattery.update(isOnACPower: false)
        #expect(!batteryTick)
        #expect(!pluggedInLater)
        #expect(unpluggedLater)
    }

    @Test func frontCameraCaptureEncodesValidJpegBelowTargetSize() throws {
        let image = CIImage(color: .init(red: 0.2, green: 0.5, blue: 0.8))
            .cropped(to: CGRect(x: 0, y: 0, width: 1280, height: 720))

        let jpeg = try #require(FrontCameraCapture.encodeJPEG(from: image))
        #expect(jpeg.count > 2)
        #expect(jpeg.count <= FrontCameraCapture.maxAttachmentBytes)
        // JPEG Start-Of-Image magic bytes: FF D8
        #expect(jpeg[0] == 0xFF)
        #expect(jpeg[1] == 0xD8)
    }

    @Test func liveSystemBoundaryForwardsCameraCaptureWithTimeout() async {
        let expectedBytes = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let boundary = LiveSystemBoundary(
            defaults: UserDefaults(suiteName: "com.simplicityfirst.tests.\(UUID().uuidString)")!,
            tokenStore: KeychainTokenStore(service: "com.simplicityfirst.tests.\(UUID().uuidString)", account: "test"),
            ntfyClient: NtfyClient(),
            cameraCapture: { timeout, allowPrompt in
                (timeout == 2 && allowPrompt) ? expectedBytes : nil
            }
        )

        let captured = await boundary.captureFrontCameraSnapshot(timeout: 2, allowPermissionPrompt: true)
        #expect(captured == expectedBytes)
        let deniedPrompt = await boundary.captureFrontCameraSnapshot(timeout: 2, allowPermissionPrompt: false)
        #expect(deniedPrompt == nil)
    }

    @Test func unpromptedOrUnauthorizedCameraFallsBackImmediatelyToTextOnlyAlert() async {
        for status: AVAuthorizationStatus in [.notDetermined, .denied, .restricted] {
            let result = await FrontCameraCapture.capture(timeout: 2, authorizationStatus: status)
            #expect(result == nil)
        }

        let boundary = FakeSystemBoundary()
        boundary.snapshotProvider = { timeout in
            await FrontCameraCapture.capture(timeout: timeout, authorizationStatus: .notDetermined)
        }
        let coordinator = GuardCoordinator(boundary: boundary)
        await coordinator.dispatchAlert(reason: "Physical movement detected").value

        #expect(boundary.sentAlerts.count == 1)
        #expect(boundary.sentAlerts[0].payload.priority == 5)
        #expect(boundary.captureAllowPrompts == [false])

        await coordinator.sendTestAlert().value
        #expect(boundary.captureAllowPrompts == [false, true])
        #expect(boundary.sentAlerts[0].payload.attachment == nil)
        #expect(boundary.sentAlerts[0].payload.message == "Physical movement detected")
    }

    @Test func inputActivityTrackerDetectsKeyboardAndPointerActivityWithoutFalsePositives() {
        var tracker = InputActivityTracker(initialKeyboardIdle: 5.0, initialPointerIdle: 5.0)

        // Idle times grow naturally -> no activity.
        #expect(tracker.update(keyboardIdle: 5.25, pointerIdle: 5.25, elapsed: 0.25) == nil)

        // Keyboard idle resets -> detects keyboard activity.
        #expect(tracker.update(keyboardIdle: 0.04, pointerIdle: 5.50, elapsed: 0.25) == .keyboard)

        // Rapid repeated keystroke keeps idle below elapsed even if slightly larger than previous idle.
        #expect(tracker.update(keyboardIdle: 0.08, pointerIdle: 5.75, elapsed: 0.25) == .keyboard)

        // Keyboard goes quiet again -> idle grows by elapsed -> no activity.
        #expect(tracker.update(keyboardIdle: 0.33, pointerIdle: 6.00, elapsed: 0.25) == nil)

        // Pointer idle resets -> detects pointer activity.
        #expect(tracker.update(keyboardIdle: 0.58, pointerIdle: 0.02, elapsed: 0.25) == .pointer)

        // Quiet again -> no activity.
        #expect(tracker.update(keyboardIdle: 0.83, pointerIdle: 0.27, elapsed: 0.25) == nil)
    }

    @Test func localSirenSynthesizesValidDualToneSirenBufferSilently() throws {
        let buffer = try #require(LocalSirenPlayer.makeSirenBuffer(sampleRate: 44_100))
        let frameCount = Int(buffer.frameLength)
        #expect(frameCount == 22_050)

        let samples = try #require(buffer.floatChannelData?[0])
        var maxAbs: Float = 0
        for i in 0..<frameCount {
            let value = samples[i]
            #expect(value.isFinite)
            #expect(value >= -1.0 && value <= 1.0)
            maxAbs = max(maxAbs, abs(value))
        }
        #expect(maxAbs >= 0.9)

        // Verify the two halves oscillate at distinct frequencies (dual-tone siren).
        func zeroCrossings(in range: Range<Int>) -> Int {
            var crossings = 0
            for i in (range.lowerBound + 1)..<range.upperBound {
                if (samples[i - 1] < 0 && samples[i] >= 0) || (samples[i - 1] >= 0 && samples[i] < 0) {
                    crossings += 1
                }
            }
            return crossings
        }

        let half = frameCount / 2
        let firstHalfCrossings = zeroCrossings(in: 0..<half)
        let secondHalfCrossings = zeroCrossings(in: half..<frameCount)
        #expect(firstHalfCrossings > 100)
        #expect(secondHalfCrossings > firstHalfCrossings)
    }

    @Test func motionAndLidMonitorStartsAndStopsCleanly() {
        let monitor = MotionAndLidMonitor()
        #expect(!monitor.isRunning)

        monitor.start(onMotion: {}, onLidAngleChange: {})
        #expect(monitor.isRunning)

        monitor.stop()
        #expect(!monitor.isRunning)
    }
}

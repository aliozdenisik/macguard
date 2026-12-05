import CoreGraphics
import Foundation

public struct InputActivityTracker: Sendable {
    private static let jitterTolerance: TimeInterval = 0.05

    private var previousKeyboardIdle: TimeInterval
    private var previousPointerIdle: TimeInterval

    public init(initialKeyboardIdle: TimeInterval, initialPointerIdle: TimeInterval) {
        self.previousKeyboardIdle = initialKeyboardIdle
        self.previousPointerIdle = initialPointerIdle
    }

    /// Returns `.keyboard` or `.pointer` when HID idle time resets within `elapsed`.
    /// Uses only kernel HID idle durations and never inspects keycodes or characters.
    public mutating func update(
        keyboardIdle: TimeInterval,
        pointerIdle: TimeInterval,
        elapsed: TimeInterval
    ) -> InputTriggerSource? {
        let keyboardActive = Self.didReset(previous: previousKeyboardIdle, current: keyboardIdle, elapsed: elapsed)
        let pointerActive = Self.didReset(previous: previousPointerIdle, current: pointerIdle, elapsed: elapsed)
        previousKeyboardIdle = keyboardIdle
        previousPointerIdle = pointerIdle

        if keyboardActive { return .keyboard }
        if pointerActive { return .pointer }
        return nil
    }

    private static func didReset(previous: TimeInterval, current: TimeInterval, elapsed: TimeInterval) -> Bool {
        guard current.isFinite, current >= 0 else { return false }
        if current < previous { return true }
        return elapsed > jitterTolerance && current < elapsed - jitterTolerance
    }
}

@MainActor
public final class InputActivityMonitor {
    private static let pollInterval: TimeInterval = 0.25

    private var tracker: InputActivityTracker?
    private var lastPollUptime: TimeInterval = 0
    private var onActivity: (@MainActor (InputTriggerSource) -> Void)?
    private nonisolated(unsafe) var timer: Timer?

    public init() {}

    // shortcut: polls CGEventSource idle times to avoid Accessibility/Input Monitoring TCC prompts and never inspect keycodes; upgrade to IOHIDManager keyboard/pointer callbacks if locked-screen smoke test shows idle times freeze while locked.
    public static func currentIdleTimes() -> (keyboard: TimeInterval, pointer: TimeInterval) {
        let keyboardIdle = min(
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .flagsChanged)
        )
        let pointerIdle = min(
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .mouseMoved),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .leftMouseDown),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .rightMouseDown),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .otherMouseDown),
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .scrollWheel)
        )
        return (keyboard: keyboardIdle, pointer: pointerIdle)
    }

    public func start(onActivity: @escaping @MainActor (InputTriggerSource) -> Void) {
        stop()
        let initial = Self.currentIdleTimes()
        self.tracker = InputActivityTracker(
            initialKeyboardIdle: initial.keyboard,
            initialPointerIdle: initial.pointer
        )
        self.lastPollUptime = ProcessInfo.processInfo.systemUptime
        self.onActivity = onActivity

        self.timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.poll()
            }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        tracker = nil
        onActivity = nil
    }

    private func poll() {
        guard var tracker else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(0, now - lastPollUptime)
        lastPollUptime = now

        let current = Self.currentIdleTimes()
        let detected = tracker.update(
            keyboardIdle: current.keyboard,
            pointerIdle: current.pointer,
            elapsed: elapsed
        )
        self.tracker = tracker

        if let source = detected {
            onActivity?(source)
        }
    }

    deinit {
        timer?.invalidate()
    }
}

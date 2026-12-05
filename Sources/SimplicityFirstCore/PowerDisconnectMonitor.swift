import Foundation
import IOKit.ps

public struct PowerSourceTracker: Sendable {
    private var wasOnACPower: Bool

    public init(initiallyOnACPower: Bool) {
        self.wasOnACPower = initiallyOnACPower
    }

    /// Returns `true` only on an AC-to-battery disconnect transition.
    public mutating func update(isOnACPower: Bool) -> Bool {
        let disconnected = wasOnACPower && !isOnACPower
        wasOnACPower = isOnACPower
        return disconnected
    }
}

@MainActor
public final class PowerDisconnectMonitor {
    private var tracker = PowerSourceTracker(initiallyOnACPower: false)
    private var onDisconnect: (@MainActor () -> Void)?
    private nonisolated(unsafe) var runLoopSource: CFRunLoopSource?

    public init() {}

    public static func currentIsOnACPower() -> Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sourceType = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() as String?
        else {
            return false
        }
        return sourceType == (kIOPSACPowerValue as String)
    }

    public func start(onDisconnect: @escaping @MainActor () -> Void) {
        stop()
        self.onDisconnect = onDisconnect
        self.tracker = PowerSourceTracker(initiallyOnACPower: Self.currentIsOnACPower())

        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<PowerDisconnectMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                monitor.handlePowerSourceChange()
            }
        }, context)?.takeRetainedValue() else {
            return
        }

        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    public func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
            runLoopSource = nil
        }
        onDisconnect = nil
    }

    private func handlePowerSourceChange() {
        if tracker.update(isOnACPower: Self.currentIsOnACPower()) {
            onDisconnect?()
        }
    }

    deinit {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
    }
}

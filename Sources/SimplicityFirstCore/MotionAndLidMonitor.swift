import Foundation
import IOKit
import IOKit.hid

@MainActor
public final class MotionAndLidMonitor {
    private enum SensorKind {
        case accel
        case gyro
        case lidAngle
    }

    private final class SensorRegistration: @unchecked Sendable {
        weak var monitor: MotionAndLidMonitor?
        let kind: SensorKind
        let device: IOHIDDevice
        let buffer: UnsafeMutablePointer<UInt8>
        let bufferSize: Int

        init(monitor: MotionAndLidMonitor, kind: SensorKind, device: IOHIDDevice, bufferSize: Int = 64) {
            self.monitor = monitor
            self.kind = kind
            self.device = device
            self.bufferSize = bufferSize
            self.buffer = .allocate(capacity: bufferSize)
            self.buffer.initialize(repeating: 0, count: bufferSize)
        }

        deinit {
            buffer.deallocate()
        }
    }

    private var motionDetector = MotionDetector()
    private var lidAngleDetector = LidAngleDetector()
    private var onMotion: (@MainActor () -> Void)?
    private var onLidAngleChange: (@MainActor () -> Void)?

    private nonisolated(unsafe) var manager: IOHIDManager?
    private nonisolated(unsafe) var registrations: [SensorRegistration] = []
    private nonisolated(unsafe) var wokeSPU = false

    public private(set) var isRunning = false

    public init() {}

    public func start(
        onMotion: @escaping @MainActor () -> Void,
        onLidAngleChange: @escaping @MainActor () -> Void
    ) {
        stop()
        self.onMotion = onMotion
        self.onLidAngleChange = onLidAngleChange
        self.motionDetector = MotionDetector()
        self.lidAngleDetector = LidAngleDetector()

        Self.setSPUMotionStreaming(enabled: true)
        wokeSPU = true

        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [[String: Any]] = [
            [kIOHIDTransportKey: "SPU", kIOHIDPrimaryUsagePageKey: 0xFF00, kIOHIDPrimaryUsageKey: 0x03],
            [kIOHIDTransportKey: "SPU", kIOHIDPrimaryUsagePageKey: 0xFF00, kIOHIDPrimaryUsageKey: 0x09],
            [kIOHIDTransportKey: "SPU", kIOHIDPrimaryUsagePageKey: 0x0020, kIOHIDPrimaryUsageKey: 0x008A],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(hidManager, matching as CFArray)

        guard IOHIDManagerOpen(hidManager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            Self.setSPUMotionStreaming(enabled: false)
            wokeSPU = false
            return
        }

        IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        self.manager = hidManager

        if let devices = IOHIDManagerCopyDevices(hidManager) as? Set<IOHIDDevice> {
            for device in devices {
                guard let kind = Self.sensorKind(for: device) else { continue }
                guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
                    continue
                }
                if kind == .lidAngle, let baseline = Self.readLidAngleFeatureReport(device) {
                    lidAngleDetector = LidAngleDetector(baselineAngle: baseline)
                }

                let registration = SensorRegistration(monitor: self, kind: kind, device: device)
                registrations.append(registration)

                let context = Unmanaged.passUnretained(registration).toOpaque()
                IOHIDDeviceRegisterInputReportCallback(
                    device,
                    registration.buffer,
                    registration.bufferSize,
                    { context, _, _, _, _, report, reportLength in
                        guard let context, reportLength > 0 else { return }
                        let reg = Unmanaged<SensorRegistration>.fromOpaque(context).takeUnretainedValue()
                        let buffer = UnsafeBufferPointer(start: report, count: reportLength)
                        MainActor.assumeIsolated {
                            reg.monitor?.handleReport(kind: reg.kind, bytes: buffer)
                        }
                    },
                    context
                )
            }
        }

        isRunning = true
    }

    public func stop() {
        Self.teardown(manager: manager, registrations: registrations, wokeSPU: wokeSPU)
        manager = nil
        registrations = []
        wokeSPU = false
        isRunning = false
        onMotion = nil
        onLidAngleChange = nil
    }

    deinit {
        Self.teardown(manager: manager, registrations: registrations, wokeSPU: wokeSPU)
    }

    private func handleReport(kind: SensorKind, bytes: UnsafeBufferPointer<UInt8>) {
        switch kind {
        case .accel:
            if let vector = HIDReportDecoder.decodeSPUVector3(bytes), motionDetector.processAccel(vector) {
                onMotion?()
            }
        case .gyro:
            if let vector = HIDReportDecoder.decodeSPUVector3(bytes), motionDetector.processGyro(vector) {
                onMotion?()
            }
        case .lidAngle:
            if let angle = HIDReportDecoder.decodeLidAngle(bytes), lidAngleDetector.processAngle(angle) {
                onLidAngleChange?()
            }
        }
    }

    private nonisolated static func teardown(
        manager: IOHIDManager?,
        registrations: [SensorRegistration],
        wokeSPU: Bool
    ) {
        for reg in registrations {
            IOHIDDeviceRegisterInputReportCallback(reg.device, reg.buffer, reg.bufferSize, nil, nil)
            IOHIDDeviceClose(reg.device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let manager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if wokeSPU {
            setSPUMotionStreaming(enabled: false)
        }
    }

    private static func sensorKind(for device: IOHIDDevice) -> SensorKind? {
        let usagePage = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? NSNumber)?.intValue
        let usage = (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) as? NSNumber)?.intValue
        switch (usagePage, usage) {
        case (0xFF00, 0x03): return .accel
        case (0xFF00, 0x09): return .gyro
        case (0x0020, 0x008A): return .lidAngle
        default: return nil
        }
    }

    private static func readLidAngleFeatureReport(_ device: IOHIDDevice) -> Int? {
        var bytes = [UInt8](repeating: 0, count: 8)
        var length: CFIndex = bytes.count
        let status = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &bytes, &length)
        guard status == kIOReturnSuccess, length >= 3 else { return nil }
        return HIDReportDecoder.decodeLidAngle(Array(bytes.prefix(length)))
    }

    /// Wakes or idles AppleSPUHIDDriver for accel and gyro; without this, SPU emits 0 input reports.
    private nonisolated static func setSPUMotionStreaming(enabled: Bool) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(
            kIOMainPortDefault,
            IOServiceMatching("AppleSPUHIDDriver"),
            &iterator
        ) == KERN_SUCCESS else {
            return
        }
        defer { IOObjectRelease(iterator) }

        let stateValue: NSNumber = enabled ? 1 : 0
        let intervalValue: NSNumber = enabled ? 10_000 : 0

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            guard let product = IORegistryEntryCreateCFProperty(
                service,
                "Product" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? String,
                  product == "accel" || product == "gyro"
            else {
                continue
            }
            IORegistryEntrySetCFProperty(service, "SensorPropertyReportingState" as CFString, stateValue)
            IORegistryEntrySetCFProperty(service, "SensorPropertyPowerState" as CFString, stateValue)
            IORegistryEntrySetCFProperty(service, "ReportInterval" as CFString, intervalValue)
        }
    }
}

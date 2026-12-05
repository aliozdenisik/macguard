import Foundation

public struct Vector3: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var magnitude: Double {
        (x * x + y * y + z * z).squareRoot()
    }

    public func distance(to other: Vector3) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        let dz = z - other.z
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }
}

/// Calibrated physical motion detector that ignores resting noise and brief table bumps
/// (~10-30ms) while firing within ~50ms of sustained lifting, sliding, or tilting at 100 Hz.
public struct MotionDetector: Sendable {
    public static let accelDeltaThresholdG: Double = 0.12
    public static let gyroRateThresholdDegPerSec: Double = 10.0
    public static let requiredConsecutiveSamples = 5

    private var accelBaseline: Vector3?
    private var accelExceedCount = 0
    private var gyroExceedCount = 0

    public init() {}

    public mutating func processAccel(_ sample: Vector3) -> Bool {
        guard let baseline = accelBaseline else {
            accelBaseline = sample
            return false
        }
        if sample.distance(to: baseline) >= Self.accelDeltaThresholdG {
            accelExceedCount += 1
            if accelExceedCount >= Self.requiredConsecutiveSamples {
                accelExceedCount = 0
                return true
            }
        } else {
            accelExceedCount = 0
        }
        return false
    }

    public mutating func processGyro(_ sample: Vector3) -> Bool {
        if sample.magnitude >= Self.gyroRateThresholdDegPerSec {
            gyroExceedCount += 1
            if gyroExceedCount >= Self.requiredConsecutiveSamples {
                gyroExceedCount = 0
                return true
            }
        } else {
            gyroExceedCount = 0
        }
        return false
    }
}

public struct LidAngleDetector: Sendable {
    public static let deltaThresholdDegrees = 4

    private var baselineAngle: Int?

    public init(baselineAngle: Int? = nil) {
        self.baselineAngle = baselineAngle
    }

    public mutating func processAngle(_ degrees: Int) -> Bool {
        guard let baseline = baselineAngle else {
            baselineAngle = degrees
            return false
        }
        return abs(degrees - baseline) >= Self.deltaThresholdDegrees
    }
}

public enum HIDReportDecoder {
    /// Decodes AppleSPUHIDDevice accel/gyro 22-byte reports: 3 little-endian signed Int32 Q16.16 values at offsets 6, 10, 14.
    public static func decodeSPUVector3(_ bytes: UnsafeBufferPointer<UInt8>) -> Vector3? {
        guard bytes.count >= 18 else { return nil }
        return Vector3(
            x: readQ16(bytes, offset: 6),
            y: readQ16(bytes, offset: 10),
            z: readQ16(bytes, offset: 14)
        )
    }

    public static func decodeSPUVector3(_ bytes: [UInt8]) -> Vector3? {
        bytes.withUnsafeBufferPointer { decodeSPUVector3($0) }
    }

    /// Decodes AppleSPUHIDDevice lid angle (las) 3-byte report: [reportID=1, lo, hi] -> 0...360 degrees.
    public static func decodeLidAngle(_ bytes: UnsafeBufferPointer<UInt8>) -> Int? {
        guard bytes.count >= 3 else { return nil }
        let angle = Int(UInt16(bytes[1]) | (UInt16(bytes[2]) << 8))
        guard (0...360).contains(angle) else { return nil }
        return angle
    }

    public static func decodeLidAngle(_ bytes: [UInt8]) -> Int? {
        bytes.withUnsafeBufferPointer { decodeLidAngle($0) }
    }

    private static func readQ16(_ bytes: UnsafeBufferPointer<UInt8>, offset: Int) -> Double {
        let raw = UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
        return Double(Int32(bitPattern: raw)) / 65536.0
    }
}

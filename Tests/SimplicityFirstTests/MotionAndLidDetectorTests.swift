import SimplicityFirstCore
import Testing

struct MotionAndLidDetectorTests {
    @Test func motionDetectorIgnoresRestingNoiseAndBriefTableVibrationAndFiresOnSustainedMovement() {
        var detector = MotionDetector()

        // Resting flat on desk (baseline captured from first sample).
        for _ in 0..<20 {
            let accelFired = detector.processAccel(Vector3(x: 0.005, y: -0.015, z: -1.005))
            let gyroFired = detector.processGyro(Vector3(x: 0.12, y: -0.12, z: -0.12))
            #expect(!accelFired)
            #expect(!gyroFired)
        }

        // Minor table vibration (e.g., setting a cup down: brief 2-sample impulse then back to rest).
        let bump1 = detector.processAccel(Vector3(x: 0.02, y: -0.01, z: -0.82))
        let bump2 = detector.processAccel(Vector3(x: 0.01, y: -0.02, z: -1.16))
        let settle = detector.processAccel(Vector3(x: 0.005, y: -0.015, z: -1.005))
        #expect(!bump1)
        #expect(!bump2)
        #expect(!settle)

        // Small continuous table rumble below threshold.
        for _ in 0..<20 {
            let rumbleAccel = detector.processAccel(Vector3(x: 0.04, y: -0.04, z: -0.96))
            let rumbleGyro = detector.processGyro(Vector3(x: 2.0, y: -1.5, z: 1.0))
            #expect(!rumbleAccel)
            #expect(!rumbleGyro)
        }

        // Lifting/moving the laptop: sustained acceleration delta above threshold fires.
        var firedOnAccel = false
        for _ in 0..<5 {
            if detector.processAccel(Vector3(x: 0.05, y: 0.05, z: -1.25)) {
                firedOnAccel = true
            }
        }
        #expect(firedOnAccel)

        // Rotating/tilting the laptop: sustained gyro angular rate above threshold fires.
        var firedOnGyro = false
        for _ in 0..<5 {
            if detector.processGyro(Vector3(x: 15.0, y: 0.0, z: 0.0)) {
                firedOnGyro = true
            }
        }
        #expect(firedOnGyro)
    }

    @Test func motionDetectorCalibratesBaselineOnTiltedLaptopStand() {
        var detector = MotionDetector()
        // Tilted ~18 degrees on a stand (still 1g magnitude, different axis distribution).
        let tiltedRest = Vector3(x: 0.309, y: 0.0, z: -0.951)

        for _ in 0..<20 {
            let fired = detector.processAccel(tiltedRest)
            #expect(!fired)
        }
    }

    @Test func lidAngleDetectorCapturesBaselineIgnoresSmallJitterAndFiresOnDelta() {
        var detector = LidAngleDetector()

        // First reading establishes baseline (e.g., 127 degrees open).
        let baseline = detector.processAngle(127)
        #expect(!baseline)

        // Small jitter below threshold (+/- 3 degrees) is ignored.
        let jitterDown = detector.processAngle(124)
        let jitterUp = detector.processAngle(130)
        #expect(!jitterDown)
        #expect(!jitterUp)

        // Closing the lid by 4 degrees immediately triggers.
        let closing = detector.processAngle(123)
        #expect(closing)

        // Opening the lid by 4 degrees from baseline also triggers.
        let opening = detector.processAngle(131)
        #expect(opening)
    }

    @Test func hidReportDecoderParsesMac173AccelGyroAndLidAngleReports() {
        // Real captured 22-byte accel report from Mac17,3 resting flat on desk.
        let accelBytes: [UInt8] = [
            0xe6, 0xa8, 0x00, 0x00, 0x00, 0x00,
            0x3c, 0x01, 0x00, 0x00,
            0x39, 0xfc, 0xff, 0xff,
            0xae, 0xfe, 0xfe, 0xff,
            0x80, 0x99, 0x24, 0x00,
        ]
        let accel = HIDReportDecoder.decodeSPUVector3(accelBytes)
        #expect(accel != nil)
        if let accel {
            #expect(abs(accel.x - 0.00482) < 0.0005)
            #expect(abs(accel.y - (-0.01476)) < 0.0005)
            #expect(abs(accel.z - (-1.00516)) < 0.0005)
        }

        // Real captured 22-byte gyro report from Mac17,3 resting flat on desk.
        let gyroBytes: [UInt8] = [
            0x01, 0x00, 0x00, 0x00, 0x00, 0x00,
            0x40, 0x1f, 0x00, 0x00,
            0xc0, 0xe0, 0xff, 0xff,
            0xc0, 0xe0, 0xff, 0xff,
            0x80, 0xaa, 0x24, 0x00,
        ]
        let gyro = HIDReportDecoder.decodeSPUVector3(gyroBytes)
        #expect(gyro != nil)
        if let gyro {
            #expect(abs(gyro.x - 0.12207) < 0.0005)
            #expect(abs(gyro.y - (-0.12207)) < 0.0005)
            #expect(abs(gyro.z - (-0.12207)) < 0.0005)
        }

        // Short SPU report rejected.
        #expect(HIDReportDecoder.decodeSPUVector3([0x01, 0x02, 0x03]) == nil)

        // Real captured 3-byte lid angle report ([01 7f 00] -> 127 degrees).
        #expect(HIDReportDecoder.decodeLidAngle([0x01, 0x7f, 0x00]) == 127)
        // Short or out-of-range lid angle report rejected.
        #expect(HIDReportDecoder.decodeLidAngle([0x01, 0x7f]) == nil)
        #expect(HIDReportDecoder.decodeLidAngle([0x01, 0xFF, 0x01]) == nil)
    }
}

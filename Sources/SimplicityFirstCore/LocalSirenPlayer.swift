import AudioToolbox
import AVFoundation
import CoreAudio
import Foundation

@MainActor
public final class LocalSirenPlayer {
    private static let volumeEnforcementInterval: TimeInterval = 0.25
    private static let cycleDurationSeconds: Double = 0.5
    private static let lowToneHz: Double = 960
    private static let highToneHz: Double = 1_440

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var volumeTimer: Timer?
    private var isPlaying = false

    public init() {}

    public func start() {
        guard !isPlaying else { return }
        isPlaying = true

        Self.enforceMaxOutputVolume()
        volumeTimer = Timer.scheduledTimer(withTimeInterval: Self.volumeEnforcementInterval, repeats: true) { _ in
            Task { @MainActor in
                Self.enforceMaxOutputVolume()
            }
        }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let resolvedRate = sampleRate > 0 ? sampleRate : 44_100
        guard let buffer = Self.makeAlarmBuffer(sampleRate: resolvedRate) else { return }

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
        engine.mainMixerNode.outputVolume = 1.0
        player.volume = 1.0

        do {
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            self.engine = engine
            self.playerNode = player
        } catch {
            engine.stop()
        }
    }

    public func stop() {
        guard isPlaying else { return }
        isPlaying = false

        volumeTimer?.invalidate()
        volumeTimer = nil

        playerNode?.stop()
        engine?.stop()
        playerNode = nil
        engine = nil
    }

    public static func makeAlarmBuffer(sampleRate: Double = 44_100) -> AVAudioPCMBuffer? {
        guard sampleRate > 0 else { return nil }
        let frameCount = AVAudioFrameCount(sampleRate * cycleDurationSeconds)
        guard frameCount > 0,
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channelData = buffer.floatChannelData?[0]
        else {
            return nil
        }

        buffer.frameLength = frameCount
        let total = Int(frameCount)
        let half = total / 2
        let fadeFrames = min(max(Int(sampleRate * 0.002), 1), half / 4)

        for i in 0..<total {
            let inSecondHalf = i >= half
            let freq = inSecondHalf ? highToneHz : lowToneHz
            let segIndex = inSecondHalf ? (i - half) : i
            let segLength = inSecondHalf ? (total - half) : half

            var envelope = 1.0
            if segIndex < fadeFrames {
                envelope = Double(segIndex) / Double(fadeFrames)
            } else if segIndex >= segLength - fadeFrames {
                envelope = Double(segLength - 1 - segIndex) / Double(fadeFrames)
            }

            let phase = 2.0 * Double.pi * freq * Double(i) / sampleRate
            // Fundamental + subtle odd harmonic cuts through ambient noise on laptop speakers.
            let raw = (sin(phase) + 0.25 * sin(3.0 * phase)) * 1.05 * envelope
            channelData[i] = Float(max(-1.0, min(1.0, raw)))
        }

        return buffer
    }

    private static func enforceMaxOutputVolume() {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var deviceAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &deviceAddress,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return }

        var unmute: UInt32 = 0
        var muteAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if isPropertySettable(deviceID: deviceID, address: &muteAddress) {
            AudioObjectSetPropertyData(
                deviceID,
                &muteAddress,
                0,
                nil,
                UInt32(MemoryLayout<UInt32>.size),
                &unmute
            )
        }

        var maxVolume: Float32 = 1.0
        var virtualVolumeAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if isPropertySettable(deviceID: deviceID, address: &virtualVolumeAddress) {
            AudioObjectSetPropertyData(
                deviceID,
                &virtualVolumeAddress,
                0,
                nil,
                UInt32(MemoryLayout<Float32>.size),
                &maxVolume
            )
            return
        }

        // Fallback for output devices that expose per-channel scalar volume instead of virtual main volume.
        for element: AudioObjectPropertyElement in [kAudioObjectPropertyElementMain, 1, 2] {
            var scalarAddress = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: element
            )
            if isPropertySettable(deviceID: deviceID, address: &scalarAddress) {
                AudioObjectSetPropertyData(
                    deviceID,
                    &scalarAddress,
                    0,
                    nil,
                    UInt32(MemoryLayout<Float32>.size),
                    &maxVolume
                )
            }
        }
    }

    private static func isPropertySettable(
        deviceID: AudioDeviceID,
        address: inout AudioObjectPropertyAddress
    ) -> Bool {
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        let status = AudioObjectIsPropertySettable(deviceID, &address, &settable)
        return status == noErr && settable.boolValue
    }
}

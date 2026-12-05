import AVFoundation
import CoreImage
import Foundation
import ImageIO

public enum FrontCameraCapture {
    public static let maxAttachmentBytes = 500_000

    public static func encodeJPEG(from image: CIImage, maxBytes: Int = maxAttachmentBytes) -> Data? {
        let context = CIContext(options: nil)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        var smallest: Data?
        for quality in [0.7, 0.5, 0.3, 0.15] {
            let options: [CIImageRepresentationOption: Any] = [
                CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): quality,
            ]
            guard let data = context.jpegRepresentation(of: image, colorSpace: colorSpace, options: options) else {
                continue
            }
            if data.count <= maxBytes {
                return data
            }
            if smallest == nil || data.count < smallest!.count {
                smallest = data
            }
        }
        return smallest
    }

    public static func capture(
        timeout: TimeInterval = 2,
        allowPermissionPrompt: Bool = false,
        authorizationStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    ) async -> Data? {
        guard timeout > 0 else { return nil }

        switch authorizationStatus {
        case .authorized:
            break
        case .notDetermined:
            guard allowPermissionPrompt, await AVCaptureDevice.requestAccess(for: .video) else {
                return nil
            }
        case .denied, .restricted:
            return nil
        @unknown default:
            return nil
        }

        return await withCheckedContinuation { continuation in
            let runner = CaptureSessionRunner()
            runner.start(timeout: timeout) { data in
                continuation.resume(returning: data)
            }
        }
    }
}

private final class CaptureSessionRunner: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    // Skip cold-start ISP frames while auto-exposure warms up (~0.35s at 30 fps).
    private static let warmupFrameCount = 10

    // All mutable state is accessed exclusively on this serial queue.
    private let queue = DispatchQueue(label: "com.simplicityfirst.camera")
    private var session: AVCaptureSession?
    private var completion: (@Sendable (Data?) -> Void)?
    private var finished = false
    private var framesSeen = 0
    private var latestImage: CIImage?

    func start(timeout: TimeInterval, completion: @escaping @Sendable (Data?) -> Void) {
        queue.async {
            self.completion = completion
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device)
            else {
                self.finish(with: nil)
                return
            }

            let session = AVCaptureSession()
            if session.canSetSessionPreset(.hd1280x720) {
                session.sessionPreset = .hd1280x720
            } else if session.canSetSessionPreset(.medium) {
                session.sessionPreset = .medium
            }

            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: self.queue)

            guard session.canAddInput(input), session.canAddOutput(output) else {
                self.finish(with: nil)
                return
            }

            session.addInput(input)
            session.addOutput(output)
            self.session = session

            self.queue.asyncAfter(deadline: .now() + timeout) {
                let fallbackData = self.latestImage.flatMap { FrontCameraCapture.encodeJPEG(from: $0) }
                self.finish(with: fallbackData)
            }
            session.startRunning()
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard !finished, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        framesSeen += 1
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        latestImage = image
        guard framesSeen >= Self.warmupFrameCount else { return }
        finish(with: FrontCameraCapture.encodeJPEG(from: image))
    }

    private func finish(with data: Data?) {
        guard !finished else { return }
        finished = true
        latestImage = nil
        session?.stopRunning()
        session = nil
        let callback = completion
        completion = nil
        callback?(data)
    }
}

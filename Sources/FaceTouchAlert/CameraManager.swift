import AVFoundation
import CoreVideo
import QuartzCore

/// Captures frames from the built-in camera and hands them on at a throttled rate.
/// All frame callbacks happen on `videoQueue`.
final class CameraManager: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "facetouch.camera.session")
    let videoQueue = DispatchQueue(label: "facetouch.camera.frames", qos: .userInitiated)

    private var configured = false
    private var lastFrameTime: CFTimeInterval = 0

    /// Frames per second to process. Only read/written on `videoQueue`.
    var targetFPS: Double = 8

    /// Called on `videoQueue` with each accepted frame.
    var onFrame: ((CVPixelBuffer, CFTimeInterval) -> Void)?

    static var authorizationStatus: AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .video)
    }

    static func requestAccess() async -> Bool {
        switch authorizationStatus {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    /// Starts the camera. Completion receives an error message, or nil on success.
    func start(completion: @escaping (String?) -> Void) {
        sessionQueue.async {
            if !self.configured {
                if let error = self.configure() {
                    completion(error)
                    return
                }
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            completion(nil)
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func configure() -> String? {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        } else {
            session.sessionPreset = .low
        }

        // Prefer the MacBook's built-in camera over Continuity Camera (iPhone).
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera],
            mediaType: .video,
            position: .unspecified
        )
        guard let device = discovery.devices.first ?? AVCaptureDevice.default(for: .video) else {
            return "No camera found"
        }

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input) else { return "Camera is not available" }
            session.addInput(input)
        } catch {
            return "Camera error: \(error.localizedDescription)"
        }

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(output) else { return "Cannot read camera frames" }
        session.addOutput(output)
        return nil
    }

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard now - lastFrameTime >= 1.0 / targetFPS else { return }
        lastFrameTime = now
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onFrame?(pixelBuffer, now)
    }
}

import Foundation
import CoreImage
import CoreVideo

/// Glues camera -> Vision -> classifier together. Everything runs on the camera's frame queue.
final class Watcher {
    struct DebugSnapshot {
        var image: CGImage?
        var face: CGRect?
        var zone: CGRect?
        var handPoints: [CGPoint]
        var pointsInZone: Int
        var isTouching: Bool
        var fps: Double
    }

    let camera = CameraManager()
    private let analyzer = FrameAnalyzer()
    private let classifier = TouchClassifier()
    private let ciContext = CIContext()

    private var queue: DispatchQueue { camera.videoQueue }
    private var debugEnabled = false

    /// Fired (on the frame queue) when a touch should be alerted.
    var onTouch: (() -> Void)?
    /// Fired (on the frame queue) with debug info, only while debug is enabled.
    var onDebug: ((DebugSnapshot) -> Void)?

    // Save battery: drop to a low frame rate when nobody is in front of the camera.
    private let activeFPS: Double = 8
    private let idleFPS: Double = 2
    private let idleAfter: Double = 10

    init() {
        camera.onFrame = { [weak self] buffer, time in
            self?.process(buffer, time: time)
        }
    }

    func start(completion: @escaping (String?) -> Void) {
        queue.async { self.classifier.reset() }
        camera.start(completion: completion)
    }

    func stop() { camera.stop() }

    func configure(holdDuration: Double, cooldown: Double, margins: ZoneMargins) {
        queue.async {
            self.classifier.holdDuration = holdDuration
            self.classifier.cooldown = cooldown
            self.classifier.margins = margins
        }
    }

    func setDebug(_ enabled: Bool) {
        queue.async { self.debugEnabled = enabled }
    }

    private func process(_ buffer: CVPixelBuffer, time: Double) {
        let result = analyzer.analyze(buffer)
        let output = classifier.update(face: result.face, handPoints: result.handPoints, time: time)

        let idle = time - classifier.lastFaceSeenAt > idleAfter && !debugEnabled
        camera.targetFPS = idle ? idleFPS : activeFPS

        if output.shouldAlert { onTouch?() }

        if debugEnabled {
            let ciImage = CIImage(cvPixelBuffer: buffer)
            let image = ciContext.createCGImage(ciImage, from: ciImage.extent)
            onDebug?(DebugSnapshot(
                image: image,
                face: result.face,
                zone: output.zone,
                handPoints: result.handPoints,
                pointsInZone: output.pointsInZone,
                isTouching: output.isTouching,
                fps: camera.targetFPS
            ))
        }
    }
}

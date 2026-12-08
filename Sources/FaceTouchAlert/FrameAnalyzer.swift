import Vision
import CoreVideo

/// Runs Apple's on-device Vision models on a frame: face rectangle + hand joints.
/// Coordinates are normalized (0...1) with the origin at the bottom-left (Vision convention).
final class FrameAnalyzer {
    struct Result {
        var face: CGRect?
        var handPoints: [CGPoint]
    }

    private let faceRequest = VNDetectFaceRectanglesRequest()
    private let handRequest: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        return request
    }()

    /// Minimum confidence for a hand joint to count.
    var minJointConfidence: Float = 0.3

    func analyze(_ pixelBuffer: CVPixelBuffer) -> Result {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([faceRequest, handRequest])
        } catch {
            return Result(face: nil, handPoints: [])
        }

        // Use the largest face in view (that's you, not someone behind you).
        let face = (faceRequest.results ?? [])
            .max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }?
            .boundingBox

        var points: [CGPoint] = []
        for hand in handRequest.results ?? [] {
            guard let joints = try? hand.recognizedPoints(.all) else { continue }
            for (name, joint) in joints where name != .wrist && joint.confidence >= minJointConfidence {
                points.append(joint.location)
            }
        }
        return Result(face: face, handPoints: points)
    }
}

import Foundation
import CoreGraphics

/// How far the touch zone extends beyond the detected face, as fractions of the face size.
/// Sides are in camera (Vision) coordinates: minX/maxX are the image's left/right
/// (mirrored on screen), top/bottom are above the forehead / below the chin.
struct ZoneMargins: Equatable {
    var minX: Double
    var maxX: Double
    var top: Double
    var bottom: Double

    static let standard = ZoneMargins(minX: 0.15, maxX: 0.15, top: 0.10, bottom: 0.45)
    /// Margins may go slightly negative (zone smaller than the face) but never invert.
    static let range: ClosedRange<Double> = -0.4...2.0
}

/// Decides whether the current frames amount to "touching face/beard".
/// Not thread-safe: use from a single queue.
final class TouchClassifier {
    struct Output {
        var zone: CGRect?
        var pointsInZone: Int
        var isTouching: Bool
        var shouldAlert: Bool
    }

    /// How long a touch must last before alerting (seconds).
    var holdDuration: Double = 0.6
    /// Minimum time between two alerts (seconds).
    var cooldown: Double = 20
    /// How many hand joints must be inside the face zone.
    var minPointsInZone = 3
    /// Shape of the touch zone around the face.
    var margins = ZoneMargins.standard

    /// When the hand covers the face, face detection often fails.
    /// Keep using the last seen face for this long.
    private let faceMemory: Double = 1.5
    /// Short gaps in detection don't reset an ongoing touch.
    private let gapTolerance: Double = 0.4

    private var lastFace: CGRect?
    private var lastFaceTime: Double = -.infinity
    private var touchStart: Double?
    private var lastTouchSeen: Double = -.infinity
    private var lastAlert: Double = -.infinity

    private(set) var lastFaceSeenAt: Double = -.infinity

    func update(face: CGRect?, handPoints: [CGPoint], time: Double) -> Output {
        if let face {
            lastFace = face
            lastFaceTime = time
            lastFaceSeenAt = time
        }
        let referenceFace = face ?? (time - lastFaceTime < faceMemory ? lastFace : nil)
        let zone = referenceFace.map { Self.touchZone(for: $0, margins: margins) }

        let inZone = zone.map { z in handPoints.filter { z.contains($0) }.count } ?? 0
        let touching = inZone >= minPointsInZone

        if touching {
            if touchStart == nil { touchStart = time }
            lastTouchSeen = time
        } else if time - lastTouchSeen > gapTolerance {
            touchStart = nil
        }

        var shouldAlert = false
        if let start = touchStart, time - start >= holdDuration, time - lastAlert >= cooldown {
            shouldAlert = true
            lastAlert = time
            touchStart = nil
        }
        return Output(zone: zone, pointsInZone: inZone, isTouching: touching, shouldAlert: shouldAlert)
    }

    func reset() {
        touchStart = nil
        lastFace = nil
        lastFaceTime = -.infinity
    }

    /// The face box expanded by the margins (by default: a bit wider, stretched down over the beard).
    /// Vision coordinates: origin bottom-left, so "down" means smaller y.
    static func touchZone(for face: CGRect, margins m: ZoneMargins) -> CGRect {
        let w = face.width, h = face.height
        let zone = CGRect(
            x: face.minX - w * m.minX,
            y: face.minY - h * m.bottom,
            width: w * (1 + m.minX + m.maxX),
            height: h * (1 + m.top + m.bottom)
        )
        return zone.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }
}

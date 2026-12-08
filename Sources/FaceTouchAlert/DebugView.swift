import SwiftUI

/// Shows the camera feed with what the detector sees, and lets you drag the touch zone's edges.
///
/// Coordinates: Vision uses normalized 0...1 with origin bottom-left. The view shows the image
/// mirrored (like a selfie), so a Vision point (x, y) is drawn at ((1 - x) * width, (1 - y) * height).
struct DebugView: View {
    @ObservedObject var model: AppModel

    private enum Edge: CaseIterable { case minX, maxX, top, bottom }

    /// Face frozen at the start of a drag, so the zone doesn't jitter while you adjust it.
    @State private var dragFace: CGRect?
    @State private var activeEdge: Edge?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Color.black
                if let snap = model.debug, let image = snap.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .scaleEffect(x: -1, y: 1)  // mirror the picture only; overlay mirrors itself
                        .overlay {
                            GeometryReader { geo in
                                overlay(snap, size: geo.size)
                            }
                            .coordinateSpace(name: "camera")
                        }
                } else {
                    Text(model.isRunning ? "Waiting for frames…" : "Camera is off — turn on “Watching” in the menu bar.")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 640, height: 480)

            if let snap = model.debug {
                HStack(spacing: 16) {
                    Label(snap.face == nil ? "No face" : "Face found", systemImage: "face.smiling")
                    Label("\(snap.handPoints.count) hand points", systemImage: "hand.raised")
                    Label("\(snap.pointsInZone) in zone", systemImage: "scope")
                    Text(snap.isTouching ? "TOUCHING" : "clear")
                        .bold()
                        .foregroundStyle(snap.isTouching ? .red : .green)
                }
                .font(.callout)
            }

            HStack {
                Text("Drag the white handles to reshape the zone. It follows your face and is saved automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset Zone") { model.resetZone() }
                    .disabled(model.zoneMargins == .standard)
            }
            Text("Yellow = detected face · Blue = touch zone (red while touching) · Dots = hand joints")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .onAppear { model.setDebug(true) }
        .onDisappear { model.setDebug(false) }
    }

    // MARK: Overlay

    @ViewBuilder
    private func overlay(_ snap: Watcher.DebugSnapshot, size: CGSize) -> some View {
        // Compute the zone locally from the current margins so dragging feels instant.
        let face = dragFace ?? snap.face
        let zone = face.map { TouchClassifier.touchZone(for: $0, margins: model.zoneMargins) } ?? snap.zone

        Canvas { ctx, size in
            if let zone {
                ctx.stroke(Path(toView(zone, size)), with: .color(snap.isTouching ? .red : .blue), lineWidth: 3)
            }
            if let face = snap.face {
                ctx.stroke(Path(toView(face, size)), with: .color(.yellow), lineWidth: 2)
            }
            for p in snap.handPoints {
                let pt = toView(p, size)
                let inside = zone?.contains(p) ?? false
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)),
                         with: .color(inside ? .red : .green))
            }
        }

        // Handles only when we know where the face is (margins are relative to it).
        if let face, let zone {
            let rect = toView(zone, size)
            ForEach(Edge.allCases, id: \.self) { edge in
                handle(highlighted: activeEdge == edge)
                    .position(handlePosition(edge, in: rect))
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .named("camera"))
                            .onChanged { value in
                                if dragFace == nil { dragFace = face }
                                activeEdge = edge
                                update(edge, to: value.location, size: size, face: dragFace ?? face)
                            }
                            .onEnded { _ in
                                dragFace = nil
                                activeEdge = nil
                            }
                    )
            }
        }
    }

    private func handle(highlighted: Bool) -> some View {
        Circle()
            .fill(highlighted ? Color.blue : Color.white)
            .overlay(Circle().stroke(Color.blue, lineWidth: 2))
            .frame(width: 16, height: 16)
            .contentShape(Circle().inset(by: -8))  // bigger hit area
    }

    /// Where each edge's handle sits on screen. Mirrored: Vision's maxX side is on the screen's left.
    private func handlePosition(_ edge: Edge, in r: CGRect) -> CGPoint {
        switch edge {
        case .maxX: return CGPoint(x: r.minX, y: r.midY)
        case .minX: return CGPoint(x: r.maxX, y: r.midY)
        case .top: return CGPoint(x: r.midX, y: r.minY)
        case .bottom: return CGPoint(x: r.midX, y: r.maxY)
        }
    }

    /// Converts a drag location back into a margin relative to the face.
    private func update(_ edge: Edge, to location: CGPoint, size: CGSize, face f: CGRect) {
        let vx = 1 - location.x / size.width   // undo mirroring
        let vy = 1 - location.y / size.height  // undo y flip
        var m = model.zoneMargins
        switch edge {
        case .minX: m.minX = (f.minX - vx) / f.width
        case .maxX: m.maxX = (vx - f.maxX) / f.width
        case .top: m.top = (vy - f.maxY) / f.height
        case .bottom: m.bottom = (f.minY - vy) / f.height
        }
        let r = ZoneMargins.range
        m.minX = m.minX.clamped(to: r); m.maxX = m.maxX.clamped(to: r)
        m.top = m.top.clamped(to: r); m.bottom = m.bottom.clamped(to: r)
        model.zoneMargins = m
    }

    // MARK: Coordinate helpers

    private func toView(_ r: CGRect, _ size: CGSize) -> CGRect {
        CGRect(x: (1 - r.maxX) * size.width, y: (1 - r.maxY) * size.height,
               width: r.width * size.width, height: r.height * size.height)
    }

    private func toView(_ p: CGPoint, _ size: CGSize) -> CGPoint {
        CGPoint(x: (1 - p.x) * size.width, y: (1 - p.y) * size.height)
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

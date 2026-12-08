import AppKit
import SwiftUI
import UserNotifications

/// Shows the reminder: system notification, sound, and/or a floating on-screen badge.
@MainActor
final class Alerter: NSObject, UNUserNotificationCenterDelegate {
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    // Shown in rotation, one per alert.
    private let messages = [
        "Hands back on the keyboard!",
        "You got this!"
    ]
    private var nextMessage = 0

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func alert(count: Int, notification: Bool, sound: Bool, overlay: Bool) {
        let message = messages[nextMessage]
        nextMessage = (nextMessage + 1) % messages.count
        if notification { postNotification(message: message, count: count) }
        if sound { playPop() }
        if overlay { showOverlay(message: message) }
    }

    /// Soft "Pop" system sound at reduced volume.
    private func playPop() {
        guard let pop = NSSound(named: "Pop") else { return }
        pop.volume = 0.4
        pop.play()
    }

    private func postNotification(message: String, count: Int) {
        let content = UNMutableNotificationContent()
        content.title = "🖐 \(message)"
        content.body = count == 1 ? "First face touch today." : "Face touch #\(count) today."
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    private func showOverlay(message: String) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = NSHostingView(rootView: OverlayView(message: message))

        if let screen = NSScreen.main {
            let size = NSSize(width: 420, height: 90)
            let frame = screen.visibleFrame
            panel.setFrame(NSRect(x: frame.midX - size.width / 2,
                                  y: frame.maxY - size.height - 40,
                                  width: size.width, height: size.height), display: true)
        }

        hideWorkItem?.cancel()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            panel.animator().alphaValue = 1
        }

        let work = DispatchWorkItem { [weak panel] in
            guard let panel else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.4
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return panel
    }

    // Show banners even when our app happens to be active (e.g. debug window open).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

private struct OverlayView: View {
    let message: String
    var body: some View {
        HStack(spacing: 12) {
            Text("🖐").font(.system(size: 34))
            Text(message).font(.system(size: 22, weight: .semibold))
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.red.opacity(0.7), lineWidth: 2))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

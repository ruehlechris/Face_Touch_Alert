import SwiftUI

@main
struct FaceTouchAlertApp: App {
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(systemName: model.menuBarSymbol)
        }
        .menuBarExtraStyle(.menu)

        Window("Camera Debug View", id: "debug") {
            DebugView(model: model)
        }
        .windowResizability(.contentSize)
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(model.statusText)

        if model.cameraDenied {
            Button("Open Camera Privacy Settings…") { model.openCameraSettings() }
        } else if model.menuBarSymbol == "exclamationmark.triangle" {
            Button("Retry Camera") { model.retryCamera() }
        }

        Toggle("Watching", isOn: $model.enabled)

        if model.pausedUntil != nil {
            Button("Resume Now") { model.resume() }
        } else {
            Menu("Pause") {
                Button("15 minutes") { model.pause(minutes: 15) }
                Button("1 hour") { model.pause(minutes: 60) }
                Button("3 hours") { model.pause(minutes: 180) }
            }
            .disabled(!model.enabled)
        }

        Divider()

        Text("Today: \(model.todayCount) touches")
        Text("Yesterday: \(model.yesterdayCount)  ·  Last 7 days: \(model.weekCount)")

        Divider()

        Menu("Alerts") {
            Toggle("Notification banner", isOn: $model.notifyBanner)
            Toggle("Sound", isOn: $model.notifySound)
            Toggle("On-screen badge", isOn: $model.notifyOverlay)
            Divider()
            Button("Test Alert") { model.testAlert() }
        }

        Menu("Sensitivity") {
            Picker("Trigger after", selection: $model.holdDuration) {
                Text("Instantly (0.3 s)").tag(0.3)
                Text("Normal (0.6 s)").tag(0.6)
                Text("Relaxed (1 s)").tag(1.0)
                Text("Only long touches (2 s)").tag(2.0)
            }
            Picker("Wait between alerts", selection: $model.cooldown) {
                Text("5 seconds").tag(5.0)
                Text("20 seconds").tag(20.0)
                Text("1 minute").tag(60.0)
            }
        }

        Toggle("Launch at Login", isOn: Binding(
            get: { model.launchAtLogin },
            set: { model.setLaunchAtLogin($0) }
        ))

        Button("Show Camera Debug View…") {
            openWindow(id: "debug")
            NSApp.activate()
        }

        Divider()
        Button("Quit FaceTouchAlert") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

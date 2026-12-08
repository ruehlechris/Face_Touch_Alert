import AppKit
import AVFoundation
import ServiceManagement
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    // MARK: Settings (persisted)
    @Published var enabled: Bool { didSet { save(enabled, "enabled"); updateRunState() } }
    @Published var notifyBanner: Bool { didSet { save(notifyBanner, "notifyBanner") } }
    @Published var notifySound: Bool { didSet { save(notifySound, "notifySound") } }
    @Published var notifyOverlay: Bool { didSet { save(notifyOverlay, "notifyOverlay") } }
    @Published var holdDuration: Double { didSet { save(holdDuration, "holdDuration"); pushConfig() } }
    @Published var cooldown: Double { didSet { save(cooldown, "cooldown"); pushConfig() } }
    @Published var zoneMargins: ZoneMargins {
        didSet {
            save(zoneMargins.minX, "zoneMinX"); save(zoneMargins.maxX, "zoneMaxX")
            save(zoneMargins.top, "zoneTop"); save(zoneMargins.bottom, "zoneBottom")
            pushConfig()
        }
    }

    // MARK: State
    @Published private(set) var pausedUntil: Date?
    @Published private(set) var isRunning = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var todayCount = 0
    @Published private(set) var yesterdayCount = 0
    @Published private(set) var weekCount = 0
    @Published private(set) var debug: Watcher.DebugSnapshot?
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let watcher = Watcher()
    private let alerter = Alerter()
    private let stats = StatsStore()
    private var screenLocked = false
    private var pauseTimer: Timer?
    private var startInFlight = false

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "enabled": true, "notifyBanner": true, "notifySound": true, "notifyOverlay": true,
            "holdDuration": 0.6, "cooldown": 20.0,
            "zoneMinX": ZoneMargins.standard.minX, "zoneMaxX": ZoneMargins.standard.maxX,
            "zoneTop": ZoneMargins.standard.top, "zoneBottom": ZoneMargins.standard.bottom
        ])
        enabled = d.bool(forKey: "enabled")
        notifyBanner = d.bool(forKey: "notifyBanner")
        notifySound = d.bool(forKey: "notifySound")
        notifyOverlay = d.bool(forKey: "notifyOverlay")
        holdDuration = d.double(forKey: "holdDuration")
        cooldown = d.double(forKey: "cooldown")
        zoneMargins = ZoneMargins(minX: d.double(forKey: "zoneMinX"), maxX: d.double(forKey: "zoneMaxX"),
                                  top: d.double(forKey: "zoneTop"), bottom: d.double(forKey: "zoneBottom"))

        watcher.onTouch = { [weak self] in
            Task { @MainActor in self?.handleTouch() }
        }
        watcher.onDebug = { [weak self] snapshot in
            Task { @MainActor in self?.debug = snapshot }
        }

        refreshStats()
        pushConfig()
        observeScreenLock()
        alerter.requestNotificationPermission()
        updateRunState()
    }

    // MARK: Status

    var menuBarSymbol: String {
        if errorMessage != nil { return "exclamationmark.triangle" }
        return isRunning ? "hand.raised.fill" : "hand.raised.slash"
    }

    var statusText: String {
        if let errorMessage { return errorMessage }
        if !enabled { return "Off" }
        if let pausedUntil {
            return "Paused until \(pausedUntil.formatted(date: .omitted, time: .shortened))"
        }
        if screenLocked { return "Screen locked, camera off" }
        return isRunning ? "Watching your hands" : "Starting camera…"
    }

    var cameraDenied: Bool {
        let status = CameraManager.authorizationStatus
        return status == .denied || status == .restricted
    }

    // MARK: Actions

    func pause(minutes: Int) {
        pausedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
        pauseTimer?.invalidate()
        pauseTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.resume() }
        }
        updateRunState()
    }

    func resetZone() {
        zoneMargins = .standard
    }

    func resume() {
        pauseTimer?.invalidate()
        pauseTimer = nil
        pausedUntil = nil
        updateRunState()
    }

    func testAlert() {
        alerter.alert(count: todayCount, notification: notifyBanner, sound: notifySound, overlay: notifyOverlay)
    }

    func setDebug(_ on: Bool) {
        watcher.setDebug(on)
        if !on { debug = nil }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Launch at login failed: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openCameraSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    func retryCamera() {
        errorMessage = nil
        updateRunState()
    }

    // MARK: Internals

    private func handleTouch() {
        guard isRunning else { return }
        let count = stats.recordTouch()
        refreshStats()
        alerter.alert(count: count, notification: notifyBanner, sound: notifySound, overlay: notifyOverlay)
    }

    private func refreshStats() {
        todayCount = stats.today
        yesterdayCount = stats.yesterday
        weekCount = stats.last7Days
    }

    private func pushConfig() {
        watcher.configure(holdDuration: holdDuration, cooldown: cooldown, margins: zoneMargins)
    }

    private var shouldRun: Bool {
        enabled && pausedUntil == nil && !screenLocked
    }

    private func updateRunState() {
        if shouldRun {
            guard !isRunning, !startInFlight, errorMessage == nil else { return }
            startInFlight = true
            Task {
                let granted = await CameraManager.requestAccess()
                guard granted else {
                    self.startInFlight = false
                    self.errorMessage = "Camera access denied"
                    return
                }
                self.watcher.start { error in
                    Task { @MainActor in
                        self.startInFlight = false
                        if let error {
                            self.errorMessage = error
                        } else if self.shouldRun {
                            self.isRunning = true
                        } else {
                            self.watcher.stop()  // state changed while starting
                        }
                    }
                }
            }
        } else if isRunning {
            watcher.stop()
            isRunning = false
        }
    }

    private func observeScreenLock() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setScreenLocked(true) }
        }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setScreenLocked(false) }
        }
        let wnc = NSWorkspace.shared.notificationCenter
        wnc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setScreenLocked(true) }
        }
        wnc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setScreenLocked(false) }
        }
    }

    private func setScreenLocked(_ locked: Bool) {
        screenLocked = locked
        if !locked { refreshStats() }  // day may have rolled over
        updateRunState()
    }

    private func save(_ value: Any, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }
}

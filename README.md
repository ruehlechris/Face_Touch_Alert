# Face Touch Alert

A macOS menu bar app that uses your Mac's camera to notice when you touch your face or beard, and gently reminds you to stop.

All processing happens on your Mac with Apple's Vision framework. No frames are stored or sent anywhere.

I noticed I'd picked up the habit of touching my face whenever I'm concentrating, and most of my focused time is spent at the computer. Face Touch Alert watches for it while I work and gives me a quick nudge each time without interrupting my flow of work, so I can catch the habit in the moment and gradually break it.

<img width="514" height="151" alt="image" src="https://github.com/user-attachments/assets/07ff47bb-bf2c-43f6-a721-fae50b9fb53a" />

## Requirements

- macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not needed.

## Build & run

```bash
git clone <this repo>
cd FaceTouchAlert
./build-app.sh --install
```

This builds the app, installs it to `/Applications` (or `~/Applications` if that isn't writable) and launches it.
On first launch, allow camera and notification access.

The app is ad-hoc signed, so rebuilding may make macOS ask for camera access again.

## Using it

Click the ✋ icon in the menu bar to:

- turn watching on/off, or pause for 15 min / 1 h / 3 h
- see today's, yesterday's and this week's touch counts
- choose alerts: notification banner, sound, on-screen badge
- set how long a touch must last before alerting, and the wait between alerts
- start at login

The camera turns off automatically while the screen is locked or the Mac is asleep.

### Adjusting the touch zone

Open **Show Camera Debug View…** from the menu. You'll see the camera with the detected face (yellow), the touch zone (blue, red while touching) and your hand joints. Drag the white handles on the zone's edges to make it bigger or smaller. The zone follows your face and is saved automatically. **Reset Zone** restores the default.

## How it works

| File | Role |
|---|---|
| `CameraManager.swift` | AVFoundation capture, throttled to ~8 fps (2 fps when no one is in view) |
| `FrameAnalyzer.swift` | Vision: face rectangle + hand joints |
| `TouchClassifier.swift` | Touch zone = face box with adjustable margins; touch = ≥3 hand joints in zone for the hold time; cooldown between alerts |
| `Watcher.swift` | Wires camera → analyzer → classifier |
| `Alerter.swift` | Notification banner, sound, floating on-screen badge, rotating messages |
| `AppModel.swift` | State, settings, pause, auto-off on screen lock/sleep, launch at login |
| `DebugView.swift` | Live camera view with detections and a draggable touch zone |
| `scripts/make-icon.swift` | Renders the app icon (`Resources/AppIcon.icns`) |

To regenerate the icon:

```bash
swift scripts/make-icon.swift build/icon_1024.png
# then build an .iconset with sips and convert with iconutil
```

## License

MIT, see [LICENSE](LICENSE).

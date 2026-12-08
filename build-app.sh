#!/bin/bash
# Builds FaceTouchAlert.app (release) into ./build.
# Usage: ./build-app.sh            -> build only
#        ./build-app.sh --install  -> build and copy to /Applications, then launch
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="FaceTouchAlert"
BUNDLE_ID="com.local.facetouchalert"
APP="build/${APP_NAME}.app"
# Unique build number so macOS refreshes cached icons/metadata after each build.
BUILD_NUMBER="$(date +%Y%m%d%H%M)"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/${APP_NAME}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/${APP_NAME}"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>Face Touch Alert</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>${APP_NAME}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSCameraUsageDescription</key>
    <string>Face Touch Alert watches for your hands touching your face. All processing happens on this Mac; no images are stored or sent anywhere.</string>
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS can remember camera/notification permissions.
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    # Use /Applications if writable, otherwise ~/Applications (e.g. on managed Macs).
    DEST="/Applications"
    if [[ ! -w "$DEST" ]]; then
        DEST="$HOME/Applications"
        mkdir -p "$DEST"
    fi
    pkill -x "$APP_NAME" 2>/dev/null || true
    rm -rf "${DEST}/${APP_NAME}.app"
    cp -R "$APP" "$DEST/"
    # Make sure macOS only knows the installed copy, not the one in ./build.
    LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
    "$LSREGISTER" -u "$APP" 2>/dev/null || true
    "$LSREGISTER" -f "${DEST}/${APP_NAME}.app"
    open "${DEST}/${APP_NAME}.app"
    echo "Installed and launched ${DEST}/${APP_NAME}.app"
fi

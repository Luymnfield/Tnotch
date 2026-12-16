#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="Tnotch"
BUNDLE_ID="com.toolula.tnotch"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/Tnotch"
if [[ ! -x "$BIN_PATH" ]]; then
    echo "Error: release binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
if [[ -f "$ROOT_DIR/Resources/AppIcon_1024.png" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon_1024.png" "$RESOURCES_DIR/AppIcon_1024.png"
fi

# Copy SwiftPM resource bundles into Contents/Resources so Bundle.module resolves inside the .app bundle
BIN_DIR="$(dirname "$BIN_PATH")"
for bundle in "$BIN_DIR"/*.bundle; do
    if [[ -d "$bundle" ]]; then
        cp -R "$bundle" "$RESOURCES_DIR/"
    fi
done

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Tnotch</string>
    <key>CFBundleExecutable</key>
    <string>Tnotch</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.toolula.tnotch</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Tnotch</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Tnotch displays your upcoming calendar events and schedule inside the notch.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>Tnotch displays your upcoming calendar events and schedule inside the notch.</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>Tnotch displays your upcoming reminders inside the notch and Lock Screen widgets.</string>
    <key>NSRemindersUsageDescription</key>
    <string>Tnotch displays your upcoming reminders inside the notch and Lock Screen widgets.</string>
    <key>NSCameraUsageDescription</key>
    <string>Tnotch uses the camera solely for the built-in Webcam Mirror preview when you open it.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>Tnotch displays battery and connection HUDs when Bluetooth headphones or accessories connect.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Tnotch uses Apple Events to display track info and control playback in Apple Music or Spotify.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "Ad-hoc signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null

echo "Done: $APP_BUNDLE"

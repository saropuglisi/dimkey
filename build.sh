#!/bin/bash
set -e

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$SRC_DIR/build"
APP_NAME="KbBrightnessBar.app"
APP_BUNDLE="$BUILD_DIR/$APP_NAME"
CACHE_DIR="$SRC_DIR/swift_cache"

echo "==> Creating build directory..."
mkdir -p "$BUILD_DIR"
mkdir -p "$CACHE_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

echo "==> Creating Info.plist..."
cat << 'EOF' > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>KbBrightnessBar</string>
    <key>CFBundleIdentifier</key>
    <string>community.MacKeyboardBrightness</string>
    <key>CFBundleName</key>
    <string>Keyboard Dimmer</string>
    <key>CFBundleDisplayName</key>
    <string>Keyboard Dimmer</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSUIElement</key>
    <false/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

cp "$SRC_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> Compiling Swift sources..."
swiftc -module-cache-path "$CACHE_DIR" \
    -O \
    -F /System/Library/PrivateFrameworks \
    -framework AppKit \
    -framework SwiftUI \
    -framework Foundation \
    -framework IOKit \
    -framework CoreBrightness \
    "$SRC_DIR/KeyboardEngine.swift" \
    "$SRC_DIR/BrightnessView.swift" \
    "$SRC_DIR/AppDelegate.swift" \
    "$SRC_DIR/main.swift" \
    -o "$APP_BUNDLE/Contents/MacOS/KbBrightnessBar"

echo "==> Build successful! App available at: $APP_BUNDLE"

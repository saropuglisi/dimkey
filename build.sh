#!/bin/bash
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$SRC_DIR/build"
APP_NAME="DimKey.app"
FINAL_BUNDLE="$BUILD_DIR/$APP_NAME"
CACHE_DIR="$SRC_DIR/swift_cache"
SIGN_IDENTITY="${DIMKEY_SIGN_IDENTITY:--}"

if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
    echo "Build DimKey from a native Apple Silicon macOS terminal." >&2
    exit 1
fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Install the Xcode Command Line Tools with xcode-select --install." >&2
    exit 1
fi

echo "==> Creating build directory..."
mkdir -p "$BUILD_DIR" "$CACHE_DIR"
STAGING_DIR="$(mktemp -d "$BUILD_DIR/.dimkey-build.XXXXXXXX")"
APP_BUNDLE="$STAGING_DIR/$APP_NAME"
PREVIOUS_BUNDLE="$STAGING_DIR/previous.app"
PUBLISH_LOCK="$BUILD_DIR/.dimkey-publish"
publishing=false

cleanup() {
    if "$publishing"; then
        if [[ -d "$PREVIOUS_BUNDLE" && ! -e "$FINAL_BUNDLE" ]]; then
            if ! mv "$PREVIOUS_BUNDLE" "$FINAL_BUNDLE"; then
                echo "Previous build preserved at $PREVIOUS_BUNDLE" >&2
                rmdir "$PUBLISH_LOCK"
                return
            fi
        fi
        rmdir "$PUBLISH_LOCK"
    fi
    rm -rf "$STAGING_DIR"
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

echo "==> Creating Info.plist..."
cat << 'EOF' > "$APP_BUNDLE/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>DimKey</string>
    <key>CFBundleIdentifier</key>
    <string>io.github.saropuglisi.dimkey</string>
    <key>CFBundleName</key>
    <string>DimKey</string>
    <key>CFBundleDisplayName</key>
    <string>DimKey</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <false/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

cp "$SRC_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> Compiling Swift sources..."
xcrun swiftc -target arm64-apple-macos14.0 -module-cache-path "$CACHE_DIR" \
    -O \
    -framework AppKit \
    -framework SwiftUI \
    -framework Foundation \
    -framework IOKit \
    -framework ServiceManagement \
    "$SRC_DIR/KeyboardEngine.swift" \
    "$SRC_DIR/BrightnessView.swift" \
    "$SRC_DIR/AppDelegate.swift" \
    "$SRC_DIR/main.swift" \
    -o "$APP_BUNDLE/Contents/MacOS/DimKey"

echo "==> Signing and verifying the app bundle..."
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    codesign --force --sign - "$APP_BUNDLE"
else
    codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp "$APP_BUNDLE"
fi
codesign --verify --strict "$APP_BUNDLE"
plutil -lint "$APP_BUNDLE/Contents/Info.plist"

if ! mkdir "$PUBLISH_LOCK"; then
    echo "Another build is publishing to $BUILD_DIR. Retry after it finishes." >&2
    exit 1
fi
publishing=true
if [[ -e "$FINAL_BUNDLE" ]]; then
    mv "$FINAL_BUNDLE" "$PREVIOUS_BUNDLE"
fi
mv "$APP_BUNDLE" "$FINAL_BUNDLE"

echo "==> Build successful! App available at: $FINAL_BUNDLE"

#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/build"
app=DimKey.app
binary="$app/Contents/MacOS/DimKey"
codesign --verify --strict "$app"
test "$(lipo -archs "$binary")" = arm64
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]]; then
    echo "Invalid bundle version: $version" >&2
    exit 1
fi

case "${1:-}" in
    --preview) archive="DimKey-$version-arm64-preview.zip" ;;
    "")
        xcrun stapler validate "$app"
        archive="DimKey-$version-arm64.zip"
        ;;
    *)
        echo "Usage: $0 [--preview]" >&2
        exit 2
        ;;
esac

staging=$(mktemp -d .dimkey-package.XXXXXXXX)
trap 'rm -rf "$staging"' EXIT
ditto -c -k --keepParent "$app" "$staging/$archive"
ditto -x -k "$staging/$archive" "$staging/unpacked"
codesign --verify --strict "$staging/unpacked/$app"
if [[ "$archive" != *-preview.zip ]]; then
    xcrun stapler validate "$staging/unpacked/$app"
fi
(
    cd "$staging"
    shasum -a 256 "$archive" > "$archive.sha256"
)
mv "$staging/$archive" "$archive"
mv "$staging/$archive.sha256" "$archive.sha256"
printf 'Created %s and %s\n' "$PWD/$archive" "$PWD/$archive.sha256"

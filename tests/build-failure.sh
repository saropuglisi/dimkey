#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
app=build/DimKey.app
binary="$app/Contents/MacOS/DimKey"
codesign --verify --strict "$app"
original=$(shasum -a 256 "$binary")

tools=$(mktemp -d)
trap 'rm -rf "$tools"' EXIT
cat > "$tools/xcrun" <<'SHIM'
#!/bin/bash
if [[ "$1" == swiftc ]]; then
    exit 42
fi
exec /usr/bin/xcrun "$@"
SHIM
chmod +x "$tools/xcrun"

status=0
PATH="$tools:$PATH" ./build.sh || status=$?
if [[ "$status" -ne 42 ]]; then
    echo "Expected simulated compiler failure (42), got $status." >&2
    exit 1
fi

test "$original" = "$(shasum -a 256 "$binary")"
codesign --verify --strict "$app"
test -z "$(find build -maxdepth 1 -name '.dimkey-*' -print)"

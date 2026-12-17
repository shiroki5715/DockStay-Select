#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
APP_DIR="$BUILD_DIR/DockStay Select.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
MODULE_CACHE_DIR="$BUILD_DIR/module-cache"

SIGNING_IDENTITY="${DOCKSTAY_SIGNING_IDENTITY:-DockStay Local Signing}"
if [[ "$SIGNING_IDENTITY" == "-" || -z "$SIGNING_IDENTITY" ]]; then
    echo "error: a persistent code-signing identity is required; see README.md" >&2
    exit 1
fi

shopt -s nullglob
SOURCES=("$PROJECT_DIR"/Sources/*.swift)
if (( ${#SOURCES[@]} == 0 )); then
    echo "error: no Swift sources found in $PROJECT_DIR/Sources" >&2
    exit 1
fi

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$ICONSET_DIR" "$MODULE_CACHE_DIR"

cp "$PROJECT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
for size in 16 32 128 256 512; do
    /usr/bin/sips -z "$size" "$size" "$PROJECT_DIR/Resources/AppIcon.png" \
        --out "$ICONSET_DIR/icon_${size}x${size}.png" >/dev/null
    /usr/bin/sips -z "$((size * 2))" "$((size * 2))" "$PROJECT_DIR/Resources/AppIcon.png" \
        --out "$ICONSET_DIR/icon_${size}x${size}@2x.png" >/dev/null
done
/usr/bin/iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
/usr/bin/sips -z 40 40 "$PROJECT_DIR/Resources/AppIcon.png" \
    --out "$RESOURCES_DIR/MenuIcon.png" >/dev/null

ARCH="$(uname -m)"
xcrun swiftc \
    -target "${ARCH}-apple-macosx13.0" \
    -O \
    -module-name DockStaySelect \
    -module-cache-path "$MODULE_CACHE_DIR" \
    -framework AppKit \
    -framework ServiceManagement \
    -o "$MACOS_DIR/DockStaySelect" \
    "${SOURCES[@]}"

/usr/bin/codesign --force --sign "$SIGNING_IDENTITY" --timestamp=none "$APP_DIR"

/usr/bin/codesign --verify --deep --strict "$APP_DIR"

echo "$APP_DIR"

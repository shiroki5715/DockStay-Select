#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
APP_DIR="$BUILD_DIR/DockStay Select.app"

if [[ "$(uname -m)" != arm64 ]]; then
    echo "error: test distribution currently supports Apple Silicon builds only" >&2
    exit 1
fi

"$SCRIPT_DIR/build.sh"
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_DIR/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_DIR/Contents/Info.plist")
ARCH=$(/usr/bin/lipo -archs "$APP_DIR/Contents/MacOS/DockStaySelect")
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
OUTPUT="$BUILD_DIR/DockStaySelect-${VERSION}-${BUILD}-${ARCH}-test-${STAMP}.dmg"
STAGING=$(mktemp -d "$BUILD_DIR/package.XXXXXX")
trap 'rm -rf "$STAGING"' EXIT

/usr/bin/ditto "$APP_DIR" "$STAGING/DockStay Select.app"
ln -s /Applications "$STAGING/Applications"
cp "$PROJECT_DIR/docs/TESTING.txt" "$STAGING/はじめに.txt"
{
    echo "DockStay Select $VERSION (build $BUILD)"
    echo "Architecture: $ARCH"
    echo "Packaged at (UTC): $STAMP"
    echo "Self-signed test build; not notarized by Apple."
} > "$STAGING/Build.txt"
/usr/bin/codesign --verify --deep --strict "$STAGING/DockStay Select.app"
/usr/bin/hdiutil create -volname "DockStay Select Test" -srcfolder "$STAGING" -format UDZO "$OUTPUT"
/usr/bin/hdiutil verify "$OUTPUT"
echo "Test distribution: $OUTPUT"

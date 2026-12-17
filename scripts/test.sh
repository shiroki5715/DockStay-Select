#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/.build"
MODULE_CACHE_DIR="$BUILD_DIR/module-cache"

mkdir -p "$MODULE_CACHE_DIR"

ARCH="$(uname -m)"
for suite in Geometry Recovery; do
    TEST_EXECUTABLE="$BUILD_DIR/${suite}Tests"
    xcrun swiftc \
        -target "${ARCH}-apple-macosx13.0" \
        -parse-as-library \
        -module-cache-path "$MODULE_CACHE_DIR" \
        "$PROJECT_DIR/Sources/Geometry.swift" \
        "$PROJECT_DIR/Sources/RecoveryState.swift" \
        "$PROJECT_DIR/Tests/TestSupport.swift" \
        "$PROJECT_DIR/Tests/${suite}Tests.swift" \
        -o "$TEST_EXECUTABLE"

    "$TEST_EXECUTABLE"
done

xcrun swiftc -parse-as-library -target "${ARCH}-apple-macosx13.0" \
    -module-cache-path "$MODULE_CACHE_DIR" \
    "$PROJECT_DIR/Sources/SettingsWindow.swift" \
    "$PROJECT_DIR/Tests/TestSupport.swift" "$PROJECT_DIR/Tests/SettingsTests.swift" \
    -o "$BUILD_DIR/SettingsTests"
"$BUILD_DIR/SettingsTests"

#!/bin/bash
set -e

APP_NAME="SunTimes"
BUILD_DIR="build"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

cd "$SCRIPT_DIR"

# Clean previous build
rm -rf "$BUILD_DIR"

# Create .app bundle structure
mkdir -p "$BUILD_DIR/$APP_NAME.app/Contents/MacOS"
mkdir -p "$BUILD_DIR/$APP_NAME.app/Contents/Resources"

# Compile
echo "Kompilerer $APP_NAME..."
swiftc -o "$BUILD_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME" \
    -framework AppKit \
    -framework SwiftUI \
    -framework CoreLocation \
    -target arm64-apple-macosx14.0 \
    SunTimes.swift

# Copy Info.plist
cp Info.plist "$BUILD_DIR/$APP_NAME.app/Contents/"

echo "Bygget: $BUILD_DIR/$APP_NAME.app"
echo "Kør med: open $BUILD_DIR/$APP_NAME.app"

#!/bin/bash
# Build and package JarvisOS for distribution
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
BUILD_DIR="$PROJECT_DIR/build"

echo "Building JarvisOS..."

# Build release binary
cd "$PROJECT_DIR"
swift build -c release

# Create app bundle structure
APP_BUNDLE="$BUILD_DIR/JarvisOS.app"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources/Backend"

# Copy binary
cp ".build/release/JarvisOS" "$APP_BUNDLE/Contents/MacOS/"

# Copy backend
rsync -a --exclude '.venv' --exclude '__pycache__' --exclude '*.pyc' \
    Backend/ "$APP_BUNDLE/Contents/Resources/Backend/"

# Copy Info.plist if exists
if [ -f "Sources/JarvisOS/Resources/Info.plist" ]; then
    cp "Sources/JarvisOS/Resources/Info.plist" "$APP_BUNDLE/Contents/"
fi

echo "✅ App bundle created at: $APP_BUNDLE"
echo "To run: open $APP_BUNDLE"

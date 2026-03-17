#!/bin/bash
# Code signing and notarization prep for JarvisOS
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
APP_BUNDLE="$PROJECT_DIR/build/JarvisOS.app"
IDENTITY="${CODESIGN_IDENTITY:-Developer ID Application}"
ENTITLEMENTS="$PROJECT_DIR/Sources/JarvisOS/JarvisOS.entitlements"

if [ ! -d "$APP_BUNDLE" ]; then
    echo "❌ App bundle not found. Run 'make bundle' first."
    exit 1
fi

echo "Signing JarvisOS.app with identity: $IDENTITY"

# Sign embedded frameworks first (Sparkle)
if [ -d "$APP_BUNDLE/Contents/Frameworks" ]; then
    codesign --force --options runtime --sign "$IDENTITY" \
        "$APP_BUNDLE/Contents/Frameworks/"*.framework
fi

# Sign the main binary
codesign --force --options runtime --sign "$IDENTITY" \
    --entitlements "$ENTITLEMENTS" \
    "$APP_BUNDLE"

echo "Verifying signature..."
codesign --verify --deep --strict "$APP_BUNDLE"

echo "✅ Code signing complete."
echo ""
echo "To notarize, run:"
echo "  xcrun notarytool submit build/JarvisOS.app --apple-id \$APPLE_ID --team-id \$TEAM_ID --password \$APP_PASSWORD --wait"

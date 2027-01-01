#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC_DIR="$ROOT/Sources/EarPodsVoice"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/EarPodsVoice.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"
DIST_DIR="$ROOT/dist"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR" "$DIST_DIR"

ARCH="$(uname -m)"
echo "Compiling EarPodsVoice ($ARCH, macOS 13.0+)..."
swiftc -O \
  -target "${ARCH}-apple-macos13.0" \
  -framework AppKit \
  -framework IOKit \
  -framework CoreGraphics \
  -framework ApplicationServices \
  -framework MediaPlayer \
  "$SRC_DIR/Config.swift" \
  "$SRC_DIR/EventInjector.swift" \
  "$SRC_DIR/HeadsetController.swift" \
  "$SRC_DIR/MenuBarApp.swift" \
  "$SRC_DIR/main.swift" \
  -o "$MACOS_DIR/EarPodsVoice"

chmod +x "$MACOS_DIR/EarPodsVoice"
cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"

if [ -f "$ROOT/Resources/MenuBarIcon@2x.png" ]; then
  cp "$ROOT/Resources/MenuBarIcon@2x.png" "$RES_DIR/MenuBarIcon@2x.png"
fi

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"
elif [ -f "$ROOT/Resources/AppIcon.png" ]; then
  ICONSET_DIR="$BUILD_DIR/AppIcon.iconset"
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"
  for sz in 16 32 128 256 512; do
    sips -z $sz $sz "$ROOT/Resources/AppIcon.png" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
    sz2=$((sz * 2))
    sips -z $sz2 $sz2 "$ROOT/Resources/AppIcon.png" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET_DIR" -o "$RES_DIR/AppIcon.icns"
  rm -rf "$ICONSET_DIR"
fi

# Strip any quarantine / extended attributes before signing
xattr -cr "$APP_BUNDLE" 2>/dev/null || true

# Ad-hoc sign so macOS TCC tracks the bundle cleanly on local builds
codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true

ZIP_PATH="$DIST_DIR/EarPodsVoice-macOS.zip"
rm -f "$ZIP_PATH"
(cd "$BUILD_DIR" && ditto -c -k --sequesterRsrc --keepParent "EarPodsVoice.app" "$ZIP_PATH")

echo "Built app: $APP_BUNDLE"
echo "Built zip: $ZIP_PATH"

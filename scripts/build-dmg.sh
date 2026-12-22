#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Cue"
VERSION="${1:-0.3.0}"
BUNDLE_ID="com.cue.promptlauncher"
APP_DIR="$ROOT_DIR/build/${APP_NAME}.app"
DMG_STAGING="$ROOT_DIR/build/dmg-staging"
DMG_OUT="$ROOT_DIR/build/${APP_NAME}-macOS.dmg"
DMG_VERSIONED="$ROOT_DIR/build/${APP_NAME}-${VERSION}-macOS-Universal.dmg"

cd "$ROOT_DIR"

echo "==> Building arm64 + x86_64 release binaries..."
swift build -c release --triple arm64-apple-macosx14.0
ARM_BIN="$(swift build -c release --triple arm64-apple-macosx14.0 --show-bin-path)/${APP_NAME}"

UNIVERSAL=false
if swift build -c release --triple x86_64-apple-macosx14.0; then
  X64_BIN="$(swift build -c release --triple x86_64-apple-macosx14.0 --show-bin-path)/${APP_NAME}"
  if [[ -f "$ARM_BIN" && -f "$X64_BIN" ]]; then
    UNIVERSAL=true
  fi
fi

# Assemble standard Cue.app bundle via existing script structure
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

if [[ "$UNIVERSAL" == true ]]; then
  echo "==> Creating Universal binary (arm64 + x86_64)..."
  lipo -create "$ARM_BIN" "$X64_BIN" -output "$MACOS_DIR/$APP_NAME"
else
  echo "==> Using arm64 binary..."
  cp "$ARM_BIN" "$MACOS_DIR/$APP_NAME"
  DMG_VERSIONED="$ROOT_DIR/build/${APP_NAME}-${VERSION}-macOS-arm64.dmg"
fi
chmod +x "$MACOS_DIR/$APP_NAME"

# Build AppIcon.icns from assets/icon-source.png
ICON_SOURCE="$ROOT_DIR/assets/icon-source.png"
ICONSET_DIR="$ROOT_DIR/build/AppIcon.iconset"
ICON_PREVIEW="$ROOT_DIR/build/AppIcon-preview.png"
rm -rf "$ICONSET_DIR"
swift "$ROOT_DIR/scripts/generate-icon.swift" "$ICON_SOURCE" "$ICONSET_DIR" "$ICON_PREVIEW"
iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing ${APP_NAME}.app..."
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_DIR"
lipo -info "$MACOS_DIR/$APP_NAME"

echo "==> Creating DMG installer..."
rm -rf "$DMG_STAGING" "$DMG_OUT" "$DMG_VERSIONED"
mkdir -p "$DMG_STAGING"
cp -R "$APP_DIR" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"

hdiutil create \
  -volname "${APP_NAME}" \
  -srcfolder "$DMG_STAGING" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_OUT"

cp "$DMG_OUT" "$DMG_VERSIONED"
rm -rf "$DMG_STAGING"

echo "==> Verifying DMG..."
hdiutil verify "$DMG_OUT"
ls -lh "$DMG_OUT" "$DMG_VERSIONED"

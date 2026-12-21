#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-1.0.0}"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/GeminiComposerHUD.app"
ICON_TMP="$DIST_DIR/.icon_build"

cd "$ROOT_DIR"

echo "[1/6] Building release Swift binary (attempting macOS Universal arm64 + x86_64)..."
ARCH_TAG="macos-universal"
if swift build -c release --arch arm64 --arch x86_64 2>/dev/null; then
  BIN_PATH="$ROOT_DIR/.build/apple/Products/Release/GeminiComposerHUD"
  if [[ ! -x "$BIN_PATH" ]]; then
    BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/GeminiComposerHUD"
  fi
else
  echo "  -> Falling back to host-architecture release build..."
  swift build -c release
  BIN_PATH="$ROOT_DIR/.build/release/GeminiComposerHUD"
  ARCH_TAG="macos-$(uname -m)"
fi

if [[ ! -x "$BIN_PATH" ]]; then
  echo "ERROR: Built binary not found at $BIN_PATH" >&2
  exit 1
fi
echo "  -> Binary ready: $BIN_PATH ($(file -b "$BIN_PATH"))"

echo "[2/6] Generating bespoke AppIcon.icns..."
rm -rf "$ICON_TMP"
mkdir -p "$ICON_TMP/AppIcon.iconset" "$ROOT_DIR/docs/images"
"$BIN_PATH" --render-icon "$ICON_TMP/icon-1024.png"
cp "$ICON_TMP/icon-1024.png" "$ROOT_DIR/docs/images/app-icon.png"

for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$ICON_TMP/icon-1024.png" --out "$ICON_TMP/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
  dbl=$((sz * 2))
  sips -z $dbl $dbl "$ICON_TMP/icon-1024.png" --out "$ICON_TMP/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICON_TMP/AppIcon.iconset" -o "$ICON_TMP/AppIcon.icns"

echo "[3/6] Packaging $APP_DIR with bundled official quota plugin..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/GeminiComposerHUD"
chmod +x "$APP_DIR/Contents/MacOS/GeminiComposerHUD"
cp "$ICON_TMP/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
rsync -a "$ROOT_DIR/plugin/" "$APP_DIR/Contents/Resources/plugin/"

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleLocalizations</key>
  <array>
    <string>en</string>
    <string>zh-Hans</string>
    <string>zh-Hant</string>
    <string>ja</string>
    <string>ko</string>
  </array>
  <key>CFBundleExecutable</key>
  <string>GeminiComposerHUD</string>
  <key>CFBundleIdentifier</key>
  <string>io.github.moyuziya.gemini-composer-hud</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>GeminiComposerHUD</string>
  <key>CFBundleDisplayName</key>
  <string>Gemini Composer HUD</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 moyuziya. MIT License.</string>
</dict>
</plist>
EOF

echo "[4/6] Ad-hoc signing $APP_DIR ..."
codesign --force --deep --sign - "$APP_DIR"

echo "[5/6] Building ZIP & drag-to-Applications DMG..."
ZIP_NAME="GeminiComposerHUD-v${VERSION}-${ARCH_TAG}.zip"
DMG_NAME="GeminiComposerHUD-v${VERSION}-${ARCH_TAG}.dmg"
rm -f "$DIST_DIR/$ZIP_NAME" "$DIST_DIR/$DMG_NAME" "$DIST_DIR/SHA256SUMS.txt"

(cd "$DIST_DIR" && ditto -c -k --sequesterRsrc --keepParent "GeminiComposerHUD.app" "$ZIP_NAME")

DMG_STAGE="$DIST_DIR/.dmg_stage"
rm -rf "$DMG_STAGE"
mkdir -p "$DMG_STAGE"
cp -R "$APP_DIR" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "Gemini Composer HUD v${VERSION}" \
  -srcfolder "$DMG_STAGE" \
  -ov -format UDZO \
  "$DIST_DIR/$DMG_NAME" >/dev/null
rm -rf "$DMG_STAGE" "$ICON_TMP"

echo "[6/6] Computing SHA256SUMS.txt..."
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

echo "Release artifacts ready:"
ls -lh "$DIST_DIR/$DMG_NAME" "$DIST_DIR/$ZIP_NAME" "$DIST_DIR/SHA256SUMS.txt"
cat "$DIST_DIR/SHA256SUMS.txt"

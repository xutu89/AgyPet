#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
RELEASE_DIR="$ROOT_DIR/release"
RESOURCES_DIR="$ROOT_DIR/Resources"
APP_NAME="反重力桌宠"
APP_VERSION="1.0.3"
BUILD_NUMBER="4"
APP_BUNDLE="$RELEASE_DIR/${APP_NAME}.app"
DMG_PATH="$RELEASE_DIR/AgyPet-v${APP_VERSION}-macOS-arm64.dmg"
SDK_PATH="$(xcrun --show-sdk-path)"

mkdir -p "$BUILD_DIR" "$RELEASE_DIR"
rm -rf "$APP_BUNDLE" "$DMG_PATH"

echo "1) Running AntigravityMonitor SQLite tests..."
swiftc -O -target arm64-apple-macosx14.0 -sdk "$SDK_PATH" -lsqlite3 \
  "$ROOT_DIR"/Sources/Core/*.swift \
  "$ROOT_DIR/Sources/App/HourlyBotCatalog.swift" \
  "$ROOT_DIR/Tests/main.swift" \
  -o "$BUILD_DIR/run_tests"
"$BUILD_DIR/run_tests"

echo "2) Generating .icns icon..."
swiftc -O -target arm64-apple-macosx14.0 -sdk "$SDK_PATH" \
  "$ROOT_DIR/scripts/generate_icon.swift" \
  -o "$BUILD_DIR/generate_icon"
"$BUILD_DIR/generate_icon" "$BUILD_DIR/icon_1024.png" "$RESOURCES_DIR/hourly_bots/bot_09.png"

ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  s2=$((s * 2))
  sips -z "$s2" "$s2" "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUILD_DIR/AppIcon.icns"

echo "3) Compiling AgyPet arm64 binary..."
swiftc -O -target arm64-apple-macosx14.0 -sdk "$SDK_PATH" -lsqlite3 \
  -parse-as-library \
  "$ROOT_DIR"/Sources/Core/*.swift \
  "$ROOT_DIR"/Sources/App/*.swift \
  -o "$BUILD_DIR/AgyPet"

echo "4) Assembling ${APP_NAME}.app bundle..."
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BUILD_DIR/AgyPet" "$APP_BUNDLE/Contents/MacOS/AgyPet"
chmod +x "$APP_BUNDLE/Contents/MacOS/AgyPet"
cp "$BUILD_DIR/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
cp "$RESOURCES_DIR/pet_idle.png" "$APP_BUNDLE/Contents/Resources/pet_idle.png"
cp "$RESOURCES_DIR/pet_alert.png" "$APP_BUNDLE/Contents/Resources/pet_alert.png"
if [ -d "$RESOURCES_DIR/hourly_bots" ]; then
  mkdir -p "$APP_BUNDLE/Contents/Resources/hourly_bots"
  cp "$RESOURCES_DIR/hourly_bots"/*.png "$APP_BUNDLE/Contents/Resources/hourly_bots/"
fi
printf "APPL????" > "$APP_BUNDLE/Contents/PkgInfo"

cat > "$APP_BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>反重力桌宠</string>
    <key>CFBundleDisplayName</key>
    <string>反重力桌宠</string>
    <key>CFBundleIdentifier</key>
    <string>com.agypet.macos</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>AgyPet</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
</dict>
</plist>
PLIST

echo "5) Ad-hoc signing & verifying..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "6) Creating DMG..."
DMG_STAGE="$BUILD_DIR/dmg_stage"
rm -rf "$DMG_STAGE"
mkdir -p "$DMG_STAGE"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "反重力桌宠 AgyPet" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH" >/dev/null
rm -rf "$DMG_STAGE"

echo "7) Audit:"
file "$APP_BUNDLE/Contents/MacOS/AgyPet"
du -sh "$APP_BUNDLE"
ls -lh "$DMG_PATH"
rm -rf "$APP_BUNDLE"
echo "=== DONE (removed loose .app copy to avoid duplicate Spotlight entries) ==="

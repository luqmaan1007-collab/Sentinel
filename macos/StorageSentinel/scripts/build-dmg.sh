#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
DIST="$ROOT/dist"
APP_NAME="Storage Sentinel"
APP="$DIST/$APP_NAME.app"
DMG="$DIST/StorageSentinel.dmg"
SOURCE="$ROOT/macos/StorageSentinel/Sources/StorageSentinel/main.swift"
command -v xcrun >/dev/null || { echo "Xcode Command Line Tools are required." >&2; exit 1; }
rm -rf "$APP" "$DMG"
mkdir -p "$DIST" "$APP/Contents/MacOS"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
swiftc -O -parse-as-library -target arm64-apple-macos13.0 -sdk "$SDK" \
  -framework SwiftUI -framework AppKit -framework Foundation -framework UniformTypeIdentifiers \
  "$SOURCE" -o "$APP/Contents/MacOS/StorageSentinel"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>StorageSentinel</string>
<key>CFBundleIdentifier</key><string>com.sentinel.macos.storage</string>
<key>CFBundleName</key><string>Storage Sentinel</string>
<key>CFBundleDisplayName</key><string>Storage Sentinel</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
</dict></plist>
PLIST
/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" >/dev/null
test "$(lipo -archs "$APP/Contents/MacOS/StorageSentinel")" = "arm64"
/usr/bin/codesign --force --deep --sign - "$APP"
/usr/bin/codesign --verify --deep --strict "$APP"
hdiutil create -volname "$APP_NAME" -srcfolder "$APP" -ov -format UDZO "$DMG"
test -s "$DMG"
hdiutil verify "$DMG"
echo "Verified Apple Silicon DMG: $DMG"

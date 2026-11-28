#!/bin/bash
# Buduje FilipBox.app (podwójne kliknięcie, Dock, Launchpad).
set -e
cd "$(dirname "$0")"
swift build -c release
APP="FilipBox.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/FilipBox" "$APP/Contents/MacOS/FilipBox"
# Ikona: pikselowa kula ziemska generowana przez samą grę.
ICONSET="$(mktemp -d)/FilipBox.iconset"
"$APP/Contents/MacOS/FilipBox" --export-iconset "$ICONSET"
iconutil -c icns -o "$APP/Contents/Resources/FilipBox.icns" "$ICONSET"
rm -rf "$(dirname "$ICONSET")"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>FilipBox</string>
  <key>CFBundleDisplayName</key><string>FilipBox</string>
  <key>CFBundleIdentifier</key><string>in.dabrowski.filipbox</string>
  <key>CFBundleExecutable</key><string>FilipBox</string>
  <key>CFBundleIconFile</key><string>FilipBox</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Filip · https://dabrowski.in</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Gotowe: $(pwd)/$APP"

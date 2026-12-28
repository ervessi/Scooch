#!/bin/zsh
# Builds WindowKeys.app next to this script.
set -e
cd "${0:A:h}"
APP=build/WindowKeys.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 main.swift Shortcuts.swift Mover.swift Pictures.swift AddShape.swift App.swift -o "$APP/Contents/MacOS/WindowKeys"
cp layouts.txt AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.windowkeys</string>
<key>CFBundleName</key><string>WindowKeys</string>
<key>CFBundleExecutable</key><string>WindowKeys</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
# The hardened runtime stops other programs loading code into the app to use its Accessibility access.
codesign --force --options runtime --sign - "$APP"
echo "Built $PWD/$APP"

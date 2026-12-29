#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/build/RemarkCat.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.productreviewer</string>
<key>CFBundleName</key><string>RemarkCat</string>
<key>CFBundleExecutable</key><string>ProductReviewer</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSAppleEventsUsageDescription</key><string>Send your review PDF through Mail when you press Send.</string>
<key>NSMicrophoneUsageDescription</key><string>Record your spoken review when you start a recording.</string>
</dict></plist>
PLIST
xcrun swiftc -target "$(uname -m)-apple-macosx15.0" -parse-as-library src/ProductReviewer.swift src/ReviewExport.swift src/ReviewMenu.swift src/ReviewEditor.swift src/ReviewSegments.swift src/ScreenshotAnnotation.swift src/ReviewNaming.swift src/AgentMessage.swift -o "$app/Contents/MacOS/ProductReviewer"
/usr/bin/osacompile -o "$app/Contents/Resources/SendAgentMail.scpt" src/SendAgentMail.applescript
xcrun swift src/AppIcon.swift "$PWD/build/AppIcon.iconset"
iconutil -c icns "$PWD/build/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify "$app"
printf '%s\n' "$app"

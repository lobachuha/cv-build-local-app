#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
APP="$PWD/build/CV Studio.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$PWD/build/module-cache"
xcrun swiftc -parse-as-library -O -module-cache-path "$PWD/build/module-cache" Sources/CVBuilder.swift -o "$APP/Contents/MacOS/CV Studio" -framework SwiftUI -framework AppKit -framework WebKit
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Examples/example-cv.json "$APP/Contents/Resources/example-cv.json"
cp Examples/example-cv-ru.json "$APP/Contents/Resources/example-cv-ru.json"
codesign --force --deep --sign - "$APP" >/dev/null
printf 'Built: %s\n' "$APP"

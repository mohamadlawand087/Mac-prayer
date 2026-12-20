#!/bin/bash
# Builds build/PrayerBar.app. Pass "run" to launch it afterwards.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/PrayerBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/PrayerBar" "$APP/Contents/MacOS/PrayerBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

echo "Built $APP"
if [[ "${1:-}" == "run" ]]; then open "$APP"; fi

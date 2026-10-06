#!/bin/zsh
# Captures raw App Store screenshots from the simulator (Debug build, `-screenshot <scene>` launch argument).
# Output: appstore/screenshots/raw/<scene>.png at 1320×2868 (iPhone 17 Pro Max, the 6.9" size).
# Then run: swift scripts/render-screenshots.swift
set -euo pipefail
cd "$(dirname "$0")/.."

DEVICE_NAME="${DEVICE_NAME:-iPhone 17 Pro Max}"
BUNDLE=au.kranz.wtfu
OUT=appstore/screenshots/raw
SCENES=(alarms editor codes settings scan escape morning)
(( $# )) && SCENES=("$@")

UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
for runtime, devices in json.load(sys.stdin)['devices'].items():
    for d in devices:
        if d['name'] == '$DEVICE_NAME': print(d['udid']); sys.exit()")
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl ui "$UDID" appearance dark
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --operatorName "" --batteryState discharging --batteryLevel 100

DERIVED=build/screenshots
xcodebuild -project WTFU.xcodeproj -scheme WTFU -configuration Debug -sdk iphonesimulator \
  -destination "id=$UDID" -derivedDataPath "$DERIVED" build -quiet
xcrun simctl install "$UDID" "$DERIVED/Build/Products/Debug-iphonesimulator/WTFU.app"
xcrun simctl privacy "$UDID" grant all "$BUNDLE" 2>/dev/null || true

mkdir -p "$OUT"
for scene in $SCENES; do
  xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$UDID" "$BUNDLE" -screenshot "$scene" >/dev/null
  sleep "${SETTLE:-4}"
  xcrun simctl io "$UDID" screenshot --type=png "$OUT/$scene.png" >/dev/null
  echo "captured $scene"
done
xcrun simctl terminate "$UDID" "$BUNDLE" 2>/dev/null || true

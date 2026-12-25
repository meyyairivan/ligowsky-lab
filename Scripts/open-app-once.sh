#!/bin/bash
# Boots a simulator and opens the app once on it, before the screen tests of CI.
#   Scripts/open-app-once.sh <simulator id>
# The first start of the app on a freshly booted simulator took longer than the 60 s XCTest allows on a slow runner,
# and the first test failed with "Timed out while launching application". Only the build can fail this script: when the
# app does not open here, the tests say so themselves.
set -euo pipefail
cd "$(dirname "$0")/.."
sim=${1:?simulator id}

xcrun simctl bootstatus "$sim" -b >/dev/null || echo "the simulator did not report that it is ready"
xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination "platform=iOS Simulator,id=$sim" \
  CODE_SIGNING_ALLOWED=NO -quiet build
app=$(xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination "platform=iOS Simulator,id=$sim" \
  -showBuildSettings 2>/dev/null | awk -F' = ' '$1 ~ /^ *CODESIGNING_FOLDER_PATH$/ { print $2; exit }')
id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
if xcrun simctl install "$sim" "$app" && xcrun simctl launch "$sim" "$id" -demo; then
  sleep 10          # let the first screen finish drawing
  xcrun simctl terminate "$sim" "$id" || true
else
  echo "the app did not open; the tests will tell"
fi

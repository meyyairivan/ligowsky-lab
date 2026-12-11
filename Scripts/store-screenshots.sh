#!/bin/bash
# The App Store screenshots: six screens in store order, on the 6.9-inch iPhone (1320 x 2868) and the 13-inch iPad
# (2064 x 2752), light mode, demo data (docs/app-store.md "Screenshots", Store Content Guide 3.4).
# Usage: Scripts/store-screenshots.sh [output folder]      (default build/store/screenshots)
# Makes "<out>/03 Screenshots iPhone/01-timer.png ..." and "<out>/04 Screenshots iPad/...", then checks every size.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="$(mkdir -p "${1:-build/store/screenshots}" && cd "${1:-build/store/screenshots}" && pwd)"
IPHONE="${STORE_IPHONE:-$(xcrun simctl list devices available | grep -oE 'iPhone [0-9]+ Pro Max' | tail -1)}"
IPAD="${STORE_IPAD:-$(xcrun simctl list devices available | grep -oE 'iPad Pro 13-inch \([^)]*\)' | tail -1)}"

run() {  # simulator-name folder width height
  local dir="$OUT/$2"
  rm -rf "$dir"; mkdir -p "$dir"
  local id; id="$(xcrun simctl list devices available | grep -F "$1 (" | grep -oE '[0-9A-F-]{36}' | head -1)"
  xcrun simctl boot "$id" 2>/dev/null || true
  xcrun simctl bootstatus "$id" -b >/dev/null
  xcrun simctl ui "$id" appearance light
  xcrun simctl status_bar "$id" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 || true
  TEST_RUNNER_STORE_DIR="$dir" xcodebuild test -project LIGOWSKY.xcodeproj -scheme LIGOWSKY \
    -destination "platform=iOS Simulator,id=$id" -derivedDataPath build/store/dd \
    -only-testing:LIGOWSKYUITests/StoreScreenshotsUITests 2>&1 | grep -E "Test Case .*(passed|failed)|error:|\*\* TEST" || true
  local bad=0
  for f in "$dir"/*.png; do
    local w h; w="$(sips -g pixelWidth "$f" | awk '/pixelWidth/{print $2}')"; h="$(sips -g pixelHeight "$f" | awk '/pixelHeight/{print $2}')"
    if [ "$w" = "$3" ] && [ "$h" = "$4" ]; then echo "ok   $2/$(basename "$f") ${w}x${h}"; else echo "BAD  $2/$(basename "$f") ${w}x${h}, wanted $3x$4"; bad=1; fi
  done
  [ "$(ls "$dir"/*.png 2>/dev/null | wc -l | tr -d ' ')" = 6 ] || { echo "BAD  $2: not 6 pictures"; bad=1; }
  return $bad
}

fail=0
run "$IPHONE" "03 Screenshots iPhone" 1320 2868 || fail=1
run "$IPAD" "04 Screenshots iPad" 2064 2752 || fail=1
exit $fail

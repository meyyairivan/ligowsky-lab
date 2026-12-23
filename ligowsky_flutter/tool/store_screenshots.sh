#!/bin/bash
# The Google Play screenshots: six screens in store order on a phone (1080 x 1920), a 7-inch tablet (1200 x 1920)
# and a 10-inch tablet (1600 x 2560), light theme, demo data (docs/android/play-store.md, section 6).
# Usage: bash tool/store_screenshots.sh [phone|tab7|tab10 ...]      (default: all three)
# Output: <repository>/build/store/play/"04 Screenshots phone" ..., then every size is checked.
#
# Needs the Android SDK (ANDROID_SDK_ROOT, or adb on the PATH beside its SDK) and the three emulators of
# docs/android/play-store.md: ligowsky_store_phone, ligowsky_store_tab7, ligowsky_store_tab10. Each one is started
# without a window, used and shut down again. The pictures come from integration_test/store_shots_test.dart, which
# brings each screen up and prints "STORE_SHOT <name>"; this script then takes the emulator's screen.
set -uo pipefail
cd "$(dirname "$0")/../app"
OUT_ROOT="$(mkdir -p ../../build/store/play && cd ../../build/store/play && pwd)"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$(dirname "$(dirname "$(command -v adb)")")}}"
ADB="$SDK/platform-tools/adb"
PORT=5584
SERIAL="emulator-$PORT"

# </dev/null: adb must not read the test's output, which the loop below is reading
demo() { "$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo "$@" >/dev/null </dev/null; }

# A plain status bar: 9:41, full battery, full Wi-Fi, no notifications.
statusbar() {
  "$ADB" -s "$SERIAL" shell settings put global sysui_demo_allowed 1 </dev/null
  demo -e command exit    # start clean: entered twice, the bar shows two Wi-Fi signs
  demo -e command enter
  demo -e command clock -e hhmm 0941
  demo -e command notifications -e visible false
  demo -e command battery -e level 100 -e plugged false
  demo -e command network -e wifi show -e level 4 -e fully true
}

run() {  # avd folder width height
  local avd="$1" dir="$OUT_ROOT/$2"
  rm -rf "$dir"; mkdir -p "$dir"
  "$SDK/emulator/emulator" -avd "$avd" -port "$PORT" -no-snapshot -no-boot-anim -no-audio -no-window \
    -gpu swiftshader_indirect >/dev/null 2>&1 &
  "$ADB" -s "$SERIAL" wait-for-device
  until [ "$("$ADB" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do sleep 2; done
  "$ADB" -s "$SERIAL" shell cmd uimode night no >/dev/null
  sleep 8   # the system bar is not ready the moment the boot ends
  statusbar

  flutter test integration_test/store_shots_test.dart -d "$SERIAL" --dart-define=STORE_SHOTS=true 2>&1 |
    while IFS= read -r line; do
      case "$line" in
        *STORE_SHOT\ *)
          name="${line##*STORE_SHOT }"; name="${name%%[^a-z0-9-]*}"
          statusbar   # again before every picture: the bar forgets it when an app is installed and started
          sleep 1
          "$ADB" -s "$SERIAL" exec-out screencap -p >"$dir/$name.png" </dev/null ;;
        *"All tests passed"* | *"Some tests failed"* | *"[E]"* | *Error* | *"Expected:"* | *"Actual:"*) echo "     $line" ;;
      esac
    done
  "$ADB" -s "$SERIAL" emu kill >/dev/null 2>&1
  wait

  local bad=0 f w h
  for f in "$dir"/*.png; do
    [ -e "$f" ] || continue
    read -r w h < <(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print(*struct.unpack(">II", d[16:24]))' "$f")
    if [ "$w" = "$3" ] && [ "$h" = "$4" ]; then echo "ok   $2/$(basename "$f") ${w}x${h}"; else echo "BAD  $2/$(basename "$f") ${w}x${h}, wanted $3x$4"; bad=1; fi
  done
  [ "$(ls "$dir"/*.png 2>/dev/null | wc -l | tr -d ' ')" = 6 ] || { echo "BAD  $2: not 6 pictures"; bad=1; }
  return $bad
}

[ $# -gt 0 ] || set -- phone tab7 tab10
fail=0
for which in "$@"; do
  case "$which" in
    phone) run ligowsky_store_phone "04 Screenshots phone" 1080 1920 || fail=1 ;;
    tab7) run ligowsky_store_tab7 "05 Screenshots tablet 7-inch" 1200 1920 || fail=1 ;;
    tab10) run ligowsky_store_tab10 "06 Screenshots tablet 10-inch" 1600 2560 || fail=1 ;;
    *) echo "unknown set: $which (phone, tab7 or tab10)"; fail=1 ;;
  esac
done
exit $fail

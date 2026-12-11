#!/usr/bin/env bash
# The whole Android check, as CI runs it (.github/workflows/ci.yml, job flutter-android) and as anyone can run it
# locally:  bash ligowsky_flutter/tool/ci.sh        (add --no-apk to skip the debug APK)
# Stops at the first failing step.
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n==== %s\n' "$*"; }

step "flutter --version (pinned to 3.50.0 by pubspec.yaml)"
flutter --version

step "flutter pub get --enforce-lockfile"
flutter pub get --enforce-lockfile

step "dart format --set-exit-if-changed"
# lib and test only: after a build, app/build holds paths too long for the formatter to list on Windows
dart format --output=none --set-exit-if-changed app/lib app/test app/integration_test packages tool test

step "dart analyze --fatal-infos"
dart analyze --fatal-infos app packages tool test

step "flutter analyze (whole workspace)"
flutter analyze

step "design tokens: spec/tokens.json is valid and the mobile and web token files are up to date with it"
PY=""
for candidate in python3 python; do
  if "$candidate" -c "import sys" >/dev/null 2>&1; then PY="$candidate"; break; fi
done
[ -n "$PY" ] || { echo "python 3 is needed for the token generator"; exit 1; }
"$PY" ../Tools/theme/generate.py --check
"$PY" -m unittest discover -s ../Tools/theme -p "test_*.py"

step "hard-coded colours, fonts and sizes outside trap_design"
dart run tool/check_hardcoded.dart

step "concrete store and timer classes outside the files that put the app together"
dart run tool/check_interfaces.dart

step "no keystore, key.properties, private key or password-like line in the repository (gate A8 row 8)"
dart run tool/check_secrets.dart

step "version: app/pubspec.yaml and AppInfo agree (phase A8)"
dart run tool/version.dart

step "flutter test: workspace tools"
flutter test

for package in app packages/*; do
  if [ "$package" = "packages/trap_core" ]; then
    # phase A2, gate row 6: the pure logic is tested with line coverage, 90 % or the step fails
    step "flutter test --coverage: $package"
    (cd "$package" && flutter test --coverage)
    step "line coverage of $package (minimum 90 %)"
    dart run tool/lcov_summary.dart "$package/coverage/lcov.info" 90
  elif [ "$package" = "packages/trap_data" ]; then
    # phase A3, gate row 3: the test on a backup made by the Swift app needs the owner's file. Until one is in
    # Tools/backup-fixtures that test is left out here, and this line says so; run alone, it fails.
    if ls ../Tools/backup-fixtures/*.json >/dev/null 2>&1; then
      step "flutter test: $package (with the Swift backup files of Tools/backup-fixtures, gate A3 row 3)"
      (cd "$package" && flutter test)
    else
      step "flutter test: $package (gate A3 row 3 is OPEN: no Swift backup in Tools/backup-fixtures, its test is left out)"
      (cd "$package" && flutter test --exclude-tags swift-backup)
    fi
  elif [ "$package" = "packages/trap_audio" ]; then
    # phase A4, gate rows 1 and 2: the detector regression set needs the owner's recordings. Until one is in
    # Tools/detector-fixtures the real-recording test and the runner are left out here, and this line says so; with
    # fixtures there both run and any difference fails the build. Swift times (swift-times.txt, made on the Mac) are
    # compared when they are there.
    if ls ../Tools/detector-fixtures/*.json >/dev/null 2>&1; then
      step "flutter test: $package (with the recordings of Tools/detector-fixtures, gate A4 row 1)"
      (cd "$package" && flutter test)
      step "detector regression runner: every fixture, expected times and Swift times (gate A4 rows 1 and 2)"
      (cd "$package" && dart run tool/regress.dart)
    else
      step "flutter test: $package (gate A4 rows 1 and 2 are OPEN: no fixture in Tools/detector-fixtures, its test and the runner are left out)"
      (cd "$package" && flutter test --exclude-tags fixtures)
    fi
  elif [ -d "$package/test" ]; then
    step "flutter test: $package"
    (cd "$package" && flutter test)
  else
    step "flutter test: $package (empty until its phase, no tests yet)"
  fi
done

if [ "${1:-}" != "--no-apk" ]; then
  step "flutter build apk --debug"
  (cd app && flutter build apk --debug)
  ls -l app/build/app/outputs/flutter-apk/app-debug.apk
fi

step "all steps passed"

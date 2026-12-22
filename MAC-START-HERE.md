# LIGOWSKY: start here on the MacBook

*Rewritten 29 November 2026 on Windows, after the project moved to the new repository
`https://github.com/meyyairivan/ligowsky-lab` and was renamed to LIGOWSKY. This file is the order of work for every Mac
session from now on. Claude: read it first, find the first session in section 4 whose status is not "done", do that
session, then update its status line here and in the files it names.*

## 1. Where the project stands (29 Nov 2026)

| App | State |
|---|---|
| **iOS (Swift)**, `LIGOWSKY.xcodeproj` + `Packages/` | Builds and passes every suite on this MacBook's Xcode 27.2 (Sessions 1–4, 29 Nov). Since Session 4 it opens on Home with an optional profile and Erase all data (P1), has "What's new" (P2) and Premium with StoreKit 2 (P3, `Packages/TrapStore`); the App Store Connect products and a sandbox purchase are still to do. Never run on an iPhone. |
| **Android (Flutter)**, `ligowsky_flutter/` | Phases A1–A8 built on Windows, plus P1 (no sign-in), P2 ("What's new"), P3 (Premium with Google Play). `bash tool/ci.sh` passes on Windows. 47 of 124 gate rows pass (every row of A1 and A2 passes after GitHub CI, 29 Nov; both wait for the owner's sign-off; A0 row 2 on the owner's vivo with the external microphone, 1 Dec); the rest need the phone + External microphone, the range recordings or the Mac (`docs/android/progress.md`). First run on a real phone 1 Dec (vivo V2338, test-signed); no release key yet. |
| **Desktop (Windows)** | Removed on 8 Dec 2026 (ADR-027). No Windows PC is needed. |
| **Releases** | Neither store has anything. Version 1 of iOS was local-only by decision (16 Nov); the first store release is "release 2" (`docs/release-2/`, `store-phase-plans.md`, `release-readiness.md`). |

## 2. One-time setup on the Mac (the owner)

1. **Xcode 27.2** is installed, but not in `/Applications`. Find it with `mdfind "kMDItemCFBundleIdentifier == com.apple.dt.Xcode"`
   and use that path wherever a doc says `/Applications/Xcode.app`. Then:
   ```bash
   sudo xcode-select -s <path to Xcode.app>/Contents/Developer
   sudo xcodebuild -license accept
   xcodebuild -runFirstLaunch
   xcodebuild -downloadPlatform iOS
   ```
2. Install Homebrew tools: `brew install node gh python git`. If only `python3` exists afterwards, change `python` to
   `python3` in the two hook commands in `.claude/settings.json` (the My Prompts hooks).
3. Install **Flutter 3.50.0** and **Android Studio** (Android SDK, an emulator), as in `docs/mac-setup.md`. *(29 Nov: Flutter 3.50.0, Temurin JDK 17 and the Android SDK with NDK are installed in `~/development` and on the PATH in `~/.zshrc`; Android Studio and an emulator are not.)*
4. In Xcode: **Settings → Intelligence → Model Context Protocol → Allow external agents to use Xcode tools** (on).
   For releases later: **Settings → Accounts**, sign in with the Apple Developer account.
5. Get the code (a fresh clone, never a copy from Windows):
   ```bash
   git clone https://github.com/meyyairivan/ligowsky-lab.git
   cd ligowsky-lab && open LIGOWSKY.xcodeproj
   ```
6. Claude's personal files (they are not in the repository; they come from the zip `claude-user-files` that was
   carried from the PC):
   - `claude-user-files/skills/*` → `~/.claude/skills/`
   - open the `ligowsky` folder in Claude Desktop (Code tab) once, then copy `claude-user-files/memory/*` into
     `~/.claude/projects/<folder Claude made for this path>/memory/`.
7. Start each session with Xcode open on the project, then paste the prompt in section 3.

## 3. The prompt for every Mac session

> Read MAC-START-HERE.md and CLAUDE.md. Do the first session in section 4 that is not done, following the files it
> names. Stop where those files say to stop (push, signing, uploads, anything that needs the iPhone, the external microphone
> receiver or me). At the end, update the session's status line in MAC-START-HERE.md and tell me what passed,
> what you fixed, what is open, what needs me, and the next session.

## 4. Sessions in order

Each session ends with local commits; **pushing to GitHub needs the owner's yes** every time.

### Session 1: the iOS baseline build (Claude, about 1 hour) — status: done 29 Nov 2026 (all 11 pipeline steps green on Xcode 27.2 with no compile fixes; two small fixes committed locally, not pushed; open items in `docs/mac-sessions/2026-11-29.md`)
Follow `MAC-AUTONOMOUS-RUN.md` (it runs `/mac-build`: preflight, golden fixtures, `swift test` per package, the app
build, simulator tests, demo screenshots, the design preview). Expect fix work from two sources: the 29 Nov rename
(never compiled) and Xcode 27.2 being newer than CI's 16.4. Includes mac-notes item 4 (the two Record number colours).
Record: `docs/mac-sessions/<date>.md`, `docs/progress.md`.

### Session 2: the Android side on the Mac (Claude, 30 minutes) — status: done 29 Nov 2026 (Flutter 3.50.0, JDK 17 and the Android SDK installed in `~/development`; `bash tool/ci.sh` passes on macOS with the same test counts as GitHub CI; A1 rows 2, 7 and A2 row 8 closed from the first green CI run, both gates 8/8 and waiting for the owner's sign-off; record `docs/mac-sessions/2026-11-29.md`)
In `ligowsky_flutter/`: `flutter pub get`, then `bash tool/ci.sh`. First proof the Flutter workspace builds on macOS.
Also check the GitHub Actions runs of `meyyairivan/ligowsky-lab` (`gh run list`): the first green `flutter-android` run
closes A1 rows 2 and 7 and A2 row 8; write it into those gate records (`docs/android/gates/A1.md`, `A2.md`).

### Session 3: the Swift half of the Android gates (Claude, 1–2 hours, no device) — status: done 29 Nov 2026 (every Swift suite passes: TrapCore 48, TrapData 9, TrapWeather 10, TrapPlatform 5, ShotTimer 18 with 2 skipped, TrapReports 8, TrapApp 41; items 6, 17, 19, 21 match the Dart side with no change; iOS exports compared, one Android defect found (Finals analysis BY TRAP card cut at the page bottom, A6 row 6); items 18 and 22 wait for the owner; record `docs/mac-sessions/2026-11-29.md`)
`docs/android/mac-notes.md` items **2, 5, 6, 9, 11, 12, 14, 15, 16, 17, 19, 20, 21**: run the Swift test suites
and the small Swift checks, and write each result beside the Dart result in the gate record the item names. Items
18 and 22 are decisions for the owner: write the question, don't change the app.

### Session 4: iOS catches up with Android, P4 (Claude, 1–2 sessions) — status: done 29 Nov 2026, code side (items 25, 26, 27 in the Swift app with their Swift twins: TrapApp 84 tests, TrapStore 6; `/mac-build` all steps green; simulator checks done except the upgrade from a signed-in build; open for the owner: App Store Connect products, the paywall's Terms of Use and Privacy Policy addresses, a sandbox purchase on the iPhone; record `docs/mac-sessions/2026-11-29.md`)
mac-notes items **25** (remove the sign-in wall, optional profile, Erase all data), **26** ("What's new") and **27**
(Premium with StoreKit 2, a `TrapStore` package and a StoreKit test file). Each item has its steps in mac-notes.
Apple rejects the app with the sign-in wall (guideline 5.1.1(v)), so 25 comes first. `swift test` and the simulator
must pass; then rerun `/mac-build`.

### Session 5: backup files between the apps (Claude, simulator) — status: done 30 Nov 2026 (A3 rows 3 and 4 pass on the Mac; no Dart change; record `docs/mac-sessions/2026-11-30.md`)
mac-notes items **7** and **8**: a backup made by the Swift app into `Tools/backup-fixtures/`, and a Dart backup
restored by Swift. Closes A3 rows 3 and 4.

### Session 6: the device day (owner + Claude) — status: partly done 1 Dec 2026 (no iPhone that day; the Android release app, test-signed, installed on the owner's vivo V2338 and used with the external microphone: "all works", A0 row 2 passes, the receiver reads `Wireless Mic Rx`; the 18 Android rows were not run row by row by the owner's decision; open: every iPhone row, items 13, 20, 22, 23, the recordings, the range round; record `docs/mac-sessions/2026-12-01.md`)
Needs the iPhone, the Android phone, the External microphone and a cable.
- iPhone: `/mac-device` (18 rows), and mac-notes items 13, 20 (receiver name), 22, 23 (backup round trip with Android).
- Android phone: `docs/android/device-checklist.md` (the phone day; adb commands there are written for Windows,
  use `adb` from the Android SDK on the Mac).
- Range recordings: `/detector-fixtures`, then mac-notes items 1 and 10 (Dart detector beside Swift within 1 ms).
- A full 25-target round on a real range with both apps (phase 5 / A5 row 7).

### Session 7: owner decisions before any store release — status: open
From `release-readiness.md` and `store-phase-plans.md`:
- Weather: Open-Meteo's free API is non-commercial only; a paid app needs their paid plan or another source.
- One version number for both apps (Swift says 8.0.0, `docs/app-store.md` says 9.0.0, Android says 1.0.0).
- What Premium unlocks (now: Analysis and its PDF) and the prices; maybe a lifetime purchase too.
- Check "Ligowsky" is free as an app name in both stores and as a trademark.
- Privacy policy and terms pages at a public address (the repository is public, so GitHub Pages can host them).
- The address and phone the EU listing will publish (Digital Services Act).

### Session 8: releases (owner + Claude) — status: not started
- **Android first** (`docs/android/release.md`): make the release key (keep it outside the project), build the
  signed APK (`Scripts/android-release.ps1` is PowerShell; on the Mac use the Gradle steps in `release.md` or
  install PowerShell 7), Play Console account and payments, subscriptions, internal test, then closed test with
  about 12 testers for 14 days (phase A9), then production.
- **iOS** (`/mac-release`, `docs/app-store.md`): Paid Applications Agreement, bank and tax, subscription group in
  App Store Connect, archive, TestFlight internal then three shooters, screenshots, privacy answers, submission
  (phase 8, P5).

### Later
- Phase 9 (operate) after the App Store release; P6 (server, optional account, web app) only when the owner decides.

## 5. Where to look

| What | File |
|---|---|
| Project rules | `CLAUDE.md` |
| iOS phases and gates | `docs/phases/README.md`, `docs/progress.md` |
| Android phases and gates | `docs/android/phases.md`, `docs/android/progress.md`, `docs/android/gates/` |
| Everything the Mac must do for Android | `docs/android/mac-notes.md` |
| The Mac build run | `MAC-AUTONOMOUS-RUN.md`, `.claude/skills/mac-build/`, `docs/mac-session.md` |
| Release plans | `release-readiness.md`, `store-phase-plans.md`, `docs/release-2/`, `docs/android/release.md`, `docs/app-store.md` |

## 6. Quick fixes

| Symptom | Fix |
|---|---|
| Preflight says `xcode-select` points at the Command Line Tools | The `xcode-select` line in section 2 with the real Xcode path |
| `cannot find "mcpbridge"` | Same `xcode-select` line |
| No iPhone simulator | `xcodebuild -downloadPlatform iOS` |
| XcodeBuildMCP times out on first use | `npx` is downloading it; retry |
| Simulator still has an old app with the earlier name | Delete it; the app is now `com.arthagnanam.ligowsky` |
| Script fails with `$'\r'` errors | The folder was copied from Windows; clone fresh |
| My Prompts hook error `python: command not found` | Change `python` to `python3` in `.claude/settings.json` |

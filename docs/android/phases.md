# LIGOWSKY LAB Android — plan by phase, with 100 % gates

Flutter + Dart app, Dart shot detector, audio capture in C (miniaudio) through `dart:ffi`, and a thin Kotlin plugin
for the three things Android only offers through its own API. One phase per chat session.

Written 20 Nov 2026. Background: `flutter-android-review.md`, `timer-route-dart-vs-cpp.md`,
`flutter-risk-verdict.md`, `android-parity-risks.md` (repo root).

## How to use this file

Start each new chat with:

> Read `docs/android/phases.md`: the sections "Fixed decisions", "Rules for every phase" and "Phase A*N*" only.
> Do Phase A*N*. Finish by filling the gate record `docs/android/gates/A*N*.md`.

The desktop phases (D0–D2, after Android) are started the same way, with "Phase D*N*", the "Desktop — after Android"
introduction and `docs/android/gates/D*N*.md`.

A session reads only its own phase section, the Swift sources that section names, and the gate records of earlier
phases if it needs a fact from them. It does not re-read the background pages.

## Fixed decisions (do not re-open in a phase chat)

| # | Decision |
|---|---|
| 1 | **Route:** all app code in Dart. The detector is one Dart file running in a background isolate. Capture is C: miniaudio plus a small ring buffer with a lost-sample counter, no detection logic. Fallback, decided only at the A0 gate: the detector moves into C++ too. |
| 2 | **Kotlin plugin, three jobs only:** write and read AAC `.m4a`; send the start beep to the built-in speaker; report raw-input support and the input device list. |
| 3 | **Scope of the timing promise:** tested phones with the USB-C External microphone. Other phones work, with the line "This phone is not tested for timing" on the audio check line. |
| 4 | **The Swift app is not touched.** `AudioDetector.swift` is the reference the Dart detector is compared against (CLAUDE.md rule 1). |
| 5 | **Same formats:** document v2 JSON, the CSV column layout, backup JSON, `.m4a` mono 128 kbit/s. An iPhone backup restores on Android and back. |
| 6 | **Same rules as iOS:** no server, no analytics, no network at launch, weather is the only call; timer stops in background; no required sign-in and an optional profile on the device (ADR-021, 26 Nov 2026, in place of ADR-018; phase P1); Olympic Trap facts fixed; range flow as in 7.0.7. |
| 7 | **Where it lives:** `ligowsky_flutter/` in this repo. Application id `com.arthagnanam.ligowsky`. minSdk 26 (to be confirmed in A0), 48 kHz. |
| 8 | **Golden fixtures are read in place** from `Packages/TrapCore/Tests/TrapCoreTests/Fixtures`; never copied, never regenerated for Dart. |
| 9 | **Android only for now.** Desktop and iOS-in-Flutter come later; nothing in these phases may block them (no Android-only code outside `trap_audio`, `trap_platform` and the Kotlin plugin). Desktop is phases D0–D2 at the end of this file, after A8 (owner, 20 Nov 2026). |

Package layout (mirrors the Swift packages):

| Flutter package | Mirrors | Contents |
|---|---|---|
| `packages/trap_core` | TrapCore | pure Dart: rules, schemes, codec, break distance, CSV, analysis, finals, validation |
| `packages/trap_design` | TrapDesign | tokens as a `ThemeExtension`, typography, components, breakpoints |
| `packages/trap_data` | TrapData | drift (SQLite): repository, summaries, `saveMany`, backup, 7.x importer, finals store |
| `packages/trap_audio` | ShotTimer | Dart detector, C capture, Kotlin plugin, recorder, file analyser, `TimerSession` |
| `packages/trap_reports` | TrapReports | scorecard, analysis and finals PDF/PNG, exporter factory |
| `packages/trap_weather` | TrapWeather | Open-Meteo client, sky/wind mapping, one-shot location |
| `packages/trap_platform` | TrapPlatform | lifecycle, power, network policy, notifications, secure storage, diagnostics |
| `app` | TrapApp | screens, models, `TimingFlow`, navigation |

## Rules for every phase

1. **A gate is 100 % or the phase is open.** Every gate row passes with its proof recorded, or the phase is not done.
   No "pass with pending", no row moved to a later phase without the owner saying so in writing in the gate record.
2. **Proof is output, not a statement.** Each row in `docs/android/gates/A<N>.md` carries the command and its result,
   a screenshot path, or the device, date and reading.
3. **Port from the Swift source named in the phase**, file by file, same names in Dart style, same tests. Read the
   Swift tests too and port them.
4. **A failing golden or regression test means the Dart is wrong**, not the fixture.
5. **Every pub.dev package is audited before it is added** (no telemetry, no network calls, maintained) and listed in
   `docs/android/packages.md` with version pinned.
6. **Design tokens only** in widgets; light and dark; text scaling to 200 %; 48 dp targets; Reduce Motion respected.
7. **Errors on screen come from the `UserFacingError` port**; expected conditions are a line of text, not a dialog.
8. Run `dart analyze` and the package's tests after every change, and report the output as it is.

## What the owner must supply

| Item | Needed by | Without it |
|---|---|---|
| USB-C External microphone and one Android phone | A0 | A0 cannot close |
| Regression recordings (9 range videos, the 18 Oct mic test) → `Tools/detector-fixtures/` (today it holds only the script and README) | A0 (2–3), A4 (all) | A4 cannot close; no timing claim on any platform |
| A Mac session to run the Swift detector over the same recordings (reference times) | A4 | A4 cannot close |
| List of 4–6 phones to test | A8 | timing promise covers only the A0 phone |
| An iPhone for the side-by-side range round and a backup file | A3, A5 | those rows stay open |
| The Windows PC with a free USB port for the External microphone, and speakers | D0 | D0 cannot close |
| A second Windows PC without developer tools | D2 | the clean-install row stays open |
| A code-signing certificate, or the owner's written acceptance of an unsigned installer | D2 | D2 cannot close |

A1, A2, A3 (except the iPhone backup row) and A6 need no hardware and can run while the recordings are collected.

## Summary

| Phase | Name | Needs | Gate in one line |
|:---:|---|---|---|
| A0 | Decision and audio proof | phone, external microphone, 2–3 recordings | Dart detector + C capture gives the Swift times, raw input confirmed, 1 h with zero lost samples → go |
| A1 | Foundation and design system | PC | CI green; debug APK runs; gallery in light and dark |
| A2 | Round logic (`trap_core`) | PC | all six fixture files pass under `dart test`; no Flutter import |
| A3 | Storage (`trap_data`) | PC, iPhone backup | repository tests green; iPhone backup restores identically; 2,000-round list first page < 50 ms |
| A4 | Timer engine (`trap_audio`) | phone, external microphone, all recordings, Mac | every fixture equals Swift; plug/unplug, call, watchdog and `.m4a` proven on the phone |
| A5 | App shell, Home, Record, Timer | phone, external microphone, range, iPhone | range-flow tests green; one real 25-target round equal to the iPhone; kill-and-resume |
| A6 | Rounds, Analysis, Schemes, Finals, exports | PC, phone | CSV byte-identical to Swift; PDF text selectable; lists paged |
| A7 | Sign-in, Settings, platform | phone | account, backup, weather, power and notification policies observed on the phone |
| A8 | Device certification and release build | phone list | 18-row checklist 100 % on every listed phone; signed release APK installed |
| A9 | Google Play (only when the owner decides) | Play account, 12 testers | closed test done; production approved |
| D0 | Desktop decision and audio proof (after A8) | Windows PC, external microphone, all recordings | WASAPI capture gives the Android times to the sample, raw input confirmed, 1 h with zero lost samples → go |
| D1 | The app on desktop | Windows PC, external microphone | every screen and feature works with mouse, keyboard and a large window; backups move both ways |
| D2 | Desktop certification and installer | Windows PC, external microphone, a second PC | signed installer works on a clean PC; fixtures within 7 ms on the release build |

Mac work (the Swift comparisons, the macOS desktop build) is last and is listed in `docs/android/mac-notes.md`.

---

## Phase A0 — Decision and audio proof

**Goal:** prove the route on real hardware before anything is built on it, and write the decision down.

**Read first:** `Packages/ShotTimer/Sources/ShotTimer/AudioDetector.swift`, `CallGate.swift`, `DetectorFixture.swift`,
`TimerSession.swift` (session setup only), `Tools/detector-fixtures/README.md`.

**Build:**
1. ADR-019 in `docs/architecture.md`: Android approved; the nine fixed decisions above; how packages are audited. Fix
   the "Android (Apple only by decision)" line in `docs/phases/README.md`. Add an Android section to `CLAUDE.md`.
2. Throwaway spike app in `ligowsky_flutter/spike/`: miniaudio capture at 48 kHz, unprocessed input preset, device
   chosen by id, ring buffer with an overrun counter, Dart isolate reading through FFI.
3. Dart port of the detector, enough to time a call and two shots; a command-line runner that feeds a WAV file.
4. Screen showing: input device name, sample rate, channel count, input preset actually granted, lost samples, level.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | ADR-019 written, README line fixed, CLAUDE.md Android section added | file diff |
| 2 | miniaudio grants the unprocessed preset and opens the external microphone by device id (or the Kotlin lines that do it are written) | screen photo + log |
| 3 | external microphone over USB-C delivers 48 kHz with no resampling; channel used is stated | log |
| 4 | Dart detector on 2–3 recordings (file input): every call-to-shot time within 1 ms of the Swift detector and within 7 ms of the expected time | runner output beside Swift output |
| 5 | Same recordings played at the phone and captured live with the external microphone: times within 7 ms of expected | table |
| 6 | One hour of capture with the screen on: lost samples = 0, isolate never more than 100 ms behind | log |
| 7 | Start beep comes from the phone speaker with the external microphone plugged in | owner's check |
| 8 | minSdk and miniaudio version fixed and recorded | gate record |
| 9 | **Go / no-go written by the owner.** If rows 4–6 fail on the Dart detector, the record says "detector moves to C++" and A4 is re-scoped before it starts | signed line |

**Not in this phase:** UI, storage, recorder, production code. The spike is deleted in A4.

---

## Phase A1 — Foundation and design system

**Goal:** an empty app that builds, a CI that guards it, and the design system ready for every later screen.

**Read first:** `docs/design-system.md`, `Packages/TrapDesign/Sources/TrapDesign/*.swift`, `.github/workflows/ci.yml`.

**Build:**
1. `ligowsky_flutter/` workspace with the eight packages (empty except `trap_design`), strict `analysis_options.yaml`,
   pinned Flutter version, `docs/android/packages.md`.
2. `trap_design`: `BW` colours (light and dark), `BWFont`, `BWMetrics`, components (`bwCard`, primary and secondary
   buttons, bottom nav, chips, fields), `Breakpoint` (phone < 600, 600–1099, ≥ 1100), `AdaptiveSplit`.
3. Gallery screen in `app` showing every token and component (the port of the TrapDesign preview).
4. CI job (Linux): `dart format --set-exit-if-changed`, `dart analyze`, `flutter test` for every package, debug APK.
5. A check script that fails on hard-coded colours, font sizes or paddings outside `trap_design`.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | `flutter analyze` reports no issues in the whole workspace | output |
| 2 | CI green on a clean checkout, including the APK build | run link or log |
| 3 | Debug APK installs and opens the gallery on an emulator or phone | screenshot |
| 4 | Every token in `BWColor.swift`, `BWMetrics.swift`, `BWTypography.swift` has a Dart twin with the same value | token test comparing a generated table |
| 5 | Gallery screenshots in light and dark at 360, 700 and 1200 dp wide, and at 200 % text | 8 screenshots |
| 6 | Contrast of text tokens ≥ 4.5:1 in both themes | test output |
| 7 | Hard-coded-value check runs in CI and passes | output |
| 8 | Every package used is in `packages.md` with its audit note | file |

**Not in this phase:** any feature screen.

---

## Phase A2 — Round logic (`trap_core`)

**Goal:** the whole of TrapCore in pure Dart, proven by the same golden files.

**Read first:** `Packages/TrapCore/Sources/TrapCore/*.swift` (19 files) and `Packages/TrapCore/Tests/`.

**Build, in this order** (each file with its tests before the next): `Shared` (`JSText.fixed`/`number`, ported line
by line — do not use `toStringAsFixed`), `Direction`, `Round`, `Schemes`, `RoundRules`, `SessionID`, `RoundSession`,
`RoundDocument`, `Validation`, `Errors`, `BreakDistance`, `CSVExport`, `ResultTiming`, `Analysis`, `AnalysisReport`,
`TrapAnalysis`, `FinalsRound`, `FinalsAnalysis`.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | All six fixture files pass, read in place: `analysis`, `break`, `norm`, `rounds`, `schemes`, `sessions` | `dart test` output |
| 2 | Every Swift test in `TrapCoreTests` has a Dart twin and it passes (count Swift tests = count Dart tests, listed) | table + output |
| 3 | `RoundSession`: phases, station-quota guard, NO TARGET, bounded undo all tested | output |
| 4 | `trap_core` imports nothing but `dart:core`, `dart:convert`, `dart:math`, `dart:typed_data` | grep output |
| 5 | CSV for the fixture rounds is byte-identical to the fixture text | test |
| 6 | Line coverage of `trap_core` ≥ 90 % | coverage report |
| 7 | `dart analyze` clean; public API documented | output |
| 8 | CI runs these tests | run log |

**Not in this phase:** storage, UI, any change to a fixture.

---

## Phase A3 — Storage (`trap_data`)

**Goal:** the local store with the same repository contract as iOS.

**Read first:** `Packages/TrapData/Sources/TrapData/*.swift` and its tests; `docs/security.md` (validation at the
boundaries).

**Build:**
1. drift schema: document payload plus indexed columns (`score`, `recorded`, `place`, date), schema version 1 with a
   migration test harness.
2. `RoundRepository` interface with in-memory and drift implementations: `fetchSummaries` (columns, filter, search,
   paging), `fetchAll`, `save`, `saveMany` (one transaction, rollback on any failure), delete.
3. Backup and restore (full-library JSON), 7.x importer, finals store. Everything entering goes through
   `Validation.sanitized` and `Validation.issues`.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Every Swift test in `TrapDataTests` has a Dart twin, run against both implementations, all pass | output |
| 2 | `saveMany` with one bad round in 50 writes nothing | test |
| 3 | A backup file made by the Swift app restores, and exporting it again gives the same rounds field for field | test with the real file |
| 4 | A backup made by Dart passes the Swift importer's validation rules (checked by the ported validator; confirmed on the Mac when available — the Mac row is listed in the record) | test |
| 5 | 2,000 rounds: first page of summaries < 50 ms on a mid-range phone, search < 100 ms | timing log with device name |
| 6 | Malformed, oversized and hostile import files are sanitised and reported, never crash | tests |
| 7 | Database file is in app-private storage; excluded from cloud backup or included — the choice is written in the record | manifest + note |
| 8 | Schema migration test from v1 to a dummy v2 passes | output |

**Not in this phase:** screens.

---

## Phase A4 — Timer engine (`trap_audio`)

**Goal:** the complete timer below the UI, equal to the Swift detector on every recording.

**Precondition:** A0 gate says "go"; all regression fixtures exist in `Tools/detector-fixtures/` with Swift reference
times.

**Read first:** all of `Packages/ShotTimer/Sources/ShotTimer/` and its tests; `docs/architecture.md` ADR-010; the A0
gate record.

**Build:**
1. Dart detector: complete port of `AudioDetector.swift` and `CallGate.swift`, logic unchanged, constants identical.
2. C capture: miniaudio, 48 kHz, unprocessed, ring buffer, overrun counter, device selection, clean stop.
3. `TimerSession` in Dart with the same events: started, inputs, route, restarted, error, first, target, reject, level,
   diag, saved. Audio configuration set once at start and never re-applied while timing.
4. `ReferenceReceiver` (external microphone recognised by device name; System default prefers it; an explicit pick always wins),
   `AudioDiagnostics.line` naming device, mode and tested/not-tested.
5. Watchdog (0.5 s stall, three restarts), audio-focus loss (phone call), plug and unplug recovery.
6. Kotlin plugin: `.m4a` encoder fed from the same channel the detector hears; `.m4a` decoder; beep to the built-in
   speaker; raw-support and device list.
7. `FileAnalyzer` ("Time a recording") and the regression runner: `dart run tool/regress.dart` over every fixture.
8. Delete the A0 spike.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Regression runner: **every** fixture, every call-to-shot time within 1 ms of Swift and within 7 ms of expected; same count of targets and rejects | runner table |
| 2 | Runner is in CI and fails the build on any difference | run log |
| 3 | Ported `ShotTimerTests` all pass | output |
| 4 | Live on the phone with the external microphone: fixtures played back, times within 7 ms of expected | table |
| 5 | Unplug the receiver while timing → state line, falls back to the phone mic; plug in → recovers; no crash, no restart of timing settings mid-target | device log |
| 6 | Incoming call while timing → timer stops cleanly, resumes on demand | device log |
| 7 | Forced stall → watchdog restarts within 1 s, at most three times, then an error state | test + device log |
| 8 | One hour timing: lost samples = 0, battery drop < 10 % | log |
| 9 | Recorded `.m4a` is mono, 48 kHz, 128 kbit/s, plays on an iPhone, and timing it with `FileAnalyzer` gives the live times within 1 ms | file info + table |
| 10 | App to background → capture stops; no microphone indicator remains | device check |
| 11 | Detection never runs on the UI isolate; UI jank test (forced 500 ms UI stall) changes no time | test |
| 12 | Audio check line states device, sample rate, channel, mode, tested or not | screenshot |

**Not in this phase:** Record and Timer screens (a bare debug screen is enough).

---

## Phase A5 — App shell, Home, Record, Timer

**Goal:** a shooter can time and record a full round on the range.

**Read first:** `TrapAppRoot.swift`, `AppModel.swift`, `HomeScreen.swift`, `HomeStats.swift`, `RecordModel.swift`,
`RecordScreen.swift`, `TimerScreen.swift`, `TimingFlow.swift`, `DemoMode.swift`, `SharedViews.swift`,
`RecordFlowTests`; the Record and Timer sections of `Tools/golden/reference/index-7.0.7.html`.

**Build:**
1. Shell: bottom nav on phones (Home, Record, Timer, Rounds, More), rail and list-detail on tablets; demo mode.
2. `TimingFlow` as pure Dart, `RecordModel`, `AppModel`; autosave on every entry; reopen the open round at start.
3. Home, Record and Timer screens; screen kept awake only while timing; haptics.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Every test in `RecordFlowTests` and the `TimingFlow` tests has a Dart twin and passes | output |
| 2 | Range flow: call and shots → direction and result → next target armed at 0.000; shots during result entry ignored | test + video |
| 3 | Skip, Re-time, Undo, NO TARGET behave as in 7.0.7 (one test each, named after the page's function) | output |
| 4 | Station order 3-4-5-1-2 from any start station; 2 R, 1 S, 2 L per station enforced | tests |
| 5 | Integration test records 25 targets in demo mode end to end | `flutter test integration_test` output |
| 6 | Kill the app at target 13 → reopen → round resumes at target 13 with all entries (Samsung and one other brand) | video or log, two devices |
| 7 | **One real 25-target round on a range**, Android and iPhone timing side by side: every time within 7 ms | table of 25 rows |
| 8 | Layout at 360 dp, 600 dp landscape and 1100 dp; 200 % text; light and dark; no clipped control | screenshots |
| 9 | TalkBack reads every control on Record and Timer with a meaningful label | checklist |
| 10 | No frame over 16 ms during level-meter updates on the reference phone | profile capture |

**Not in this phase:** Rounds list, analysis, exports, settings, sign-in (the shell starts signed-in until A7).

---

## Phase A6 — Rounds, Analysis, Schemes, Finals, exports

**Goal:** everything a shooter and coach read after the round.

**Read first:** `RoundsScreen.swift`, `AnalysisScreen.swift`, `SchemesScreen.swift`, `FinalsModel.swift`,
`FinalsScreen.swift`, `ExportViews.swift`, `MachineLabel.swift`, all of `Packages/TrapReports/Sources/`.

**Build:** Rounds list (summaries, search, paging), round detail and edit; Analysis with charts; Schemes (10 schemes ×
15 machines); Finals; `trap_reports` with `DocumentExporter` and factory — scorecard PNG, vector PDF, analysis PDF,
finals scorecard; CSV and JSON share; file import.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Rounds list uses `fetchSummaries` only; 2,000 rounds scroll with no frame over 16 ms; first screen < 50 ms | profile + log |
| 2 | CSV exported for the fixture rounds is byte-identical to the Swift export | test |
| 3 | JSON document export re-imports to the same round; opens in the Swift importer rules | test |
| 4 | Scorecard and analysis PDFs: text selectable, fonts embedded, one page each at A4 | file check + screenshot |
| 5 | Every number on the Analysis screen equals the `analysis.json` fixture value for the same rounds | widget test |
| 6 | PDF and PNG compared with the iOS exports for the same round: same fields, same values, same order | side-by-side images, checklist |
| 7 | All 10 schemes × 15 machines show the fixture values | test |
| 8 | Finals: ported tests pass; finals scorecard exports | output |
| 9 | Export file names stripped; CSV cells formula-safe | tests |
| 10 | Tablet list-detail at 600 and 1100 dp; phone at 360 dp; light, dark, 200 % text | screenshots |
| 11 | Share sheet and file import work on the phone | device check |

**Not in this phase:** settings, account, weather.

---

## Phase A7 — Sign-in, Settings, platform

**Goal:** the app is complete and behaves by the platform policies.

**Read first:** `Auth.swift`, `AuthScreens.swift`, `SettingsScreen.swift`, `AppSettings.swift`, `WeatherModel.swift`,
`ProfilePhoto.swift`, `CoachLinks.swift`, all of `Packages/TrapPlatform/Sources/` and `Packages/TrapWeather/Sources/`;
ADR-010 to ADR-013 and ADR-018.

**Build:** `AuthGate`, Sign in, Create account, Delete account (`DeviceAuthService`: PBKDF2 600,000 rounds off the UI
isolate, hash in the Android Keystore), biometric reset; Settings; backup and restore UI; weather fill (Open-Meteo,
no automatic fetch with Data Saver on, works when it fails); one-shot location; battery-saver advice; local
notifications with permission on first use; support bundle; logging wrapper with round data kept out of release logs;
profile photo; coach links hidden in release.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Ported auth, settings, weather and platform tests all pass | output |
| 2 | Create account → sign out → sign in → delete account; nothing leaves the device (traffic capture shows zero requests) | capture log |
| 3 | Cold start in airplane mode: app fully usable, no error dialog | video |
| 4 | Network log of a full session: the only host contacted is Open-Meteo, and only after a weather action | capture log |
| 5 | Data Saver on → no automatic weather fetch; manual fetch works; failure shows a line of text | device check |
| 6 | No permission asked at launch; microphone, location and notification each asked at first use with accurate text | video |
| 7 | Backup → uninstall → install → restore gives the same library (count and a field-for-field compare) | log |
| 8 | Unfinished-round reminder fires as a local notification | device check |
| 9 | Release build logs contain no round data | `adb logcat` excerpt |
| 10 | Manifest holds only the permissions used; no background or foreground-service audio | manifest |
| 11 | Support bundle contains device, build, audio line, storage, and no personal data | sample file |
| 12 | Every Settings row in the Swift app exists and works | checklist against `SettingsScreen.swift` |

**Not in this phase:** store listing.

---

## Phase A8 — Device certification and release build

**Goal:** the timing promise is true on a named list of phones, and a signed build is on the owner's devices.

**Read first:** `.claude/skills/mac-device/` (the 18 rows), earlier gate records.

**Build:** `docs/android/device-checklist.md` (the 18 iOS rows translated); the tested-phone table inside the app;
release signing (keystore kept outside the repo), R8 rules, versioning, `Scripts/android-release.ps1`; a
`docs/android/progress.md`.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Checklist: 18 of 18 rows pass on **each** listed phone with the external microphone | one filled checklist per phone |
| 2 | Regression fixtures played live on each listed phone: all times within 7 ms | one table per phone |
| 3 | A phone off the list shows the "not tested for timing" line and still works | screenshot |
| 4 | Signed release APK/AAB builds from a clean checkout with one command | output |
| 5 | Release build (not debug) passes the A5 integration test and a manual 25-target round | output + note |
| 6 | Cold start < 2 s on the reference phone; APK size recorded | log |
| 7 | iPhone backup → Android → back to iPhone: library identical | log |
| 8 | No secrets or keystore in the repo | grep output |
| 9 | All earlier gate records A0–A7 are complete with no open row | list |
| 10 | Owner's sign-off after one practice day on the range with the release build | signed line |

---

## Phase A9 — Google Play (optional, on the owner's decision)

**Build:** Play Console listing, data-safety form (approximate location for the weather; the answers are in `play-store.md`), content
rating, privacy policy page, screenshots, closed test (new personal accounts: 12 testers for 14 days).

**Gate (all rows):** data-safety answers match the manifest and the A7 traffic capture; pre-launch report with no
crash and no accessibility blocker; closed test completed with every tester issue answered; production release
approved; crash-free sessions > 99.5 % in Android vitals after the first two weeks.

---

# Desktop — after Android

> **Withdrawn on 8 Dec 2026 (ADR‑027).** The Windows desktop app was removed from `ligowsky_flutter/`; phases
> D0–D2 are not worked on. The text below is kept as the record of the plan.

Added 20 Nov 2026 on the owner's instruction: Android first, then desktop, Mac work last. The desktop app is the
**same Flutter app** from `ligowsky_flutter/`, built for **Windows first** (the owner's machine; confirmed by the
owner on 20 Nov 2026). The macOS desktop
build needs a Mac and is a line in `docs/android/mac-notes.md`, not a row in these gates. Linux is not planned.

The fixed decisions and the rules for every phase above apply unchanged, with these desktop readings:

| Decision | On desktop |
|---|---|
| 1 Route | Same Dart detector, same isolate, same C ring buffer. miniaudio opens **WASAPI** instead of AAudio. No detection logic in C. |
| 2 Kotlin plugin, three jobs | Kotlin does not exist on Windows. The same three jobs get a Windows implementation behind the same Dart interface: AAC `.m4a` write and read (Media Foundation), the start beep on the PC's speakers (a miniaudio playback device chosen by id), raw-input support and the input device list (miniaudio enumeration). |
| 3 Timing promise | The owner's PC with the External microphone on USB. Other PCs work, with "This computer is not tested for timing" on the audio check line. |
| 6 Same rules | No server, no analytics, no network at launch, weather the only call, sign-in on the device only. "Timer stops in background" needs a desktop meaning; it is decided in D0 (row 7). |
| 9 Platform code | Windows-only code stays in `trap_audio`, `trap_platform` and the Windows plugin folder, as Android-only code does. |

Desktop phases start only when gate A8 is complete, unless the owner writes otherwise in a gate record. A D phase
session reads "Fixed decisions", "Rules for every phase", this introduction and its own phase.

## Phase D0 — Desktop decision and audio proof

**Goal:** prove the same audio route on a PC before any screen is adapted, and write the desktop decisions down.

**Read first:** gate records A0 and A4 (what the capture layer and `TimerSession` ended up as), `trap_audio`'s capture
C file and its Dart interface, `TimerSession.swift` (session setup only).

**Build:**
1. ADR-020 in `docs/architecture.md`: desktop approved, Windows first, the table above, minimum Windows version,
   how the installer is made and signed.
2. `flutter create --platforms=windows` on the app; the C capture built for Windows with WASAPI; no change to the
   ring buffer or to the Dart detector.
3. The audio check screen from A0, on Windows: input device name, sample rate, channel count, whether Windows audio
   processing is off for the stream (raw mode), lost samples, level.
4. The file runner (`time_wav.dart` or its A4 successor) running on Windows against all the fixtures.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | ADR-020 written; minimum Windows version and installer format fixed and recorded | file diff |
| 2 | miniaudio opens the External microphone by device id over WASAPI | screenshot + log |
| 3 | The stream is 48 kHz with no resampling by miniaudio or by Windows (device format read back; shared-mode mix format stated), channel used is stated | log |
| 4 | Windows audio enhancements are off for the capture stream (raw mode), or the record states that this PC's driver offers no raw mode and what was done instead | log |
| 5 | Every regression fixture through the desktop build: same times as the Android build to the sample, and within 7 ms of expected | runner output beside the A4 output |
| 6 | The fixtures played at the PC and captured live with the external microphone: times within 7 ms of expected | table |
| 7 | One hour of capture: lost samples = 0, isolate never more than 100 ms behind, with the window minimised and with another program in front for part of it; the rule for "timer stops in background" on desktop is written (proposal: it keeps timing while the window is merely behind another, and stops on lock, sleep and close) | log + the written rule |
| 8 | Start beep comes from the PC's speakers with the external microphone plugged in | owner's check |
| 9 | **Go / no-go written by the owner** | signed line |

**Not in this phase:** screens, storage, installer.

## Phase D1 — The app on desktop

**Goal:** every screen and every feature of the Android app works on Windows with a mouse, a keyboard and a large
window.

**Read first:** gate records A5 to A7, `trap_design`'s breakpoints, `trap_platform`'s interfaces,
`docs/design-system.md` (breakpoints, hardware-keyboard shortcuts).

**Build:**
- Windows implementations of the `trap_platform` interfaces: secure storage for the sign-in hash (Windows
  Credential Manager or DPAPI), biometric reset through Windows Hello with a fallback when it is absent, local
  notifications, power (on battery, battery saver), network policy (metered connection = no automatic weather
  fetch), lifecycle (the D0 rule), diagnostics.
- Windows implementations of the three plugin jobs (table above); recordings in the user's Documents folder under
  `LIGOWSKY\Recordings`.
- Location for the weather fill: Windows location when granted, otherwise a place typed by the shooter; never asked
  at launch.
- Layout: the large-screen layout (sidebar, split views) from 1100 dp, a minimum window size, resizing without
  overflow; keyboard shortcuts for the range flow (direction, result, Skip, Re-time, Undo, NO TARGET) and standard
  ones (Ctrl+S export, Ctrl+Z undo); visible focus; right-click where a long-press exists on Android.
- Files: open and save dialogs for backup, restore, CSV, PDF and PNG in place of the Android share sheet; printing
  the scorecard.
- drift on Windows with the database in the user's app-data folder.

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Every package's tests pass on Windows (`flutter test` in each); golden fixtures still read in place | output |
| 2 | The A5 range-flow integration test passes on the Windows build | output |
| 3 | One full 25-target round timed on the PC with the external microphone: recorded, saved, reopened | screen recording |
| 4 | Window from the minimum size to full screen, 100 % to 200 % text: no overflow on any screen, light and dark | screenshots |
| 5 | The whole range flow done with the keyboard only | screen recording |
| 6 | Android backup → Windows → back to Android: library identical; an iPhone backup restores too | log |
| 7 | CSV byte-identical to the Android and Swift output; PDF text selectable; scorecard prints | compare output + file |
| 8 | Create account → sign out → sign in → delete account; the hash is in Windows protected storage, not in a plain file | check + file listing |
| 9 | Network capture of a full session: the only host contacted is Open-Meteo, only after a weather action; app fully usable offline | capture log |
| 10 | Nothing asked at launch; microphone and location asked at first use; with microphone access off in Windows privacy settings the Timer shows a line of text, not a dialog or a crash | video |
| 11 | external microphone unplugged and replugged while timing, PC locked, PC put to sleep: behaviour matches the D0 rule and no round data is lost | checklist |
| 12 | No Windows-only code outside `trap_audio`, `trap_platform` and the Windows plugin; the Android build still passes its A8 automated rows | grep output + test output |

**Not in this phase:** installer, store.

## Phase D2 — Desktop certification and installer

**Goal:** a signed installer the owner can give to a shooter, and the timing promise stated for the tested PC.

**Build:** the installer in the format fixed in D0, version from the same source as Android, a one-command release
script (`Scripts/windows-release.ps1`), code signing (certificate kept outside the repo; unsigned only if the owner
accepts the Windows warning in writing), the tested-computer line in the app, `docs/android/progress.md` extended
with the desktop rows, uninstall behaviour (rounds and recordings are kept unless the shooter removes them).

**Gate (all rows):**

| # | Row | Proof |
|---|---|---|
| 1 | Release build passes the D1 integration test and a manual 25-target round | output + note |
| 2 | Regression fixtures played live at the owner's PC with the external microphone, release build: all times within 7 ms | table |
| 3 | Installer builds from a clean checkout with one command; installs, starts, updates over an older version keeping the library, and uninstalls | output + checklist |
| 4 | Installed on a second PC that has never had Flutter or Visual Studio: starts and times a round (no missing DLL) | owner's check |
| 5 | A PC that is not the tested one shows "This computer is not tested for timing" and still works | screenshot |
| 6 | Cold start < 2 s on the owner's PC; installer size recorded | log |
| 7 | No certificate, key or secret in the repo | grep output |
| 8 | Gate records D0 and D1 are complete with no open row | list |
| 9 | Everything that needs a Mac is listed in `docs/android/mac-notes.md` with steps (macOS desktop build, the Swift comparisons) | file |
| 10 | Owner's sign-off after one practice day on the range with the installed build | signed line |

**Not in this phase:** Microsoft Store, the macOS and Linux builds.

---

## Gate record template (`docs/android/gates/A<N>.md`, desktop `D<N>.md`)

```
# Gate A<N> — <name>
Date:            Session:            Flutter version:
| # | Row | Result (PASS/FAIL) | Proof (command + output, file, or device/date/reading) |
Open rows: none            (anything else here means the phase is open)
Changes to the plan made in this phase:
Owner's sign-off:
```

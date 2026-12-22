# LIGOWSKY

Native iOS/iPadOS app for Olympic Trap athletes: a call‑to‑shot timer that listens through the microphone,
a 25‑target round recorder, break‑distance model, analysis and exports. **Local‑first: no account, no server, no network
dependency.** The name is "LIGOWSKY LAB" everywhere (export file names start "LIGOWSKY-LAB-", ADR‑028 as amended 11 Dec 2026), bundle id `com.arthagnanam.ligowsky` (team `KUAZAFWT95`, ADR‑033), iOS 17.0+, iPhone and iPad, SwiftUI.

Read `docs/phases/README.md` (master plan by phase, exit gates), `docs/architecture-review.md` and
`docs/code-review-2026-10-22.md` (evaluation and the fixed findings), `docs/build-options.md` (how to compile without a local Mac), `docs/native-plan.md` (decisions), `docs/architecture.md`
(system design, ADRs), `docs/engineering.md` (testing, security, performance, debugging, git, CI) and
`docs/design-system.md` (visual system, breakpoints) before larger changes.

## State of the migration

The 7.0.7 hybrid app (a 3,500‑line web page in a `WKWebView`, Supabase account) has been replaced by 100 % Swift. The
app target only starts `TrapAppRoot` from `Packages/TrapApp` (ADR‑017). The web page survives only as the frozen golden
reference in `Tools/golden/reference/`; it is never shipped or extended. Progress per deliverable: `docs/progress.md`.

| Layer | Path | Status |
|---|---|---|
| App target | `LIGOWSKY/` | `@main` entry, assets, privacy manifest; links `TrapApp` |
| Screens, view models, timing flow | `Packages/TrapApp` | written: Sign in, Create account, Home, Record, Timer, Rounds, Analysis, Schemes, Settings; `TimingFlow` ports the 7.0.7 range flow; `RecordFlowTests` |
| Shot detector, mic engine, recorder | `Packages/ShotTimer` (detector and recorder are the validated 7.0.7 sources, unchanged; `TimerSession` replaced `MicBridge`) | written, tested in CI; device checks pending |
| Pure logic | `Packages/TrapCore` | written, golden‑tested against the JavaScript (incl. trap analysis) |
| Design system | `Packages/TrapDesign` | written |
| Storage (SwiftData) | `Packages/TrapData` | written: `RoundRepository`, in‑memory and SwiftData, summaries with search and paging, transactional `saveMany`, backup, importer |
| Reports (scorecard PNG, PDF, CSV share) | `Packages/TrapReports` | written: `DocumentExporter` + factory, `ScorecardView`, PNG and vector PDF exporters |
| Weather + location | `Packages/TrapWeather` | written: Open‑Meteo client tuned for constrained networks, sky/wind mapping, fill policy, one‑shot location |
| Platform (lifecycle, power, network, notifications, storage, identity) | `Packages/TrapPlatform` | written; policies in `docs/architecture.md` ADR‑010..013 |
| ~~Premium (StoreKit 2, ADR‑023)~~ | removed 1 Dec 2026 | the app is free (ADR‑024); `Packages/TrapStore` and `LIGOWSKY.storekit` are gone (in git history before `free-app`) |
| Publishing | `LIGOWSKY/PrivacyInfo.xcprivacy`, `ExportOptions.plist`, `Scripts/archive.sh`, `docs/app-store.md` | written |
| 7.0.7 web page | `Tools/golden/reference/index-7.0.7.html` | frozen reference for the golden fixtures and for behaviour; not in the app |

## Architecture

- **One app target, local Swift packages.** Pure logic has no UIKit/AVFoundation imports so it is unit‑testable anywhere.
- **TrapCore** owns the domain: `RoundSession` (the aggregate: phase setup → recording → complete, entry with the
  station‑quota guard, NO TARGET, bounded undo), `Round` (value type, 25 targets), `Direction` (R/S/L), `TargetResult` (G hit 1st, Y hit 2nd,
  R lost), `Schemes` (10 ISSF schemes × 15 machines), station rule and prediction (`RoundRules`), `SessionID`,
  `RoundDocument` (document v2 JSON, tolerant import = the web app's `norm`, export = `toDoc`), `BreakDistanceModel`,
  `CSVExport`, `Analysis`. Station, machine, angle, height and break distance are **derived**, never stored.
- **ShotTimer** wraps `AudioDetector` unchanged. `TimerSession` (`@Observable`) replaced `MicBridge` and publishes the
  same events the page received: started, inputs, route, restarted, error, first, target, reject, level, diag, saved.
  "Time a recording" (to come with the regression set) feeds an audio file through the same detector.
- **TrapApp** holds the screens and `@Observable` models (`AppModel`, `RecordModel`, `RoundsModel`, `WeatherModel`) and
  `TimingFlow`, the pure port of the page's live timing. The app target holds only `LIGOWSKYApp.swift`.
- **TrapData** holds SwiftData models mirroring `Round`, autosave on every entry, a full‑library JSON backup/restore and a
  one‑time importer for 7.x documents. Recordings stay in `Documents/Recordings` so the Files app shows them.
- **UI**: the app opens straight on Home; sign‑in is not required (owner's decision, 26 Nov 2026, App Store 5.1.1(v);
  ADR‑021, which supersedes ADR‑018). The profile is optional: the shooter's name (scorecard, exports) and photo, in
  Settings → Profile, on the device; nothing asks for an email, mobile, date of birth, country or password, and
  everything works with no profile. Settings → Erase all data removes rounds, recordings, finals, the profile and any
  stored account record, then returns to Home. **An account on the device is optional (ADR‑032, 9 Dec 2026, amends
  ADR‑021):** Settings → Account opens Sign in / Create account (with "Continue without an account") and, signed in,
  the Profile page with the athlete, arms license and weapon details, Sign out and Delete account. Forgot password has no Face ID or biometric check (ADR‑033). `AuthGate` is
  still not in the tree; the app never opens on a sign‑in screen. The Coach role, Apple/Google buttons and coach
  links stay debug‑only (`RoleChoice`, `SocialSignIn`, `CoachLinks`) until the server exists. Done in both apps (Flutter phase P1; Swift in the Mac session of 29 Nov 2026,
  `docs/android/mac-notes.md` item 25). The theme's bottom nav (`BWBottomNav`) on iPhone (Home,
  Record, Rounds, and a More menu for Analysis, Schemes and Settings; no Timer screen since 19 Dec 2026), `NavigationSplitView` with an ink sidebar on iPad. Views are thin; logic lives in TrapCore and `@Observable` models. Everything styled with `TrapDesign`
  tokens (`BW.*`, `BWFont`, `BWMetrics`, `.bwCard()`, `.bwPrimary` …). No hard‑coded colours, sizes or fonts in views.
- **Interchange stays compatible**: document v2 JSON and the CSV column layout are the export formats. Changing them
  breaks the coach's tooling and the golden tests.

## Rules

1. **Never change `AudioDetector.swift` detection logic** without a fixture‑based regression run (range recordings with
   expected call/shot times). Timing is measured in samples on the audio thread; keep it there. The audio session is set
   once in `start` and never re‑applied while timing runs.
   **Reference receiver: External microphone** (transmitter on the shooter, receiver plugged into the iPhone); the phone mic is
   the fallback. Design and verify timer work for it first. Receiver behaviour lives in `TimerSession`/`TimerTypes`, not
   in the detector: `ReferenceReceiver` recognises it by a port name containing "mic", System default prefers it over
   other external inputs (a shooter's explicit pick always wins), and `AudioDiagnostics.line` names it on the audio
   check line.
2. **Golden tests gate TrapCore.** Any change to rules, schemes, codec, break distance, CSV or analysis must keep
   `swift test` green against `Packages/TrapCore/Tests/TrapCoreTests/Fixtures`. Regenerate fixtures only when the
   JavaScript reference itself changes: `node Tools/golden/generate.js Tools/golden/reference/index-7.0.7.html Packages/TrapCore/Tests/TrapCoreTests/Fixtures`.
3. **No server accounts, no required sign‑in, no network at launch.** The app opens on Home and never asks anyone to
   sign in (ADR‑021). An on‑device account is optional and reached only from Settings → Account (ADR‑032,
   `DeviceAuthService`); every feature must work without it. Do not put `AuthGate` back in the tree, do not make any
   field required outside Create account, and do not add personal fields beyond those of the Profile page without
   updating the privacy policy (in the app and `docs/privacy.md`). The account never leaves the device; Delete
   account and Erase all data remove it. No analytics, no third‑party SDKs. The only network call is the
   optional Open‑Meteo weather fill through `TrapWeather`, gated by `NetworkMonitor` (no automatic fetch in Low Data
   Mode), and the app must work with it failing. No remote push; local notifications only, permission never at launch.
   The timer stops when the app goes to background; there is no background audio mode (ADR‑010).
   **The app is free everywhere (ADR‑024, 1 Dec 2026, supersedes ADR‑023):** nothing is sold, no store library is
   in either build (no Play Billing, no StoreKit), and Analysis is open to everyone. Do not add purchases, ads or a
   store package back without a new owner's decision; selling anything would also make the Open‑Meteo free API
   unusable (its terms call apps with subscriptions or ads commercial).
4. **Design system only.** Use `TrapDesign` tokens and components; light and dark must both look right; Dynamic Type;
   44 pt minimum tap targets; respect Reduce Motion.
5. **Olympic Trap facts are fixed**: 25 targets, 5 stations, order 3‑4‑5‑1‑2 from the chosen start station, each station
   gets 2 right, 1 straight, 2 left; results G/Y/R; direction codes R/S/L. Do not "simplify" these.
6. **Keep the range flow**: call and shots → direction and result → arm the next target and reset to 0.000. Shots fired
   while a result is being entered are ignored. Skip, Undo and NO TARGET must keep their 7.0.7 meaning.
   **No Re‑time button (owner, 18 Dec 2026):** the "Time T#" button is removed from Record in both apps; the row is
   Skip and Undo. A wrong time is taken back with Undo. Do not put the button back without a new owner's decision.
   **Arming (ADR‑030, 9 Dec 2026):** the default is "12 Seconds": one tap on "12 Seconds" on Record per target
   (the first tap starts the timer when it is off); the timer listens for that one target and stops after 12 s without a shot.
   Automatic arming (the 7.0.7 flow, no limit) stays in Settings; with it Record shows "Start timer" once.
   **No Timer screen (owner, 19 Dec 2026):** the microphone (input, audio check line, level, Check/Stop microphone) is in
   Settings → Microphone; the button on Record carries a microphone on a white disc, green with an external microphone, red without.
   **12 Seconds report (ADR‑031):** a tapped target also keeps its tap-to-call time (`Round.readyTime`, document
   key `ready`, written only when present, so documents without it and the CSV are unchanged). `TwelveSeconds`
   in TrapCore makes the report; it has its own card on Analysis and its own PDF, apart from the other reports.
   One round's shot record (a line per target) is a second PDF from Share round and, since 11 Dec 2026, a second
   sheet under the scorecard on the round's page (only when the round has such times); the scorecard is unchanged.
7. **Privacy strings** in the project (microphone, location) are user‑facing; keep them accurate when behaviour changes.
8. **Settings in code, not asset catalogs** for colours (dynamic tokens in `BWColor.swift`), so they are testable and greppable.
9. **Swift style**: Swift 5.9+, `@Observable`, async/await, value types for domain data, `Sendable` where cheap,
   no force‑unwraps outside tests, doc comments on public API in the packages.
10. **Commits**: small, one topic, imperative subject, body says why. Never commit secrets. The old Supabase anon keys left with the Web
    folder (Phase 7). Workflow in `docs/git-workflow.md`; CI in
    `.github/workflows/ci.yml` must be green before merging.
11. **Errors the shooter sees conform to `UserFacingError`** (TrapCore). No `localizedDescription` on screen. Expected
    conditions (no weather, no receiver) are states with a line of text, not alerts. Imports sanitise, then report.
12. **Validate at the boundaries.** Anything entering from a file, a backup or the network goes through
    `Validation.sanitized` and `Validation.issues`; CSV cells are formula‑safe; file names are stripped. See `docs/security.md`.
13. **Log with `TrapLog`**, round data as `privacy: .private`; add a signpost when touching anything with a budget in
    `docs/performance.md`. No third‑party analytics or crash SDKs: MetricKit and the support bundle cover it.
14. **Queries, not full loads, for lists.** `fetchSummaries` (columns, filter, paging) for the Rounds list;
    `fetchAll` only for Analysis, Home and exports; `saveMany` for anything that writes more than one round.
15. **A timer and a scorecard, never a range controller (owner, 18 Dec 2026).** In both apps:
    no "Repeat" button and no "repeated shot" label or tag anywhere (screens, code, exports, store text);
    NO TARGET only clears the target and counts the press, and the shot before a NO TARGET is never stored
    beside the shot after it for comparison (the undo stack is the only place the old values live);
    the app never connects to, commands or detects a trap machine or a voice-release unit,
    and it plays no sound: the beep start is removed (ADR‑036), the athlete's call always starts the clock.
    Do not add any of these without a new owner's decision.

## Build, test, run

```sh
# pure logic, fastest loop (Mac or Linux with a Swift toolchain)
cd Packages/TrapCore && swift test

# app (Mac)
xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build

# unit tests of all packages through the app scheme once they are linked
xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Scheme: `LIGOWSKY`. Project: `LIGOWSKY.xcodeproj` (no workspace yet; packages are added as local package
references). The microphone, external receivers and timing accuracy can only be verified on a real device.

## Xcode tooling for Claude (Mac only)

`.mcp.json` registers two MCP servers for sessions opened on the Mac:

- **XcodeBuildMCP** (`npx -y xcodebuildmcp@latest mcp`): discover projects and schemes, build, run tests, boot a simulator,
  install and launch the app, read logs, capture screenshots, UI automation. Prefer it over raw `xcodebuild` for
  build‑fix loops.
- **Xcode's own MCP bridge** (`xcrun mcpbridge`, Xcode 26.3+): needs Xcode running with this project open and
  *Settings → Intelligence → Allow external agents to use Xcode tools* enabled. Gives live diagnostics, builds and tests
  inside Xcode, and **SwiftUI Preview rendering** (`RenderPreview`) so the design system can be checked visually.

Setup steps are in `docs/mac-setup.md`. Neither server works in Linux cloud sessions; there, edit and reason, and leave
compile verification to the Mac session.

**On the Mac, start with `/mac-build`** (`.claude/skills/mac-build/`): preflight, the CI pipeline run locally
(`build/mac/<timestamp>/summary.md`), fix loops per package through the `swift-builder` and `sim-tester` agents, a
demo-mode run with screenshots (`app-verifier`), the design preview in light and dark (`design-reviewer`), and a
session record under `docs/mac-sessions/` with `docs/progress.md` updated (`progress-scribe`). `/mac-device` is the
iPhone + external microphone checklist, `/mac-release` the TestFlight path. Runbook: `docs/mac-session.md`.

## Android (Flutter, ADR‑019)

Android is a separate Flutter + Dart app in `ligowsky_flutter/`; everything above describes the Swift app, which the
Android work never edits. Plan: `docs/android/phases.md` (one phase per session; read only "Fixed decisions", "Rules
for every phase" and that phase). Proof of each gate: `docs/android/gates/A<N>.md`. Audited packages:
`docs/android/packages.md`.

- **A gate is 100 % or the phase is open.** Proof is a command with its output, a screenshot, or device, date and reading.
- **The Swift source is the reference.** Port file by file, with its tests. `AudioDetector.swift` is what the Dart
  detector is compared against (within 1 ms on the same WAV); a failing golden or regression test means the Dart is wrong.
- **Golden fixtures are read in place** from `Packages/TrapCore/Tests/TrapCoreTests/Fixtures`; never copied or regenerated.
- **Audio route:** capture in C (miniaudio, AAudio, unprocessed preset, device by id, ring buffer with a lost‑sample
  counter, no detection logic), detector in Dart in a background isolate, Kotlin only for AAC files, the beep on the
  built‑in speaker, and the device list. Timing is counted in samples, as on iOS.
- **No pub.dev package without an audit** recorded in `docs/android/packages.md`, version pinned.
- **Same rules as the Swift app:** no server, no analytics, no network at launch, same file formats, Olympic Trap
  facts, range flow. Android‑only code stays in `trap_audio`, `trap_platform` and
  the Kotlin plugin.
- `ligowsky_flutter/spike/` is the throwaway A0 audio proof (application id `com.arthagnanam.ligowsky_spike`). The timer
  engine is `packages/trap_audio` since A4; the spike stays only until gate A0 is signed (its phone rows run on
  it), then it is deleted. Do not add to it.
- **Mac work comes last** (owner, 20 Nov 2026): Android is finished first. Nothing in an Android phase
  waits for a Mac; whatever needs one is added to `docs/android/mac-notes.md` with the steps, and done in one Mac
  session at the end.

```sh
cd ligowsky_flutter/packages/trap_audio
flutter test --exclude-tags fixtures                  # works on Windows, Linux or a Mac
dart run tool/regress.dart                            # Dart detector on the regression recordings (exit 2: none yet)
cd ../../app
flutter build apk --release -t lib/timer_debug_main.dart   # the timer check screen; timing only on a release build
```

From A1 the real app is a pub workspace in `ligowsky_flutter/` (`app` + `packages/trap_*`, Flutter pinned to 3.50.0 in
`pubspec.yaml`). Screens use `trap_design` tokens only; `tool/check_hardcoded.dart` fails on anything else.

```sh
cd ligowsky_flutter
bash tool/ci.sh            # what CI runs: format, analyze, hard-coded check, every package's tests, debug APK
bash tool/ci.sh --no-apk   # the same without the APK build
```

From A5 the app is the shell with Home, Record and Timer (`app/lib/main.dart`). `bootstrap.dart` is the one place that
names the database and the real timer; models and screens take `RoundRepository`, `FinalsStore` and
`ShotTimerControlling` only (`tool/check_interfaces.dart`, in `ci.sh`). Demo mode is its own entry point.

```sh
cd ligowsky_flutter/app
flutter run -t lib/demo_main.dart --dart-define=DEMO_SCRIPTED=true   # sample rounds, a timer that answers every arm
flutter test integration_test -d <device id>                         # 25 targets end to end; needs a device or emulator
```

From A6 the app has Rounds, Analysis, Schemes and Finals, and `packages/trap_reports` makes every export with no
pub.dev package: `pdf_render.dart` writes the PDF, `dart:ui` the PNG, the charts are drawn by hand, and each page or
report card is written once as drawing steps (`page.dart`, `report_sections.dart`) for both the PDF and the screen.
Share and import are Kotlin calls in `MainActivity.kt` behind `FileSharing` and `FilePicking` (`app/lib/platform.dart`).
Finals live in `finals/finals.json` beside the database (`AppFiles`). The Rounds list reads `fetchSummaries` only
(`gate_test.dart` fails on `fetchAll` there). Until Settings exists (A7) backup, all-rounds CSV and import sit in the
"Backup, export and import" card on Rounds.

```sh
cd ligowsky_flutter/app
flutter test integration_test/a6_test.dart -d <device id>            # Rounds, exports, Analysis, Schemes, a final
REPORT_EXPORT_DIR=<folder> flutter test test/report_export_run_test.dart   # every demo report as PDF
cd ../packages/trap_reports
REPORT_PREVIEW_DIR=<folder> flutter test test/trap_reports_test.dart       # scorecard PNG/PDF, analysis, final
```

The Windows desktop app (ADR-020, phases D0–D2) was removed by ADR-027 (8 Dec 2026): there is no `windows/`
folder, no `trap_audio.dll` build and no `WindowsAudio`. Do not add Windows code back without a new owner's
decision. `capture.c` still holds its Windows sections behind the compiler's Windows switch; leave them. The D0
gate record in `docs/android/gates/` is history.

Phase P2 (ADR‑022): "What's new" is `app/lib/whats_new.dart` (pure Dart, newest version first; a new version needs
a new first entry or `test/p2_test.dart` fails) and `screens/whats_new_screen.dart`. It opens once after a version
change (`state.whatsNewSeen` in the key‑value store; never on a fresh install; kept by Erase all data) and from
Settings → About. The "Get news by email" row is **not built**: the address of the signup form is not decided. Until
it is, rule 3 and the one‑host gate test stand as they are; do not add a link, a host or a URL opener.

Phase P3 (ADR‑023, Premium with Google Play) was removed by ADR‑024 (1 Dec 2026): the app is free, so there is
no `trap_store` package, no billing library or permission, no paywall and no lock on Analysis.
`app/test/gate_test.dart` fails if any of them comes back.

After any change under `ligowsky_flutter/`, run `dart analyze` (or `flutter analyze`) and the package's tests and
report the output as it is. Timing and the External microphone can only be verified on a real phone.

## Working agreements for Claude sessions

- Before editing a screen, read the matching section of the 7.0.7 page (`Tools/golden/reference/index-7.0.7.html`) to preserve
  behaviour, then write it natively; do not port HTML or CSS literally.
- When porting a JavaScript function into TrapCore, add it to `Tools/golden/generate.js` and a test first.
- After any change in `Packages/`, run `swift test` (Mac) or say explicitly that it was not compiled.
- Report test output faithfully; a failing golden test means the Swift is wrong, not the fixture.

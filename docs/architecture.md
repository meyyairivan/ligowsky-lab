# LIGOWSKY LAB architecture

System design of the native app, with the decisions that shaped it. Companion to `docs/native-plan.md` (what and when)
and `docs/design-system.md` (how it looks). `CLAUDE.md` carries the rules in short form.

## 1. Context

One shooter, one device, on a trap range with poor signal. The app must time calls and shots to the millisecond, record
25 targets without slowing the squad, and keep every round the shooter ever recorded. There is no server and no account.

```
┌─────────────┐  sound   ┌──────────────────────────────────────────────────────┐  files   ┌───────────┐
│ Shooter,    │ ───────▶ │ iPhone / iPad                                        │ ───────▶ │ Files app │
│ gun, external microphone    │          │  mic / receiver → ShotTimer → Record screen → TrapData│  share   │ AirDrop   │
│ receiver    │ ◀─────── │  readout, haptics, scorecard, CSV, PDF, backup       │ ───────▶ │ Mail      │
└─────────────┘  screen  └──────────────────────────────────────────────────────┘          └───────────┘
                                             │ optional, failure tolerated
                                             ▼
                                     Open‑Meteo (weather fill)
```

## 2. Modules and dependencies

Dependencies point downwards only. Nothing below the app target imports SwiftUI except `TrapDesign`.

```
LIGOWSKY (app)  ──▶  TrapDesign (SwiftUI tokens, styles)
        │
        ├──▶ ShotTimer   (AVFoundation)        ──▶ (no TrapCore dependency: ms in, ms out)
        ├──▶ TrapData    (SwiftData)           ──▶ TrapCore
        ├──▶ TrapReports (CoreGraphics, PDF)   ──▶ TrapCore, TrapDesign
        ├──▶ TrapWeather (CoreLocation, URLSession) ──▶ TrapCore
        ├──▶ TrapPlatform (UIKit, Network, UserNotifications)
        └──▶ TrapCore    (Foundation only)
```

| Module | Responsibility | Key types | Tests |
|---|---|---|---|
| TrapCore | domain model, rules, maths, interchange | `Round`, `Direction`, `TargetResult`, `Schemes`, `RoundDocument`, `BreakDistanceModel`, `CSVExport`, `Analysis`, `TrapAnalysis` | golden fixtures from the JavaScript |
| ShotTimer | microphone, detection, recording | `AudioDetector` (unchanged), `RoundRecorder` (unchanged), `TimerSession`, `TimerEvent`, `ShotTimerControlling` | detector regression fixtures (range recordings) |
| TrapData | persistence, backup, import | `RoundRepository`, `InMemoryRoundRepository`, `SwiftDataRoundRepository`, `RoundRecord`, `Backup`, `Importer` | in‑memory and in‑memory‑SwiftData tests |
| TrapDesign | visual system | `BW`, `BWFont`, `BWMetrics`, `BWMotion`, components | preview |
| TrapReports | scorecard PNG, A4 PDF, share items | planned | snapshot |
| TrapWeather | one‑shot location, Open‑Meteo, sky/wind mapping, fill policy | `WeatherService`, `OpenMeteoClient`, `WeatherSample`, `WeatherFill`, `LocationOnce` | mapping, policy, URL and parsing tests |
| TrapPlatform | lifecycle, power, network, local notifications, storage, identity | `LifecycleCoordinator`, `PowerMonitor`, `NetworkMonitor`, `LocalNotifier`, `RecordingsStore`, `StorageReport`, `AppInfo` | pure parts tested; monitors verified on device |

## 3. Object model

Three kinds of types, chosen on purpose:

- **Values** for data that is copied, compared and stored: `Round` and everything in TrapCore. Equality is structural,
  so "did the round change" is `!=`, undo is "keep the previous value", and tests compare whole rounds.
- **Observable reference types** for things with a lifetime and identity: `TimerSession` (owns the audio engine),
  repositories (own a store), screen models. They are `@MainActor`; UI reads them directly.
- **Protocols at module boundaries** where a second implementation is real, not hypothetical:
  `RoundRepository` (SwiftData on device, dictionary in tests and previews, import preview),
  `ShotTimerControlling` (the real session, a scripted session for previews and UI tests, later the file analyser).
  No protocol is introduced for a type with one implementation.

Encapsulation that matters:

- `AudioDetector` and `RoundRecorder` are **internal** to ShotTimer. The app never touches the audio engine; it talks to
  `TimerSession` and receives `TimerEvent`s. The detector's `Config` is wrapped by the public `TimerSettings`.
- `RoundRecord` (SwiftData) is an implementation detail of TrapData. The rest of the app only ever sees `Round`.
- Derived facts (station, machine, angle, height, break distance, score) are **computed**, never stored, so they can
  never disagree with the targets they come from.

## 4. Data structures and algorithms

| Where | Structure / algorithm | Why |
|---|---|---|
| `AudioDetector` | ring buffers (10 ms RMS windows), running sums, biquad filters, 0.3 s history ring, lock‑protected state, zero allocation in the audio callback | real‑time: the audio thread must never block or allocate |
| `AudioDetector` | look‑back candidate list (calls within 0.149–2.0 s before a shot), 5 ms confirmation window, echo tail rule | timing from samples, not timers, so device latency cancels |
| `Round` | fixed 25‑slot arrays indexed by target | O(1) access, the document shape, no sparse maps |
| `RoundRules` | station counts per direction, quota arithmetic | O(25) per query, no caching needed |
| `SessionID` | deterministic base + collision suffix | human‑readable ids, no UUIDs on the scorecard |
| `BreakDistanceModel` | 80‑entry shot flight table (Euler integration with drag), then fixed‑point iteration (30 steps) to find where shot meets clay | table built once per settings; iteration converges in a few steps |
| `Analysis.tables` | one pass per dimension, dictionary aggregation, ordered emission | O(rounds × 25 × dimensions) |
| `TrapAnalysis` | per‑trap aggregation, median outlier filter (sort once), **3×3 least squares** (normal equations + Gaussian elimination with partial pivoting), residual bands | small, exact, matches the web app bit for bit |
| `SwiftDataRoundRepository` | indexed columns + JSON document payload | list queries hit columns; the payload keeps the interchange shape |
| `Importer` | recursive walk over unknown JSON, id de‑duplication with a set | accepts every shape the old app produced |

Complexity is never the constraint here (a lifetime of rounds is thousands, not millions); **determinism and
reproducibility are**. Hence golden tests against the JavaScript and `JSText.number` for byte‑identical CSV.

## 5. Runtime: threads and data flow

```
audio thread            main actor                              SwiftData
───────────            ───────────                              ─────────
AVAudioEngine tap ──▶ AudioDetector.process (lock)
                       └─ posts closures ──▶ DispatchQueue.main ──▶ TimerSession.emit(TimerEvent)
                                                                   │
                                                 RecordModel observes TimerSession
                                                 ├─ firstShot → readout shows t1
                                                 ├─ target → round.firstShot[i], secondShot[i], callLevel[i]
                                                 ├─ shooter taps direction + result → round.results[i]
                                                 └─ repository.save(round) ──────────────────────▶ RoundRecord
                                                 SwiftUI re-renders from the value
```

- Only the audio thread touches the detector's state; it hands results to the main actor as closures.
- `TimerSession` is `@MainActor`; callbacks arriving on the main queue use `MainActor.assumeIsolated`.
- Writes are small and frequent (one per target). `save` replaces the whole document; there is no partial update.
- `RoundRecorder` writes AAC on its own serial queue; disk full never stops timing.

## 6. Persistence design (ADR‑003, ADR‑004)

- Store: SwiftData, one entity `RoundRecord`, in the app's Application Support directory, included in iPhone backups.
- Payload: document v2 JSON, the same bytes the Backup file and the CSV companion use. Lists read columns
  (`date`, `scheme`, `score`, `recorded`, `sessionId`); detail reads the payload.
- Recordings: `Documents/Recordings/*.m4a` plus a `.json` sidecar with the timer settings, visible in the Files app.
- Settings: `UserDefaults` through `@AppStorage`, keyed as the 7.x page keyed them where it helps migration.
- Backup/restore: `Backup.encode` writes one file; `Importer` reads that file, a Supabase table export, or the 7.x
  browser cache and pending queue, so nothing a shooter has today is lost.

## 7. Failure handling

| Failure | Behaviour |
|---|---|
| Receiver unplugged | route change → event → screen says so; timing stops only if the engine stops |
| Engine stops after a hardware change | rebuild after 0.3 s, keep recording if the sample rate held |
| No audio for 1.5 s | watchdog restarts up to 3 times, then a plain‑language note |
| Phone call, Siri, alarm | timing stops, message asks to tap Start again |
| Microphone permission off | message with the Settings path |
| Disk full while recording | timing continues, recording ends silently |
| Weather unavailable | fields stay editable, no error dialog |
| Corrupt document in the store | row skipped on list, never a crash; import reports skipped rows |

## 8. Architecture decision records

**ADR‑001 Local‑first, no account.** The shooter's device is the source of truth. No sign‑in, no server, no network at
launch. Consequence: backup/restore and device backups carry the data; sharing is by file. Supersedes the 7.x Supabase
design. Reason: App Review 5.1.1(v), range connectivity, privacy labels.

**ADR‑002 Keep the detector byte for byte.** `AudioDetector.swift` and `RoundRecorder.swift` are moved, not rewritten.
Public access is added around them, never inside. Reason: validated on range recordings; the rest of the app is cheap
to rebuild, this is not.

**ADR‑003 SwiftData with a document payload.** Columns for lists, JSON for the round. Reason: zero migration risk for
the target arrays, one shape for store, backup and import, SwiftData's `@Query` for free in lists. Alternative rejected:
fully normalised `Target` rows (25 rows per round, no benefit, migrations on every field change).

**ADR‑004 Document v2 and the CSV layout are frozen interchange formats.** Golden tests pin them. Reason: coach tooling
and the shooter's existing data.

**ADR‑005 Protocols only at real seams.** `RoundRepository`, `ShotTimerControlling`. Everything else is concrete.
Reason: previews, tests and the import preview need second implementations; nothing else does.

**ADR‑006 No WebView, no JavaScript.** The page is reference material until Phase 2 deletes it. Reason: App Review 4.2,
accessibility, dark mode, performance, one language.

**ADR‑007 Design tokens in code.** Colours, fonts, metrics are Swift constants in `TrapDesign`, not asset catalogs.
Reason: greppable, testable, dark mode in one place, no Xcode‑only edits.

**ADR‑008 iOS 17 minimum, universal.** `@Observable`, SwiftData, `ShareLink`, `ImageRenderer`. iPad gets a split view.

**ADR‑009 Main‑actor UI state, audio thread detection, serial recorder queue.** Three concurrency domains, fixed
hand‑off points (`DispatchQueue.main` posts, `MainActor.assumeIsolated`), no shared mutable state elsewhere.

**ADR‑010 Lifecycle: no background audio.** On `background` the timer stops and the recording closes inside a short
background task; on `inactive` the round is saved and timing continues; on foreground the inputs refresh and the
shooter is told the timer stopped. Reason: a microphone that listens while the app is hidden is a privacy and battery
problem and would need a background mode we cannot justify to review. `TrapPlatform.LifecycleCoordinator`.

**ADR‑011 Local notifications only.** No server, so no remote push, no APNs token, no notification permission at
launch. One reminder exists: an unfinished round, scheduled when the app goes to background mid‑round, cancelled when
the round completes, permission asked at that moment. `TrapPlatform.LocalNotifier`.

**ADR‑012 Power and network are inputs, not afterthoughts.** `PowerMonitor` turns battery, Low Power Mode and thermal
state into one advice value the Timer screen obeys (slower level meter, round audio off by default, warning under 10 %).
`NetworkMonitor` gates the only network call: automatic weather fill needs a reachable, unconstrained path; Low Data
Mode disables automatic fetches; the URLSession never waits for connectivity, never caches, and times out at 15 s.

**ADR‑014 No backend, so no auth, GraphQL or sockets.** The app's one network call is an unauthenticated REST GET to a
public weather API through `HTTPClient` (typed endpoint, transient‑only retry, stub‑tested). Sharing with a coach, when
it comes, is a file the shooter sends or a signed expiring link; never a login. Reason: nothing to protect server‑side,
nothing to leak client‑side, no token lifecycle to get wrong.

**ADR‑015 CI gates every change to main.** Fixtures must match the JavaScript, `swift test` must pass for the pure
packages on macOS, the app and iOS‑only packages must build and test in the simulator. TestFlight uploads are a manual
workflow. No Docker: iOS builds need macOS runners. Reason: the golden tests are only worth something if they run.

**ADR‑016 Diagnostics without SDKs.** `os.Logger` with privacy annotations, signposts for the performance budgets,
MetricKit for crashes, hangs and energy, and a text support bundle the shooter mails. Reason: no third‑party code, no
data leaves the device unless the shooter sends it, and Apple's tools read all of it.

**ADR‑013 Publishing artifacts live in the repository.** Privacy manifest, export options, archive script, review
notes and listing text are versioned next to the code (`docs/app-store.md`), so a release is reproducible by anyone
with the Mac and the team id.

**ADR‑017 The UI is a package; the app target only starts it.** Screens, view models and the timing flow live in
`Packages/TrapApp`, which depends on the other seven packages; the app target holds `LIGOWSKYApp.swift` and links
the one product through an `XCLocalSwiftPackageReference`. Reason: a hand‑maintained `project.pbxproj` needs one entry
instead of one per file, the UI compiles and tests in CI like any package (`xcodebuild -scheme TrapApp test`), and the
hybrid sources leave the target in one edit. Consequence: `public` on what the app target touches (`TrapAppRoot`
only); everything else stays internal and `@testable`.

**ADR‑018 Sign-in on the device until there is a server (amends ADR‑014).** *Superseded by ADR‑021 (26 Nov 2026):
sign-in is no longer required and Delete account is now Erase all data. What follows is the record of the earlier
decision; the service it describes is kept for the server release.* The LIGOWSKY Phase 1 spec asks for sign-in,
registration and roles. Without a backend, `DeviceAuthService` keeps accounts on the iPhone: a salted PBKDF2‑SHA256 hash
(600,000 rounds) in the Keychain (`WhenUnlockedThisDeviceOnly`, never synced), five wrong passwords lock the account for
30 s doubling to 15 min, an unknown email costs the same work as a wrong password, and the session id lives in
UserDefaults so it ends with the app. Nobody can take a role above athlete: a coach role is only *requested* with an
invitation code, and administrator is never offered. Forgot password removes the sign-in from the device after Face ID,
Touch ID or the passcode; rounds are never tied to or removed with an account. Sign-in is required: the
owner removed "Continue without an account" on 13 Nov 2026, accepting the risk that App Review applies guideline
5.1.1(v) (no account-based features yet); a guest choice saved by an earlier build is cleared at launch. Settings offers
Delete account (5.1.1(v)). The screens talk to the `AuthService`
protocol only, so a server implementation (email verification, OTP, Sign in with Apple, sync) replaces the device one
without touching them. Reason: the owner chose the full Phase 1 UI now (6 Nov 2026) while keeping no network at launch.

**ADR‑019 Android is approved, as a Flutter app beside the Swift app (20 Nov 2026).** This ends "Apple only by
decision". The Swift app is not touched and stays the iPhone and iPad product; `AudioDetector.swift` is the reference
the Android detector is compared against (rule 1 still protects it). The plan, by phase with 100 % gates, is
`docs/android/phases.md`; each gate's proof is in `docs/android/gates/`. Nine decisions are fixed and are not re‑opened
in a phase:

1. **Route.** All app code in Dart. The detector is one Dart file running in a background isolate. Capture is C:
   miniaudio plus a small ring buffer with a lost‑sample counter, no detection logic. Fallback, decided only at the A0
   gate: the detector moves into C++ too.
2. **Kotlin plugin, three jobs only:** write and read AAC `.m4a`; send the start beep to the built‑in speaker; report
   raw‑input support and the input device list.
3. **Scope of the timing promise:** tested phones with the USB‑C External microphone. Other phones work, with the line
   "This phone is not tested for timing" on the audio check line.
4. **The Swift app is not touched.**
5. **Same formats:** document v2 JSON, the CSV column layout, backup JSON, `.m4a` mono 128 kbit/s (ADR‑004). An iPhone
   backup restores on Android and back.
6. **Same rules as iOS:** no server, no analytics, no network at launch, weather is the only call (ADR‑001, ‑012, ‑014);
   the timer stops in background (ADR‑010); no required sign‑in, an optional profile on the device (ADR‑021, which
   replaced ADR‑018 on 26 Nov 2026); Olympic Trap facts fixed; range flow
   as in 7.0.7.
7. **Where it lives:** `ligowsky_flutter/` in this repository. Application id `com.arthagnanam.ligowsky`, minSdk 26
   (AAudio; confirmed in A0), 48 kHz.
8. **Golden fixtures are read in place** from `Packages/TrapCore/Tests/TrapCoreTests/Fixtures`; never copied, never
   regenerated for Dart. A failing golden or regression test means the Dart is wrong.
9. **Android only for now.** Desktop and iOS‑in‑Flutter come later; no Android‑only code outside `trap_audio`,
   `trap_platform` and the Kotlin plugin. Desktop (Windows first) is phases D0–D2 of the same plan, after Android;
   its own ADR‑020 is written in D0.

The Flutter packages mirror the Swift ones: `trap_core`, `trap_design`, `trap_data` (drift), `trap_audio`,
`trap_reports`, `trap_weather`, `trap_platform`, `app`.

*How packages are audited.* ADR‑016 ("no third‑party code") is amended for Android only: Flutter has no SwiftData or
PDFKit, so some pub.dev packages are unavoidable. Each one is audited **before** it is added and recorded in
`docs/android/packages.md` with its version pinned: (a) what it does and why the SDK cannot; (b) its source read for
network calls, telemetry and analytics, with none allowed; (c) the Android permissions and manifest entries it adds;
(d) its transitive packages, audited the same way; (e) publisher, licence and date of last release. Versions are exact
(no `^`), `pubspec.lock` is committed, and an upgrade repeats the audit. Vendored C (miniaudio) is pinned by version
and SHA‑256 in the same file. Analytics, crash and advertising SDKs are refused outright.

Reason: the owner wants Android shooters served with the same timing promise; Dart keeps one language for everything
but capture, and the A0 gate proves the audio route on real hardware before anything is built on it. Alternatives
rejected: Kotlin Multiplatform or a second native app (two more codebases to keep equal to the Swift one), and
moving the iPhone app to Flutter (throws away the validated detector and the device checks).

**ADR‑020 Desktop is approved: the same Flutter app, Windows first (20 Nov 2026).** *Withdrawn by ADR‑027 (8 Dec
2026): the Windows app is removed; what follows is kept as the record of what was decided and measured.* The owner asked for the desktop app
after Android and before any Mac work (`docs/android/phases.md`, "Desktop — after Android"; gate record
`docs/android/gates/D0.md`). It is the app in `ligowsky_flutter/`, built with `flutter build windows`; there is no
second desktop codebase. macOS desktop needs a Mac and is item 3 of `docs/android/mac-notes.md`; Linux is not planned.
The nine decisions of ADR‑019 apply, read for Windows as follows:

| ADR‑019 decision | On Windows |
|---|---|
| 1 Route | The same Dart detector in the same timing isolate, the same C ring buffer (`capture.c`, unchanged between the two platforms except for the backend, the export macro and the log). miniaudio opens **WASAPI** instead of AAudio. No detection logic in C. |
| 2 Three plugin jobs | No Kotlin. The three jobs get a Windows implementation behind the same Dart interfaces: the device list and raw‑input support from miniaudio enumeration plus the endpoint's property store (`windows/devices_win.c`); the start beep on a miniaudio playback device chosen by name (`capture.c`); AAC `.m4a` through Media Foundation (phase D1). |
| 3 Timing promise | The owner's PC with the External microphone on USB. Every other PC works and reads "This computer is not tested for timing". |
| 6 Same rules | No server, no analytics, no network at launch, weather the only call, sign‑in on the device only. "Timer stops in background" gets the desktop rule below. |
| 9 Platform code | Windows‑only code stays in `trap_audio` (including its `windows/` folder), `trap_platform` and the app's generated `windows/` runner. |

*Raw input on Windows.* Android's raw path is the AAudio "unprocessed" preset. WASAPI's equivalent in shared mode
(`AUDCLNT_STREAMOPTIONS_RAW` through `IAudioClient2::SetClientProperties`) is not reachable through miniaudio 0.11.26
without patching the vendored file. The plan was **exclusive mode**, which bypasses the Windows audio engine entirely
(no processing objects, no mixing, no resampling). **Measured at gate D0 it is wrong:** on the owner's PC miniaudio's
exclusive capture delivered 70,500–71,160 frames a second for a stream it reported as 48 kHz (about 148 callbacks of 480
frames a second instead of 100), which would stretch every time by about 1.48 (`docs/android/gates/D0/windows-probe.log`).
The capture therefore opens **shared mode** at the mix format's rate, so neither miniaudio nor Windows resamples
(measured 47,792 frames a second over 10 s, start-up included; passthrough). The check line says `Windows shared mode
(not raw)`. Windows' processing objects may run on a shared stream. Raw mode on Windows stays open in gate D0 row 4:
either `AUDCLNT_STREAMOPTIONS_RAW` set before `Initialize` (a reviewed patch of miniaudio, or a small WASAPI capture of
our own for Windows), or the record states that the external microphone's USB driver applies no processing. The endpoint's own claim
(`System.Devices.AudioDevice.RawProcessingSupported`) and its shared‑mode format are read and logged next to the
stream's. **Resolved by the owner, 21 Nov 2026: a reviewed miniaudio patch.** One switch, `wasapi.rawCapture`, adds
`AUDCLNT_STREAMOPTIONS_RAW` to the `SetClientProperties` call miniaudio already makes before `Initialize`; the device
reports whether Windows accepted it (`docs/android/packages.md`, "Vendored C"). The capture asks for a raw shared stream
first, as Android asks for the unprocessed preset; where Windows refuses, the stream is plain shared and the check line
says `Windows shared mode (not raw)`. Exclusive mode remains reachable only from `tool/windows_probe.dart`.

*Device ids.* Android has an integer device id; WASAPI has an endpoint id string. The Dart side keeps an integer: a
31‑bit FNV‑1a hash of the endpoint id string, which stays the same across plugging and re‑enumeration, so a shooter's
explicit pick still names the same receiver after another device comes or goes.

*Minimum Windows version.* **Windows 10 version 22H2 (build 19045) or Windows 11, 64‑bit x64.** Flutter 3.50 builds
for Windows 10 and later; 22H2 is the last Windows 10 release, and everything the capture uses (WASAPI exclusive
mode, the endpoint property store) has been there since Windows 8. Arm64 Windows is not built until there is a PC to
test it on. The tested PC is the owner's (Windows 11 25H2, build 26200).

*Installer.* **Inno Setup 6, a per‑user setup `.exe`** (installs to `%LOCALAPPDATA%\Programs\LIGOWSKY`, no
administrator rights, a Start menu entry, an uninstaller in Windows Settings). Both `ligowsky.exe` and the setup are
signed with Authenticode (`signtool`, SHA‑256, timestamped) from a certificate kept outside the repository; an
unsigned build ships only if the owner accepts the SmartScreen warning in writing (gate D2). Uninstall leaves the
library and the recordings in place (database under `%LOCALAPPDATA%\LIGOWSKY`, recordings under
`Documents\LIGOWSKY\Recordings`, phase D1) unless the shooter removes them. Inno Setup is a build tool, not shipped code;
its version is pinned and audited in `docs/android/packages.md` when D2 adds it. Rejected: **MSIX** (cannot be installed
at all without a signature the PC trusts, so there is no unsigned path for a first shooter, and its virtualised file
system and app container complicate the Documents folder and the microphone); **MSI through WiX** (per‑machine by
default, more machinery for no gain here); the **Microsoft Store** (not in scope, as Google Play waits for the owner).

*The timer in the background, on desktop.* ADR‑010 stops the iPhone timer when the app leaves the screen, because iOS
gives no microphone to a hidden app without a background mode. A PC has no such limit, and a shooter at a range
laptop may well put another window in front. The desktop rule: **the timer keeps timing while the LIGOWSKY window is
behind another window or minimised; it stops, with the same line as on the phone, when the PC is locked, goes to sleep
or hibernates, when the user signs out, and when the window is closed.** Nothing runs with the window closed (no tray
icon, no service). Gate D0 row 7 measures the first half (an hour, minimised and behind another program); D1 row 11
proves the second half. Until the owner confirms the rule at the D0 sign‑off it is the proposal of the plan.

Reason: one app on every platform keeps the timing code single, and the PC is the owner's own machine, so the audio
route can be proven before any screen is adapted. Alternatives rejected: a separate desktop app (a third codebase);
a web page (the 7.0.7 hybrid was replaced for timing accuracy and the microphone path); Linux first (no shooter
asked for it).

**ADR‑021 Sign-in is not required; the profile is optional (26 Nov 2026, supersedes ADR‑018).** *Amended by ADR‑032 (9 Dec 2026): an account on the device is optional again, from Settings; the launch is unchanged.* The owner dropped the
required sign-in of 13 Nov 2026. Reason: App Store guideline 5.1.1(v). The account of ADR‑018 lives on the device
only, unlocks nothing, and rounds were never tied to it, so the app asked for personal details it had no use for.
Background and the plan it belongs to: `store-change-plan.md` and `subscriptions-users-updates.md` in the project
root (this ADR is phase P1 of that plan; no subscription, no "What's new" screen and no server come with it).

1. **The app opens on Home.** No gate, no splash for a session, nothing asked at launch. `AuthGate` is not in the
   widget tree.
2. **The sign-in code stays, unreachable in a release build.** `AuthService`, `DeviceAuthService`, the Sign in, Create
   account, Forgot password and Profile screens and their tests are kept for the server `AuthService` (ADR‑014 still
   holds: there is none today). In Flutter the only way to them is `TrapAppRoot.gate`, which the shipped entry point
   never sets; the tests of those screens and the review entry point (`demo_main.dart`) set it. A test keeps it so
   (`app/test/gate_test.dart`).
3. **The profile is optional and lives on the device:** the shooter's name (printed on the scorecard and the exports;
   its initials end the session id) and a photo, both in Settings → Profile. The name is `AppSettings.profile.name`,
   as before; the photo is one file, `ProfilePhotos/profile.png`. Nothing asks for an email, a mobile number, a date of
   birth, a country or a password. With no profile everything works: Home greets "Shooter", a round is recorded, and
   every export is made with an empty name. Gun and ammunition stay in Settings as defaults for new rounds (two further gun fields left with ADR‑035).
4. **"Delete account" becomes "Erase all data".** After a confirmation it removes rounds, finals, round audio, the
   profile with its photo, files made for sharing and any stored account record, cancels the reminder, and returns
   to Home. Timer, break-distance and display settings stay: they are calibration, not personal data. Every part is
   tried; if one fails the shooter reads one line (`UserFacingError`), not a dialog.
5. **An install that has an account keeps its name.** At the first launch after the update the signed-in account's
   name becomes the profile name and its photo the profile photo, once; the session is then cleared. No round is
   touched. The account record itself stays in the Keychain or Keystore until Erase all data; if it cannot be read at
   that launch (device locked), the app opens on Home all the same and the next launch tries again.
6. **File formats do not change:** document v2 JSON, the CSV columns and the backup are the same with or without a
   name.

State: done in the Android (Flutter) app on 27 Nov 2026 (phase P1), and in the Swift app on 29 Nov 2026 (Mac
Session 4, item 25 of `docs/android/mac-notes.md`): the root shows the shell; `AuthGate` is reached only from a debug
demo launch with `-profile` or `-coachRequest`. iOS only: the Keychain outlives the app, so a fresh install also
deletes an account record a deleted install left behind. Alternatives rejected: keeping the gate with a
"Continue without an account" choice (removed once already, and it still shows a wall that offers nothing);
deleting the sign-in code (the server release needs it, with its tests).

**ADR‑022 "What's new" is built into the app; the news link waits for its address (27 Nov 2026).** Phase P2 of
`store-change-plan.md` (rows 6 and 7). The store gives the owner no way to reach the shooters
(`subscriptions-users-updates.md`), and a server or remote push is ruled out (rule 3), so the app tells them itself.

1. **The text is in the app.** One list, newest version first, each with a short list of changes, in one pure Dart
   file (`app/lib/whats_new.dart`). Nothing is fetched. A test fails while the first entry is not the version of
   `AppInfo`, so a version cannot ship without its text.
2. **Shown once after a version change.** The version last seen is one value in the key‑value store
   (`state.whatsNewSeen`). At launch: no value is a fresh install, which keeps the version and shows nothing; the
   same version shows nothing; any other value opens the page over the shell once, and the version is kept as the
   page opens, so closing the app on it does not bring it back. Nothing is asked.
3. **Always in Settings → About → "What's new".**
4. **Erase all data keeps that value.** It is not personal data, and erasing must not look like an update.
5. **"Get news by email" is decided but not built.** It will be one row in Settings → About that opens the signup
   form on the owner's website in the phone's browser. The app collects nothing and makes no request itself; the
   website has its own privacy policy. **The address of the form is not decided, so the row, its platform call and
   the change to the host rule are not in the app.** When the address is known: a `LinkOpening` interface beside
   `FileSharing` with a Kotlin `ACTION_VIEW` call in `MainActivity.kt` (no pub.dev package), the address as one
   constant, and a deliberate change to the test "the only host the app names is api.open‑meteo.com"
   (`app/test/gate_test.dart`) that allows exactly that one host, in exactly that one constant, still with no
   network code outside `trap_weather`. Rule 3 of `CLAUDE.md` and `docs/privacy.md` are amended in the same change,
   not before. `app/test/p2_test.dart` keeps the row absent until then.

State: items 1 to 4 done in the Android (Flutter) app on 27 Nov 2026 (phase P2), and in the Swift app on 29 Nov
2026 (Mac Session 4, item 26 of `docs/android/mac-notes.md`; the iOS entry is 8.0.0, its MARKETING_VERSION). Known limit: an install made before P2 has no kept version, so it counts as a fresh
install and is not shown the 1.0.0 text; from the first P2 build on, every update shows its text. Alternatives
rejected: fetching the text (a server, and a network call at launch); showing it on a fresh install (the shooter
has seen no earlier version); `url_launcher` (a package for one intent).

**ADR‑023 Premium is a store subscription checked on the phone (27 Nov 2026; amends rule 3).** *Superseded by ADR‑024
(1 Dec 2026): the app is free and Premium was removed from both apps.* Phase P3 of
`store-change-plan.md` (rows 4 and 5), in the Android (Flutter) app. Owner's decisions of 27 Nov 2026 are marked
*owner*.

1. **What Premium is** (*owner*). Full Analysis: the Analysis place for rounds and finals, and the Analysis report
   PDF. Everything else stays free whatever the shooter has: the timer, recording rounds and finals, the scorecard
   (PNG and PDF), CSV, JSON, backup and restore, Schemes, Home. Existing rounds are never locked or hidden; the
   locked place only shows what Premium is and the way to the paywall.
2. **Plans** (*owner*). Two Play subscription products, `ligowsky_premium_monthly` and `ligowsky_premium_yearly`,
   each with a **7‑day free trial** offer. Prices live in the Play Console; the app holds none and shows the text
   Google Play returns.
3. **How Google Play is reached** (*owner*: the Play Billing Library from Kotlin, not the `in_app_purchase`
   package). A new package, `ligowsky_flutter/packages/trap_store`: the interface `PurchaseService`, the Kotlin
   plugin `TrapStorePlugin` on the channel `ligowsky/store`, and one Gradle library,
   `com.android.billingclient:billing` 9.1.0, the first and only library the app's Gradle files add. Google Play
   accepts subscriptions through this library only; the package would have brought the same library plus four pub.dev
   packages.
4. **What the library brings, accepted as it is** (*owner*, after the audit in `docs/android/packages.md`, phase
   P3). Seven Google libraries; the permission `com.android.vending.BILLING`; activities, services and a receiver
   in the manifest; and **the library's own diagnostics, sent by Google's code to Google**
   (`firebaselogging.googleapis.com`). The app's code sends nothing and hands the library no round, profile or
   recording. Removing the sender was rejected: the billing code names its class, and a purchase cannot be tested
   from the development PC.
5. **Rule 3 as amended.** The app still has no server, no account and no sign‑in, and its own code still makes one
   network call, the weather fill. In addition: (a) buying, restoring and checking a subscription go through the
   Play Store app on the phone, by the Play Billing Library; (b) that library sends its own diagnostics to Google;
   (c) "Manage subscription" hands `https://play.google.com/store/account/subscriptions` to the Play Store app. The
   app gets no name, email or card. No analytics SDK is added by us, and none may be added on the strength of this
   ADR.
6. **Nothing at launch.** The entitlement is read from the key‑value store (`premium.v1` in `state.json`) with no
   store call and nothing asked. The store is asked when the paywall opens (plans and prices), after Subscribe or
   Restore purchases, and when the app returns to the foreground. The paywall never opens by itself.
7. **Where the entitlement lives.** One JSON value: the product id, the purchase time, the end of a trial started
   on this phone, a pending flag and the time of the last answer. No purchase token, order id or account. When Play
   answers, its answer replaces the value (no purchase listed means free: this is how expiry and refunds arrive);
   when Play cannot answer, the value stays, so Premium works offline at the range. Play gives the phone no expiry
   date and no "in trial" flag, so "trial" is shown only on the phone that started it; a restored purchase shows
   "Premium". The unlock is the same.
8. **Erase all data keeps the entitlement** and says so: the subscription belongs to the Google account and is
   cancelled in Google Play.
9. **Outcomes are lines of text.** Cancelled, pending, failed, no connection, nothing to restore: each is a
   `UserFacingError` or a note under the buttons, never a dialog (rule 11).
10. **A build with no store sells nothing and locks nothing** (*owner*). On Windows (ADR‑020) Analysis stays open
    and the Premium card says purchases are made in the Android app. The same holds for every test that names no
    store.
11. **The gate tests.** `app/test/gate_test.dart`: the only host the app connects to is still `api.open‑meteo.com`
    and network code is still only in `trap_weather`; `play.google.com` is allowed as a named address in the one
    Kotlin file of `trap_store`; the billing library is named and declared in `trap_store` only; no store call at
    launch. `packages/trap_store/test/gate_test.dart` pins the library and its version.

Known limits, accepted: with no server the purchase is checked on the phone only, so a determined person with a
rooted phone can edit the kept value (`store-change-plan.md`, risk 5); a phone without Google Play cannot buy.
State: built and tested against a scripted store on 27 Nov 2026. **Not done: a real purchase** (it needs a signed
build on a Play Console test track and a licence tester, phase P5). Version stays 1.0.0 (*owner*).
iOS (29 Nov 2026, Mac Session 4, item 27 of `docs/android/mac-notes.md`): `Packages/TrapStore` with StoreKit 2
(`Product.products`, `product.purchase()`, `Transaction.currentEntitlements`, `AppStore.sync()` for Restore,
`AppStore.showManageSubscriptions` for Manage, a `Transaction.updates` listener started after the shell is up), the
same entitlement JSON under `premium.v1`, tested against a scripted store and `LIGOWSKY.storekit`. No server, no SDK.
Not done on iOS: the products in App Store Connect, a sandbox purchase on the iPhone, and the paywall's Terms of Use
and Privacy Policy links (their addresses wait for the owner). "Trial" is shown as on Android (only on the device
that started it), although StoreKit could tell any device; that choice is the owner's.

**ADR‑024 The app is free everywhere; Premium is removed (1 Dec 2026, supersedes ADR‑023).** Owner's decision in Mac
Session 7, 1 Dec 2026: *"The app is going to be 100 % free everywhere: modify both Android and iOS."*

1. **Nothing is sold.** No subscription, no lifetime purchase, no advertising, in every country and on every
   platform. Analysis and its PDF are open to everyone, like the rest of the app.
2. **The store code leaves both builds.** Android: `packages/trap_store` (the `PurchaseService` interface, the Kotlin
   `TrapStorePlugin`, `com.android.billingclient:billing`), `premium_model.dart`, `premium_screen.dart`, the Premium
   card in Settings, the lock on Analysis, `p3_test.dart`, the `DEMO_STORE` demo switch. iOS: `Packages/TrapStore`,
   `PremiumModel.swift`, `PaywallScreen.swift`, the Premium section in Settings, the lock on Analysis, the
   `Transaction.updates` listener, `PremiumTests.swift`, `LIGOWSKY.storekit` and its scheme reference, the
   `-store free` demo argument. Git history keeps all of it (last commit with it: `33ea045`). Removed rather than
   left unreachable (unlike the sign-in code of ADR‑021) because the billing library adds a permission, two services
   and Google's diagnostics to the Android build even when nothing calls it.
3. **Rule 3 is back to its pre‑ADR‑023 form.** The app's only network call is the optional Open‑Meteo weather fill;
   nothing talks to a store, and no store library is in the build. The Android release permissions lose
   `com.android.vending.BILLING` and the release may declare no service (`Scripts/android-release.ps1`).
   `app/test/gate_test.dart` fails if `trap_store`, a billing library, the billing permission or a purchase class
   comes back.
4. **Weather licence.** Open‑Meteo's free API is for non‑commercial use, and its terms name apps with subscriptions
   or advertising as commercial (open-meteo.com/en/terms, read 1 Dec 2026). A free app with neither stays on the free
   API, so no paid plan is needed. The data is CC BY 4.0: the app must credit Open‑Meteo where weather is shown (open
   item in `docs/android/mac-notes.md` item 28 and `store-phase-plans.md`). If anything is ever sold again, this
   point has to be decided again before the release.
5. **An install that had Premium** keeps a `premium.v1` value in its settings; nothing reads it any more. No shooter
   has one: neither store ever had the app.
6. **Store setup that is no longer needed:** subscription products and trials in App Store Connect and Play
   Console, the Paid Applications Agreement's subscription part, the Play payments profile for subscriptions,
   licence testers, the real-purchase check of gate P3, the paywall's Terms of Use and Privacy Policy links (guideline
   3.1.2). A privacy policy address is still required by both stores.

Alternatives considered: keep the Premium code unreachable for a later paid release (rejected: the billing library
would stay in the Android build); keep Premium with a paid Open‑Meteo plan (rejected by the owner's decision).


**ADR‑025 The timing offset is 149 ms (7 Dec 2026; fixed, amended 20 Dec 2026).** Owner's decision, on the delay-time branch. Since 20 Dec 2026 the offset is fixed in both apps (items 1 and 4).

1. **What changes.** `BreakSettings.timingOffsetMs` (Swift, `TrapCore/BreakDistance.swift`) and its Dart port
   (`trap_core/lib/src/break_distance.dart`) default to 149 ms instead of 50 ms. The model itself is unchanged.
   **Amended 20 Dec 2026:** the shooter can no longer change it. Settings shows "Timing offset 149 ms" as a plain
   line with no stepper (before: 0 to 200 ms in steps of 1).
2. **Why.** The timer measures call to shot, while the break-distance model needs the clay's flight time, which
   starts at release. The clay does not leave at the call, so that gap is real and is not in the app's
   measurement. The 7.0.7 page's own note put the release lamp 65 to 95 ms after the call on the 17 Oct range videos,
   with the machine arm and the clay's run to the trench front on top (its best estimate: 170 ms). 50 ms was too short.
3. **Effect.** Break distances in Analysis and in CSV exports come out about 3 m shorter (5 hits of the golden round:
   −2.8 to −3.1 m). Timer readings, saved shot times, scores and the file formats do not change; the
   `timing_offset_ms` CSV column (renamed by ADR‑038) carries the value used.
4. **Every phone uses 149 ms (amended 20 Dec 2026).** Settings are stored whole (`settings.v1`), so a phone could
   still hold an offset an earlier build saved (an older figure, or the shooter's own). That value is now ignored: when
   the saved settings load, the offset is set to the default (`AppSettings.init(from:)` in Swift, `AppSettings.load`
   in Dart). The other break settings (clay speed, shot speed, shot size) are kept. `BreakSettings.timingOffsetMs`
   stays a settable field in TrapCore, because the golden tests build the model with the page's 50 ms (item 5).
   Before the amendment a saved value stayed until the shooter changed it.
5. **Golden tests.** The fixtures are unchanged. The tests that compare break distances and the CSV with the page
   now build the model from the page's own settings (`break.json` → `defaults`, 50 ms) instead of the app default.

Alternatives considered: 170 ms, the 7.0.7 note's estimate (kept as the measured value to aim for; 149 ms is the
owner's choice until a range measurement); showing a separate release-to-shot time on the Timer (left for later).

**ADR‑026 Shot times are shown less the timing offset (7 Dec 2026, extends ADR‑025).** Owner's decision after the
first range round with 149 ms (KRC, 7 Dec 2026): the scorecard showed the new break distances beside the
unchanged call‑to‑shot times.

1. **Stored times do not change.** The detector's call‑to‑shot times stay in the round, the document v2 JSON, the
   backup and the CSV (`first_shot_s`, `second_shot_s`, with `timing_offset_ms` in the same row). The
   break‑distance model needs them, and the coach's tooling and the golden fixtures stay valid.
2. **Every time the shooter sees is call‑to‑shot minus the timing offset**: the Timer readout and status line, the
   Record screen, the scorecard PNG and PDF (with "Shot times: call to shot less 149 ms offset" in the footer), and
   the Analysis screen and PDF (timing by result, distribution, spreads, the trap analysis' averages and fit). One
   function does it in each app: `OffsetTime.of` / `Round.lessOffset(offsetMs:)` in TrapCore and its Dart twin in
   `trap_core/lib/src/offset_time.dart`. Spreads, splits and per‑trap deviations are unchanged by a constant
   shift; only absolute times move. A time shorter than the offset shows as "–".
3. **One setting.** The timing offset in Settings → Break distance (default 149 ms, ADR‑025) sets both the shown
   times and the break model, so a different figure later (for example 170 ms) moves old and new rounds together.
4. **Golden tests.** `Analysis.trapAnalysis` and the other golden‑tested functions are unchanged and still get the
   call‑to‑shot times in their tests; `AnalysisReport` takes `timingOffsetMs` (default 0) and feeds them the shifted
   copy. `OffsetTimeTests` (Swift) and `offset_time_test.dart` (Dart) cover the rule.

Alternatives considered: storing the times less the offset (rejected: breaks the break model, the formats and every saved
round); showing both times side by side (rejected: no room on the scorecard and two numbers for one shot confuse).

**ADR‑027 The Windows desktop app is removed (8 Dec 2026, withdraws ADR‑020).** Owner's decision, branch
`remove-windows-app`. The work moved to the Mac, which builds the iOS and Android apps but cannot build a Windows
program, and phases D0–D2 had stopped at gate D0 with 1 of 9 rows passed. Removed from `ligowsky_flutter/`: the
`app/windows/` runner, `packages/trap_audio/windows/` (the DLL build and the miniaudio raw‑capture patch),
`windows_audio.dart` with its test and `tool/windows_probe.dart`, the `windows:` platform of the plugin, and the
Windows branches in `LiveTimer`, `LiveDetector`, the timing isolate, `CaptureLibrary`, `InputMode` and
`timer_debug_main.dart`. **Not changed:** `capture.c` and `miniaudio.h`; the Windows sections of `capture.c` are
behind the compiler's Windows switch and are not compiled for Android. The detector is untouched. The D0 gate
record and its logs stay in `docs/android/gates/` as history. The macOS desktop build (item 3 of
`docs/android/mac-notes.md`) was to follow D0–D2 and has no plan now. Bringing the Windows app back is a new owner's
decision; the code is in git history before this branch. Checked on the Mac: `bash tool/ci.sh` passes; timing on a
phone was not re‑measured.

**ADR‑028 The app is called LIGOWSKY LAB on screen; files keep LIGOWSKY (8 Dec 2026).** Owner's decision, the
iOS and Android change plans of 7 Dec (`ios-changes/`, `android-changes/`). `AppConstants` has two names in both apps:
1. **`displayName = "LIGOWSKY LAB"`** for everything the shooter reads: the icon label
   (`INFOPLIST_KEY_CFBundleDisplayName`, `android:label`), report headers and footers, PDF titles, the support
   bundle, notifications and messages.
2. **`exportName = "LIGOWSKY"`** for export file names (scorecard, analysis, finals PDF, CSV, backup, diagnostics) and
   the `app` field of a backup. Fixed, with no space: older versions and the coach's tooling must keep reading them.
3. **Not changed:** `storeName` (the saved rounds), the bundle and application id, the recordings' `app` field and
   the permission texts in `project.pbxproj`, which still say LIGOWSKY (to decide before the store release).
The Android build number moved to 2 (`app/pubspec.yaml` `1.0.0+2`, `AppInfo.build`).
**Amended 11 Dec 2026 (owner: "LIGOWSKY LAB is the final name, everywhere"):** the permission texts in
`project.pbxproj`, the seller line (`publisherLine`), the web demo's title, the privacy policy, the support page
and the store listing now say LIGOWSKY LAB. The owner also changed the export name the same day: `exportName = "LIGOWSKY-LAB"`, so files are named
`LIGOWSKY-LAB-backup-…`, `LIGOWSKY-LAB-rounds-…` and so on, and the `app` field of a backup and of a recording's
settings file says `LIGOWSKY-LAB`. Restore never reads the file name or the `app` field, so files written before
this still open (`BackupFormatTests`, `backup_format_test.dart`). Still `LIGOWSKY`: `storeName` and the bundle and
application id.

**ADR‑029 An opening animation of the logo mark, with the caption (9 Dec 2026).** Owner's decision in the session of
9 Dec: when the app opens, the logo plays one shot, and "Precision · Performance · Intelligence" appears with it.
1. **What plays.** The vector emblem of `Tools/brand/logo-mark/` (design-system § 9): the loop draws itself, the
   clay flies in on the speed lines, the crosshair locks on (**Precision**), the clay is hit, a burst of chips
   (**Performance**), the line is completed (**Intelligence**), a hold, then the overlay fades away. About 2.2 s.
   The mark is as wide as a phone allows; on a tablet it is 60 % of the screen's shorter side, between 460 and
   720 (`LogoIntro.markWidth` in both apps), so an iPad does not show a phone-sized mark.
2. **It never holds the app back.** The shell is built and loads its data under the overlay from the first frame;
   the launch budget of `docs/performance.md` is still measured to the first frame. A tap anywhere skips it. Pages
   that open at launch ("What's new") open after it.
3. **Cold start only.** Once per process: not on return from the background, not after Erase all data. Off in tests
   and in demo mode unless asked for (`--dart-define=INTRO=true`), so screenshots and integration tests stay fast.
4. **Reduce Motion** (Android "Remove animations"): no flight, lock, burst or zoom; the whole mark and the caption
   fade in, stay 1 s and fade out (1.6 s). No haptic.
   **Launch ground (owner, 9 Dec; changed the same day for Android):** the overlay starts on the ground the system
   launch screen had and fades to the theme's background in 0.25 s (a colour change, kept under Reduce Motion).
   On Android 12 and later the launch screen follows the app's own Dark theme setting, so a dark app opens black
   from the first moment: the app sets its night mode from the setting (`LaunchScreen` in `trap_platform`,
   `UiModeManager.setApplicationNightMode`) at every start and when the switch changes, and `values-night-v31`
   holds the dark ground (`launch_background_dark`, the dark surface) and its own icon (`ic_launch_dark`: the
   launcher icon with the crosshair in light grey, `Tools/brand/make_launch_icon_dark.swift`). The phone's own night mode is not used.
   The fade is still seen before Android 12 (launch screen always light), on the one start after the switch
   was changed by an older build, and on iOS, where the launch screen is one light colour.
5. **Accessibility.** One announcement, "LIGOWSKY LAB. Precision, Performance, Intelligence."; the caption is text
   in Inter and follows the text size, on three lines when one does not fit.
6. **Only there.** The caption appears nowhere else (not on Home, About or the reports). No sound: this app listens.
7. **No package.** Both apps draw the paths generated by `Tools/brand/make_logo_mark.js`: Android with
   `CustomPainter` (`trap_design/lib/src/logo_mark_data.g.dart`), iOS with `Canvas`
   (`TrapDesign/LogoMarkData.generated.swift`, `LogoMark.swift`, 9 Dec 2026), on the same timeline (the Swift tests
   compare it with the Dart values). The iOS launch screen is the `LaunchBackground` colour (`LIGOWSKY/Info.plist`),
   the one colour kept in an asset, because the system reads it before the app runs. Both clocks (Swift
   `IntroClock`, Dart a plain `Ticker`) move at most 1/20 s per drawn frame, so a stalled cold start pauses the shot
   instead of skipping it.

**ADR‑030 "12 Seconds" is the default way to arm, with a real 12 s limit (9 Dec 2026).** Owner's decision in the
session of 9 Dec. It changes the default of the 7.0.7 range flow (CLAUDE.md rule 6); the detector is not touched.
1. **Default for everyone, alone on the range too.** `TimingPreferences.arming` defaults to tap in both apps.
   Settings → Shot timer → Arming still offers Automatic (the 7.0.7 flow, no limit). A device that already saved
   its settings keeps the choice it saved.
2. **Timer starts once; Record arms each target.** The first tap on "12 Seconds" starts the timer when it is
   off (on the input chosen on the Timer screen) and listens as soon as it runs, so a round needs no visit to the
   Timer screen, also after the app was in the background; "Start timer" on the Timer screen still works and does
   not listen by itself. The Timer screen has no arm button. On Record, "12 Seconds" appears whenever the timer waits for a tap, also beside the
   Timer on a wide window. After direction and result the next target waits for its own tap.
3. **12 s of listening.** A tap arms the detector for one target (`once`) and the flow keeps a deadline
   (`TimingFlow.listenUntil`, `TimingPreferences.listenWindow`). If no 1st shot has been reported by then, the
   detector is disarmed, the button comes back and the line reads "No shot in 12 s. Tap 12 Seconds again." Once a
   1st shot is heard the limit no longer applies, so a target being timed is never cut off. The limit runs from
   the tap, also with the beep start signal and for Re‑time; Automatic arming has none.
4. **Where it lives.** In the flow and the Record model (`windowClosed`, `listenWindowElapsed`), not in
   `AudioDetector`: the 12 s are a wall-clock wait in the app, and shot times are still counted in samples on the
   audio thread. The wait closes on its own deadline, so a clock set back in between cannot keep it listening.
5. **Known edge.** The limit is to the 1st shot, not to the call: a call that starts just before 12 s and whose
   shot lands after it is not timed. The detector reports no event for the call alone.
6. **Tests.** `testTwelveSecondsIsTheDefaultAndListensForTwelveSeconds`, `testTwelveSecondsStartsTheTimerByItself`
   and `testAutomaticArmingHasNoWindow` in
   both apps; the Android 25-target integration test taps "12 Seconds" for every target. The other flow tests and
   the iOS UI tests run with Automatic (`-autoArm` in demo mode), as they follow the 7.0.7 page.

**ADR‑031 The "12 Seconds" report: when the athlete calls and shoots after the tap (9 Dec 2026).** Owner's decision
in the session of 9 Dec: one graph and one PDF of their own, beside the existing analysis; no existing graph or
report is changed.
1. **What is measured.** For a target armed with a tap on "12 Seconds" (ADR‑030) and a voice start, the time from
   the tap to the call: the app's clock at the 1st shot, minus the tap, minus the detector's call-to-shot time,
   to two decimals (`TwelveSeconds.readyTime`). It is a wall-clock figure, good to a few hundredths of a second,
   and it starts at the scorer's tap, not at a referee's signal. Shot times themselves are still the detector's.
   Targets armed automatically or with the beep have none.
2. **Where it is kept.** `Round.readyTime`, 25 values, in the round's document as the key `ready`. The key is
   written only when the round has such a time, so a round without them is the 7.0.7 document byte for byte and
   the golden fixtures are untouched; an older app or the coach's tooling ignores the key. The CSV layout is not
   changed. The database is not changed (the round is stored as its document). Undo, Re‑time and NO TARGET treat
   it like the shot times; import drops values outside 0 to 12 s.
3. **The report** (`TwelveSeconds.report`, TrapCore and trap_core, same words in both apps). One band per second
   of the 12 s, by the second of the call: targets, hits with the 1st and 2nd barrel, lost, hit rate. The best
   second is the one with the highest hit rate among those with at least 5 targets; more targets, then the
   earlier second, break a tie. Averages: the call, the 1st shot (call + call-to-shot), the call of hits and of
   lost targets. Targets without a result or a 1st shot time are left out.
4. **Where it shows.** A card at the bottom of Analysis (rounds chosen by the same scope and filters) and its own
   one-page PDF from the button under it, `LIGOWSKY-LAB-12-seconds-<date>.pdf`. Finals have no such report.
5. **Demo rounds** carry such times from a generator of their own, so their other numbers are unchanged.
6. **Shot record of one round** (same day). A second PDF, one page, from "Share round" → "12 Seconds shot record
   (PDF)", offered when the round has such times: `LIGOWSKY-<round>-12-seconds.pdf`. One line per target
   (`TwelveSeconds.lines`): target, station, direction, call, 1st shot, a bar from the call to the 1st shot on a
   0 to 12 s line coloured by the result, and the result; then the round's summary lines. Targets without a time
   show "–". The scorecard and its exporters are not changed, and the factory's list of formats is as it was.

**ADR‑032 An account on the device is optional, in Settings (9 Dec 2026, amends ADR‑021).** Owner's decision in the
session of 9 Dec, after reading the `profile/` folder (the starting screens and their App Store fixes, written
when sign-in was still required): the Sign in, Create account and Profile screens come back, but nothing needs them.
1. **Launch is as in ADR‑021.** The app opens on Home, asks nothing and has no gate; `AuthGate` stays out of the
   tree (debug demo runs only). Guideline 5.1.1(v) is met because every feature works with no account.
2. **Settings → Account.** Signed out: "No account. Your rounds are kept on this device." and one button,
   "Sign in or create account", which opens the account flow full screen: Sign in, with Create account behind it
   and **"Continue without an account"** to leave. After signing in or creating the account the Profile page opens
   (Save and continue, or Skip for now), then Settings again. Signed in: the email, Profile, Sign out and Delete
   account (5.1.1(v)); rounds, the name and the photo stay through both.
3. **What the account adds.** The athlete details of the Profile page: shooter category, national and ISSF ID, arms
   license number and type, weapon details, country and date of birth. All optional, kept in the account record
   (Keychain / Android Keystore), never sent. Weapon make and model fill Gun in Settings, as before.
4. **The session is kept.** A signed-in account is reopened at launch under Home (`AuthModel.restore`); a record
   that cannot be read now (device locked) leaves the session for the next launch. The one-time step of ADR‑021
   that takes an ADR‑018 account's name and photo as the profile still runs once (`auth.adopted`), but no longer
   ends the session. A fresh install still removes an account record a deleted install left behind.
5. **One name, one photo.** Settings → Profile stays the name on scorecards and the photo on Home. An account gives
   its name only when the profile has none; the Profile page shows and changes the same photo.
6. **No Coach role in Release builds (guideline 2.1).** `RoleChoice.isShown` hides the Athlete | Coach switch, the
   invitation code and "Coach pending" outside debug builds, beside `SocialSignIn` and `CoachLinks`: a coach code
   can only be approved by the server. Saving the Profile page there clears a request an earlier build stored.
7. **Words.** "this iPhone" became "this device" (the app runs on iPad; "this phone" on Android likewise), and the
   in-app Privacy policy and `docs/privacy.md` name every field the account can hold (guideline 5.1.1(i)). The App
   Privacy answer stays "Data Not Collected". (Changed 11 Dec 2026, owner, Store Content Guide 3.13: the answer is
   now "coarse location, app functionality, not linked", for the weather fill; `docs/app-store.md`,
   `PrivacyInfo.xcprivacy`. The account's fields are still not collected.)
8. **Tests.** `testSessionSurvivesRelaunch`, `testAccountNameFillsEmptyProfile`, `testSignOutKeepsProfileAndRounds`,
   `testHiddenRoleChoiceClearsCoachRequest` and the four `testUpgrade…` tests, in both apps.
9. **Still not built** (server, release 2): Apple and Google sign-in, email and SMS verification, reset by email,
   coach approval and coach ↔ athlete links.

**ADR‑033 App Store handover: company team, new identifier, no biometrics (10 Dec 2026).** Owner's decisions on the
handover document for the company's Apple Developer account (ARTHA GNANAM CATALYSTS LLP):
1. **Team and identifier.** The iOS app is signed by team `KUAZAFWT95` and its bundle identifier is
   `com.arthagnanam.ligowsky` (UI tests `….uitests`); the Android application id, namespaces and Kotlin packages move
   to `com.arthagnanam.ligowsky` too. A new identifier is a new app: an install of the old one keeps its rounds until
   they are backed up and restored into the new one. The log subsystem and the Keychain service follow the identifier.
   The A0 spike moves too, to `com.arthagnanam.ligowsky_spike` (it is still deleted once gate A0 is signed).
2. **No biometric check.** Forgot password removes the sign-in from the device without Face ID, Touch ID, the passcode,
   a fingerprint or the screen lock: `DeviceOwner`, `NSFaceIDUsageDescription`, the `confirmOwner` channel and
   `USE_BIOMETRIC` are gone. The sheet's destructive button is the confirmation. This amends ADR‑018 and ADR‑032.
3. **Export compliance.** `ITSAppUsesNonExemptEncryption = NO` (HTTPS, PBKDF2 and the Keychain are exempt).
4. **Weather.** The position sent to Open‑Meteo is rounded to two decimals (about 1 km) in both apps, and
   "Weather data by Open-Meteo.com" is shown as plain text (no link) under Conditions on Record and in Settings →
   Weather (CC BY 4.0 attribution).
5. **Seller line.** Settings → About shows "LIGOWSKY LAB is a product of Artha Gnanam Catalysts LLP."
   (`AppConstants.publisherLine`, both apps), so App Review can link the seller on the App Store to the brand.

**ADR‑034 The disclaimer is in the app, with no acknowledgement screen (11 Dec 2026).** Owner's decisions in the
session of 11 Dec, on the owner's document "LIGOWSKY LAB Disclaimer" (last updated 10 December 2026):
1. **Text.** The 13 sections and the acknowledgement, word for word, built into both apps (`Disclaimer.swift`,
   `disclaimer.dart`) and published as `docs/disclaimer.md`. Nothing is fetched. `DisclaimerTests` and
   `disclaimer_test.dart` keep the three copies alike.
2. **Company and contact.** The document's "AGS LLP" reads "Artha Gnanam Catalysts LLP" everywhere, as on Settings →
   About. Section 13 gives www.meyyairivan.com and ligowskylab@meyyairivan.com. The website is plain text, not a
   link: the app has no URL opener, and the one-host gate test stands.
3. **Where it shows.** Settings → About → Disclaimer, for everyone with or without an account, and a "Disclaimer"
   link beside "Privacy policy" and "Terms of service" on Sign in and Create account.
4. **No acknowledgement screen.** The document says that using the app is the acknowledgement, so nothing opens at
   launch and nothing is ticked: the app still opens on Home (ADR‑021). The Create account checkbox still names
   only the Terms of service and the Privacy policy.
5. **Not changed.** The Terms of service and the Privacy policy, with their own contact address.
6. **The text names only what the app does (same day, after the owner's "this will get the app rejected").**
   The document's sections 3, 4 and 8 spoke of artificial intelligence, AI-generated recommendations, exercise
   suggestions and practice recommendations; the app has none (its analysis is fixed arithmetic on the device).
   They now read "Automated Analysis and Analytical Tools", "uses algorithms and automated analysis … on your
   device", "provides shooting performance records and analysis" and "reliance on automated analysis", and section 1 no longer lists "recommendations". Everything
   else is the document word for word. `testNamesOnlyWhatTheAppDoes` keeps it so; if an AI feature is ever
   added, the original sentences come back with it. The author of the legal document should agree to the wording.

**ADR‑035 Two gun fields are removed (17 Dec 2026).** Owner's decision, in both apps:
1. **Gone:** the two fields after Ammunition in Settings → Gun and ammunition, their line on the scorecard, their two
   CSV columns, and their two document keys in saved rounds and backups.
2. **The CSV has 39 columns, not 41.** Every column after `ammo` moves two places to the left; a sheet that reads
   columns by position has to be adjusted once. The other columns, their names and their format are unchanged.
3. **Old files still open.** A round or a backup that holds these fields is read and they are ignored; they leave the
   stored round the next time that round is saved. The document version stays 2.
4. **Golden tests.** Since 18 Dec 2026 the 7.0.7 reference no longer has these fields either, and the fixtures were
   regenerated from it; they equal the earlier fixtures in everything else. The CSV tests compare byte for byte.

**ADR‑036 The beep start is removed; the app plays no sound (18 Dec 2026).** Owner's decision, in both apps:
1. **Gone:** the Start signal choice in Settings → Shot timer (Voice call, Beep). The athlete's call always starts
   the clock. `TimingFlow` never arms with a beep, so nothing the app does can make a sound at the range.
2. **Why.** The app is a timer and a scorecard (CLAUDE.md rule 15). A tone from the phone next to a range's
   voice‑release unit could set that unit off; with no beep the app cannot cause a target to be thrown in any way.
3. **The detector is untouched.** `AudioDetector.swift` and its Dart and Kotlin counterparts still hold the beep
   code (rule 1: no change there without a regression run); the app no longer reaches it. `arm(beep:once:)` keeps
   its shape and is always called with `beep: false`.
4. **Old files still open.** `timing.startSignal` stays in the settings and backup files, so both apps and older
   builds read each other's files as before. A stored `beep` is ignored: the gates and "12 Seconds" behave as for
   a voice call.
5. **The Android timer check screen too.** `timer_debug_main.dart` (its own entry point, not the app) loses its
   "Start by: beep" switch and its "Beep now (speaker)" button; it times from the call only.

**ADR‑037 The "Time T#" (Re‑time) button is removed from Record (18 Dec 2026).** Owner's decision, in both apps:
1. **Gone:** the "Time T#" button between Skip and Undo, and its mention in the status line of a complete target
   ("Target N is complete. Go to an open target."). The row is Skip and Undo, each half of the width.
2. **Why.** The button could only give a new time if a call and a shot followed the press; after the shot it only
   cleared the time. A wrong time is taken back with Undo, then "12 Seconds" is tapped again.
3. **Accepted loss.** Undo works in order: a wrong time on an earlier target is reached by undoing back to it, and
   undoing a time after direction and result were entered takes those back first.
4. **The logic stays.** `retime` in `RoundSession`, `RecordModel` and `TimingFlow` (and the Dart ports) is kept with
   its tests; no screen calls it. Amends CLAUDE.md rule 6.

**ADR‑038 The CSV column of the timing offset is named `timing_offset_ms` (18 Dec 2026).** Owner's decision, in both apps:
1. **What changes.** Only the header name of that one column. Its place in the row, its value (the timing offset in
   ms, ADR‑025/026) and every other column are as before. In code the type is `OffsetTime` and the setting is
   `timingOffsetMs`.
2. **Why.** The old names did not say what the Settings screen says: a timing offset.
3. **Saved setting and fixtures.** The setting is saved as `timingOffsetMs`; settings saved by earlier builds under
   the old key still load (the old key is read, never written). The 7.0.7 reference uses the new header too, and the
   golden fixtures were regenerated from it on 18 Dec 2026; only that header changed in them.
4. **Cost.** Tooling that reads the CSV by column name must use the new name; tooling that reads by position is
   unaffected.

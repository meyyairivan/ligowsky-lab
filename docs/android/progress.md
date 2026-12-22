# LIGOWSKY LAB Android and desktop — progress by gate row

One table of every gate row of `docs/android/phases.md`, phases A0–A9 and D0–D2, with its state as the gate record
says it, and where the proof is. **Taken from the records as they are** (20 Nov 2026, end of the A8 build session):
a row is PASS here only when its record says PASS. "Not started" means the phase has no gate record yet.

Proof paths are relative to `docs/android/gates/`. "Phone" in the last column means the row is on the phone day of
`docs/android/device-checklist.md` (section and row named there).

## Summary

| Phase | Rows | PASS | OPEN | Not started | Phase state |
|---|---|---|---|---|---|
| A0 Decision and audio proof | 9 | 3 | 6 | — | OPEN |
| A1 Foundation and design system | 8 | 8 | — | — | 8/8 rows pass (29 Nov 2026); owner's sign-off |
| A2 Round logic | 8 | 8 | — | — | 8/8 rows pass (29 Nov 2026); owner's sign-off |
| A3 Storage | 8 | 7 | 1 | — | OPEN |
| A4 Timer engine | 12 | 2 | 10 | — | OPEN |
| A5 App shell, Home, Record, Timer | 10 | 4 | 6 | — | OPEN |
| A6 Rounds, Analysis, Schemes, Finals, exports | 11 | 8 | 3 | — | OPEN |
| A7 Sign-in, Settings, platform | 12 | 4 | 8 | — | OPEN |
| A8 Device certification and release build | 10 | 2 | 8 | — | OPEN |
| A9 Google Play (optional) | 5 | — | — | 5 | not started (owner's decision) |
| D0 Desktop decision and audio proof | 9 | 1 | 8 | — | OPEN (no external microphone, no recordings) |
| D1 The app on desktop | 12 | — | — | 12 | not started |
| D2 Desktop certification and installer | 10 | — | — | 10 | not started |
| **All** | **124** | **47** | **50** | **27** | |

Every row of A1 and A2 passes and both wait only for the owner's sign-off (29 Nov 2026, first green `flutter-android` run on GitHub, checked from the Mac). Every other
Android phase is open; the app has run on one phone with the External microphone once (vivo V2338, 1 Dec 2026: A0 row 2), nothing with the regression recordings; the
whole `tool/ci.sh`, debug APK included, passes on the Mac too (29 Nov, `docs/mac-sessions/2026-11-29.md`). The Swift half of the
gates was run on the Mac the same day (Session 3): every Swift twin passes; no row changed state. Later that day A6 row 6 passed: the one Android defect found against the iOS exports (a Finals analysis card taller than a page) was fixed, and `tool/regress.dart` now takes `--wav`. On 30 Nov (Session 5) A3 row 3 passed on a backup made by the Swift app in the simulator, and the Mac confirmation of A3 row 4 was done (a Dart backup restored by the Swift code and by the Swift app); no Dart change.

## A0 — Decision and audio proof (`A0.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | ADR-019, README line, CLAUDE.md Android section | PASS | `A0.md` row 1 (`docs/architecture.md` ADR-019) |
| 2 | miniaudio grants the unprocessed preset and opens the external microphone by device id | PASS | `A0.md` row 2 (vivo V2338 with the external microphone, 1 Dec 2026, `A0/vivo-V2338-2026-12-01.log`) |
| 3 | external microphone over USB-C delivers 48 kHz with no resampling; channel stated | OPEN | 48 kHz, resampler 0 read on the vivo (1 Dec 2026); the channel line needs the spike with the external microphone |
| 4 | Dart detector on 2–3 recordings: within 1 ms of Swift, within 7 ms of expected | OPEN | Recordings (PC) + Mac items 1, 2 |
| 5 | Recordings played at the phone, live with the external microphone: within 7 ms | OPEN | Phone: section 3 (spike) |
| 6 | One hour of capture: lost samples 0, lag under 100 ms | OPEN | Phone: checklist row 10 (spike hour) |
| 7 | Start beep from the phone speaker with the external microphone plugged in | OPEN | Phone: section 3 |
| 8 | minSdk and miniaudio version fixed and recorded | PASS | `A0.md` row 8 (`docs/android/packages.md`) |
| 9 | Go / no-go written by the owner | OPEN | Owner, after rows 2–7 |

## A1 — Foundation and design system (`A1.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | `flutter analyze` clean in the whole workspace | PASS | `A1/ci-local.log` |
| 2 | CI green on a clean checkout, including the APK build | PASS | GitHub run 46241878760 |
| 3 | Debug APK installs and opens the gallery | PASS | `A1.md` row 3 (emulator) |
| 4 | Every Swift token has a Dart twin with the same value | PASS | `token_test.dart`, 111 of 111 |
| 5 | Gallery screenshots light/dark, 360/700/1200 dp, 200 % text | PASS | `A1/gallery-*.png` |
| 6 | Contrast of text tokens ≥ 4.5:1 | PASS | `contrast_test.dart` |
| 7 | Hard-coded-value check runs in CI and passes | PASS | GitHub run 46241878760, line 359 |
| 8 | Every package in `packages.md` with its audit | PASS | `docs/android/packages.md` |

## A2 — Round logic (`A2.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | All six fixture files pass, read in place | PASS | `A2.md` row 1 (`+81`) |
| 2 | Every Swift `TrapCoreTests` test has a Dart twin and passes | PASS | `trap_core/test/gate_test.dart` (Swift side: 48 of 48 pass, Mac 29 Nov 2026, `A2/mac-swift-trapcore.log`) |
| 3 | `RoundSession` phases, quota guard, NO TARGET, undo tested | PASS | `round_session_test.dart` |
| 4 | `trap_core` imports only `dart:` core libraries | PASS | `A2.md` row 4 |
| 5 | CSV byte-identical to the fixture | PASS | `document_and_export_test.dart` |
| 6 | Line coverage ≥ 90 % | PASS | 99.9 % (`A2.md` row 6; every `ci.sh` run) |
| 7 | `dart analyze` clean; public API documented | PASS | `A2.md` row 7 |
| 8 | CI runs these tests | PASS | GitHub run 46241878760, lines 1252 and 1273 |

## A3 — Storage (`A3.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | Every Swift `TrapDataTests` test has a Dart twin; all pass | PASS | `A3.md` row 1 (Swift side: 9 of 9 pass, Mac 29 Nov 2026, `A3/mac-swift-trapdata.log`) |
| 2 | `saveMany` with one bad round in 50 writes nothing | PASS | `dart_only_test.dart` |
| 3 | A Swift-made backup restores and re-exports field for field | PASS | `A3.md` row 3 (Mac 30 Nov 2026, Session 5: `Tools/backup-fixtures/swift-app-demo-2026-11-30.json`, `A3/mac-item7-swift-backup.log`) |
| 4 | A Dart backup passes the Swift importer's rules | PASS | ported validator; confirmed by the Swift code and the Swift app, Mac 30 Nov 2026 (`A3/mac-item8a-swift-restore.log`, `A3/mac-item8b-restore.png`) |
| 5 | 2,000 rounds: first page < 50 ms, search < 100 ms on a mid-range phone | OPEN | Phone: section 3 (storage timing build) |
| 6 | Malformed and hostile imports sanitised, never crash | PASS | `dart_only_test.dart`, 30 files |
| 7 | Database in app-private storage; backup choice written | PASS | `A3.md` row 7 (excluded) |
| 8 | Schema migration v1 → v2 | PASS | `migration_test.dart` |

## A4 — Timer engine (`A4.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | Regression runner: every fixture within 1 ms of Swift, 7 ms of expected | OPEN | recordings (PC), Mac items 1, 10 |
| 2 | Runner in CI, fails the build on any difference | OPEN | a fixture and one CI run |
| 3 | Ported `ShotTimerTests` all pass | OPEN | 17 of 18; the 18th is row 1 (Swift side: 16 pass, the same test and the print test skip, Mac 29 Nov 2026) |
| 4 | Live with the external microphone: fixtures played back within 7 ms | OPEN | Phone: section 3 (timer check build) |
| 5 | Unplug / plug while timing: line, fallback, recovery | OPEN | Phone: checklist row 5 |
| 6 | Incoming call: clean stop, resumes on demand | OPEN | Phone: checklist row 6 |
| 7 | Forced stall: watchdog within 1 s, three times, then error | OPEN | Phone: section 3 |
| 8 | One hour: lost samples 0, battery drop < 10 % | OPEN | Phone: checklist row 10 |
| 9 | `.m4a` mono 48 kHz 128 kbit/s, plays on iPhone, re-timed within 1 ms | OPEN | Phone: section 3 + iPhone |
| 10 | Background: capture stops, no microphone indicator | OPEN | Phone: checklist row 7 |
| 11 | Detection never on the UI isolate; jank changes no time | PASS | `isolate_test.dart` |
| 12 | Audio check line: device, rate, channel, mode, tested or not | PASS | `A4/emulator-audio-check-line.png` |

## A5 — App shell, Home, Record, Timer (`A5.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | `RecordFlowTests` and `TimingFlow` tests have Dart twins and pass | PASS | `app/test/gate_test.dart` (Swift side: 41 of 41 pass, Mac 29 Nov 2026, `A5/mac-swift-trapapp.log`) |
| 2 | Range flow on the phone | OPEN | Phone: section 3 (video) |
| 3 | Skip, Re-time, Undo, NO TARGET as in 7.0.7 | PASS | `timing_flow_test.dart` |
| 4 | Station order and 2 R / 1 S / 2 L enforced | PASS | `timing_flow_test.dart` |
| 5 | Integration test: 25 targets in demo mode | PASS | `A5/integration-*.log` (emulator, as the row asks) |
| 6 | Kill at target 13 → resumes (Samsung and one other brand) | OPEN | Phone: checklist row 13 |
| 7 | One real round on a range, Android and iPhone within 7 ms | OPEN | the range |
| 8 | Layouts 360 / 600 / 1100 dp, 200 %, light, dark | OPEN | Phone: section 3 |
| 9 | TalkBack labels on Record and Timer | OPEN | Phone: checklist row 17 |
| 10 | No frame over 16 ms during meter updates | OPEN | Phone: checklist row 14 (profile) |

## A6 — Rounds, Analysis, Schemes, Finals, exports (`A6.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | Rounds on `fetchSummaries`; 2,000 rounds scroll, first screen < 50 ms | OPEN | Phone: checklist row 11 (the 2,000-round file now exists: `trap_data/tool/make_library.dart`) |
| 2 | CSV byte-identical to the Swift export | PASS | owner's decision 20 Nov 2026; confirmed on the Mac 29 Nov 2026 (the Swift CSV equals the fixture, Mac item 14) |
| 3 | JSON export re-imports to the same round | PASS | `library_test.dart` |
| 4 | Scorecard and analysis PDFs: text, fonts, A4 | PASS | `A6/pdf-file-check.txt`, owner's reading |
| 5 | Analysis numbers equal the fixture | PASS | owner's decision 20 Nov 2026 (one cell; the Swift app shows the same 0.768, Mac 29 Nov 2026, item 17) |
| 6 | PDF and PNG beside the iOS exports | PASS | compared on the Mac 29 Nov 2026 (`A6/exports/ios/`): all same; the Android Finals analysis BY TRAP card, once cut at the page bottom, now runs on between rows and matches iOS (`A6/finals-by-trap-compare.txt`) |
| 7 | 10 schemes × 15 machines | PASS | `a6_screens_test.dart` |
| 8 | Finals: tests pass, scorecard exports | PASS | `documents_test.dart` |
| 9 | File names stripped; CSV formula-safe | PASS | `documents_test.dart`, `library_test.dart` |
| 10 | Tablet and phone layouts, light, dark, 200 % | OPEN | Phone: section 3 |
| 11 | Share sheet and file import on the phone | OPEN | Phone: checklist row 18 |

## A7 — Sign-in, Settings, platform (`A7.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | Ported auth, settings, weather, platform tests pass | PASS | `A7/a7-tests.log`, `A7/app-auth-gate-tests.log` (Swift side: all pass, PBKDF2 equal to CommonCrypto, Mac 29 Nov 2026, `A7/mac-swift-a7.log`) |
| 2 | Account round trip; zero requests | OPEN | Phone: section 3 (PCAPdroid) |
| 3 | Cold start in airplane mode, no dialog | OPEN | Phone: section 3 (video) |
| 4 | Only Open-Meteo, only after a weather action | OPEN | Phone: section 3 (PCAPdroid) |
| 5 | Data Saver: no automatic fetch; manual works; failure a line | OPEN | Phone: checklist row 16 |
| 6 | No permission at launch; each at first use | OPEN | Phone: section 3 (video) |
| 7 | Backup → uninstall → install → restore | OPEN | Phone: checklist row 12 |
| 8 | Unfinished-round reminder fires | OPEN | Phone: checklist row 15 |
| 9 | Release logs carry no round data | OPEN | Phone: section 3 (logcat) |
| 10 | Manifest: only the permissions used, no service | PASS | `A7/release-apk.txt`; again in A8 (`A8/release-run.log`) |
| 11 | Support bundle: device, build, audio, storage, no personal data | PASS | `A7/support-bundle-emulator.txt` |
| 12 | Every Swift Settings row exists and works | PASS | `A7.md`, 44 of 44 |

## A8 — Device certification and release build (`A8.md`)

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | Checklist 18 of 18 on each listed phone with the external microphone | OPEN | Phone day; `docs/android/device-checklist.md` |
| 2 | Regression fixtures live on each listed phone, within 7 ms | OPEN | recordings + phone day |
| 3 | A phone off the list shows "not tested for timing" and works | OPEN | test passes on this PC (`A8/trap-audio-tests.log`); the screenshot on a phone: checklist row 3 |
| 4 | Signed APK/AAB from a clean checkout with one command | PASS | `A8/release-run.log` (throwaway key) |
| 5 | Release build passes the A5 integration test and a manual round | OPEN | profile-mode run here (`A8.md` row 5); manual round on the phone |
| 6 | Cold start < 2 s on the reference phone; APK size recorded | OPEN | size recorded (`A8.md` row 6); cold start: checklist row 14 |
| 7 | iPhone backup → Android → iPhone: identical | OPEN | iPhone + phone (section 3); Mac items 7, 8 |
| 8 | No secrets or keystore in the repository | PASS | `A8/secrets-check.log` |
| 9 | Gate records A0–A7 complete with no open row | OPEN | 34 open rows in A0–A7 above (1 Dec 2026) |
| 10 | Owner's sign-off after a practice day | OPEN | the range |

## A9 — Google Play (optional; not started)

The plan gives these as one sentence; numbered here in its order. **Not started**, on the owner's decision.

| # | Row | State |
|---|---|---|
| 1 | Data-safety answers match the manifest and the A7 traffic capture | not started |
| 2 | Pre-launch report: no crash, no accessibility blocker | not started |
| 3 | Closed test completed, every tester issue answered | not started |
| 4 | Production release approved | not started |
| 5 | Crash-free sessions > 99.5 % after two weeks | not started |

## D0 — Desktop decision and audio proof (`D0.md`)

Started 20 Nov 2026 before A8 closed, on the owner's instruction. `trap_audio.dll` compiles with MSVC and captures
from the PC microphone (`D0/windows-probe.log`): shared mode correct, exclusive mode delivers about 1.48x too many
frames, so the app uses shared mode. The Flutter Windows build works: 122 s on the PC microphone, 0 lost, lag max
20 ms (`D0/app-autorun-120s.log`).

| # | Row | State | Proof / what closes it |
|---|---|---|---|
| 1 | ADR-020; minimum Windows version and installer format | PASS | `docs/architecture.md` ADR-020 (Windows 10 22H2 / 11 x64; Inno Setup per-user, signed) |
| 2 | miniaudio opens the external microphone by device id over WASAPI | OPEN | works by key with the PC microphone; the external microphone (`D0.md` step 3) |
| 3 | 48 kHz, no resampling; channel stated | OPEN | PC microphone: 48000, resampler 0, 47,792 frames/s measured; the external microphone line |
| 4 | Windows audio enhancements off (raw mode) or stated | OPEN | miniaudio raw patch written and built (21 Nov); run it with the external microphone plugged in (`D0.md` row 4) |
| 5 | Regression fixtures: same times as Android to the sample, within 7 ms | OPEN | recordings (runner ready: `dart run tool/regress.dart`) |
| 6 | Fixtures played at the PC, live with the external microphone | OPEN | recordings + external microphone |
| 7 | One hour of capture; the background rule written | OPEN | rule written in ADR-020; the hour on the PC |
| 8 | Start beep from the PC speakers with the external microphone in | OPEN | owner's check |
| 9 | Go / no-go by the owner | OPEN | owner, after rows 2–8 |

## D1 — The app on desktop (not started)

| # | Row | State |
|---|---|---|
| 1 | Every package's tests pass on Windows | not started |
| 2 | A5 integration test on the Windows build | not started |
| 3 | One 25-target round timed on the PC with the external microphone | not started |
| 4 | Window sizes and 200 % text, light and dark | not started |
| 5 | Range flow by keyboard only | not started |
| 6 | Android → Windows → Android backup; an iPhone backup restores | not started |
| 7 | CSV identical; PDF text; scorecard prints | not started |
| 8 | Account round trip; hash in Windows protected storage | not started |
| 9 | Only Open-Meteo; usable offline | not started |
| 10 | Nothing asked at launch; microphone off is a line | not started |
| 11 | external microphone unplug, lock, sleep follow the D0 rule | not started |
| 12 | No Windows-only code outside the three places; Android still passes A8 | not started |

## D2 — Desktop certification and installer (not started)

| # | Row | State |
|---|---|---|
| 1 | Release build passes the D1 integration test and a manual round | not started |
| 2 | Regression fixtures live on the owner's PC | not started |
| 3 | Installer from a clean checkout with one command; update and uninstall | not started |
| 4 | Installed on a PC without Flutter or Visual Studio | not started |
| 5 | An untested PC shows the line and works | not started |
| 6 | Cold start < 2 s; installer size | not started |
| 7 | No certificate, key or secret in the repository | not started |
| 8 | D0 and D1 complete | not started |
| 9 | Mac items listed | not started |
| 10 | Owner's sign-off after a practice day | not started |

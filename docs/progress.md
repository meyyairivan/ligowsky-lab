# LIGOWSKY LAB — progress tracker

One line per deliverable, updated with every commit that changes one. Plan and exit gates: `docs/phases/`.
Legend: ✅ done and verified in CI · 🟡 built and unit‑tested in CI; the gate's device, range or Mac check still to do ·
🔨 in progress · ⏳ waiting on the owner (recordings, iPhone, range, Mac, Apple account) · ⬜ not started.

*Last updated: 23 December 2026*

> **7 December 2026.** The break-distance timing offset defaults to 149 ms in both apps (ADR‑025, on the delay-time branch); break distances come out about 3 m shorter. TrapCore `swift test` and the Flutter tests pass.
> Shot times are now shown less the timing offset, call‑to‑shot minus the offset, on the Timer, Record, scorecard and
> Analysis in both apps (ADR‑026); stored times and the export formats are unchanged.

> **State on 1 December 2026 (owner).** Both apps are complete and free (ADR‑024: nothing sold, no store library in
> either build, Analysis open to everyone). The owner checked the Android app on a real phone and reports it working.
> The iPhone + external microphone, range and App Store rows below stay ⏳: the owner runs the real‑phone checks later, starting from
> the 1.0.0 (1) development build made on the Mac today.

> **Correction (22 October 2026, `d4852de`).** Until this commit the iOS CI job could not fail: `xcodebuild | xcpretty`
> ran without `pipefail`, so a step passed whatever xcodebuild did. Everything that only that job checked (the app build;
> TrapPlatform, ShotTimer, TrapReports and TrapApp tests) was re‑verified by run 39807963273 on `b7543a8`: the app build and all package tests pass. Golden
> fixtures and `swift test` for TrapCore, TrapData and TrapWeather were always real.

## Verification available

| Where | What it can prove |
|---|---|
| GitHub Actions (macOS runners) | compiles every package and the app; unit and simulator tests; golden fixtures |
| Owner's iPhone + External microphone | timing, receiver behaviour, battery, kill‑and‑resume, real‑range round |
| A Mac with Xcode | SwiftUI previews, Instruments, archive and App Store submission; driven by `/mac-build`, `/mac-device`, `/mac-release` (phase map: `.claude/skills/mac-build/reference/phase-map.md`) |

## Phase 0 — Discovery and decisions ✅

| Deliverable | State |
|---|---|
| Plan, decisions, ADR‑001…016, design system, engineering docs, App Store checklist | ✅ |

## Phase 1 — Foundation

| Deliverable | State |
|---|---|
| Repository on GitHub, CI and release workflows | ✅ |
| CI green on `main` (fixtures, `swift test`, simulator build and tests) | ✅ |
| CI failure lines published as annotations (logs need sign‑in) | ✅ |
| `TrapDesign` tokens, components, breakpoints | ✅ |
| Design preview rendered light and dark | ✅ rendered light, dark and AX3 on the Mac, 2026‑11‑02 and again 2026‑11‑16 (section-label overlap at AX3 fixed), see `docs/mac-sessions/2026-11-02.md` and `2026-11-16.md` |

## Phase 2 — Domain core (`TrapCore`) ✅

| Deliverable | State |
|---|---|
| All golden fixtures pass; `RoundSession` tests; no UI or storage imports | ✅ |
| `JSText.fixed` (JavaScript `toFixed` rounding) | ✅ |

## Phase 3 — Local store (`TrapData`)

| Deliverable | State |
|---|---|
| Repositories, summaries, filters, paging, `saveMany` rollback, backup, importer | ✅ |
| Unencodable rounds throw `RoundDocumentError` instead of crashing | ✅ |
| 2,000 rounds: first list screen < 50 ms on an iPhone 12 | ⏳ iPhone |

## Phase 4 — Shot timer (`ShotTimer`)

| Deliverable | State |
|---|---|
| Detector and recorder byte‑identical to the app; `TimerSession` replaces `MicBridge` | ✅ |
| `ShotTimerTests` run in CI | ✅ |
| External microphone as reference receiver: recognised, preferred under System default, named on the check line | ✅ |
| Port name of the External microphone confirmed on a device | ⏳ iPhone + external microphone |
| Detector regression recordings (9 range videos, 18 Oct mic test) with expected times | ⏳ owner; intake with `/detector-fixtures` (`Tools/detector-fixtures/`) |
| `FileAnalyzer` ("Time a recording"), `DetectorFixture`, `DetectorRegressionTests` (skips until fixtures exist; synthetic call-and-shot test always runs) | 🟡 |
| Device checks: plug/unplug, call, Low Power Mode, 1 h < 10 % battery | ⏳ iPhone + external microphone |

## Phase 5 — Record and Timer screens

| Deliverable | State |
|---|---|
| `TrapReports` built and tested in CI | ✅ |
| Local packages linked into the Xcode project (`TrapApp`, ADR‑017) | ✅ |
| Native app root replaces the WebView | ✅ |
| `RecordModel`, `TimingFlow` (7.0.7 range flow), lifecycle, kill‑and‑resume | 🟡 |
| Record screen | 🟡 Mac simulator verified 2026‑11‑02 (iPad portrait layout fixed); device and VoiceOver checks open |
| Timer screen | 🟡 Mac simulator verified 2026‑11‑02 (screen only, no timing); device checks open |
| iPhone tabs, iPad split, keyboard, VoiceOver, Dynamic Type | 🟡 tabs and iPad split verified in the simulator 2026‑11‑02; Dynamic Type at AX3 checked in the simulator; iPad sidebar title fixed in light mode 2026‑11‑16 (iPad Pro 13‑inch only); keyboard, VoiceOver and Split View open |
| Range flow tested through a scripted timer (`RecordFlowTests`; `LIGOWSKYUITests` on screen through `DemoTimer -uitest`, accessibility identifiers `screen.element.name`) | 🟡 `ui-test` passes on the Mac 2026‑11‑02 and 2026‑11‑16 (RecordFlowUITests 3/3) |
| Full round on a real range; kill‑and‑resume on device | ⏳ range |

## Phase 6 — Rounds, Analysis, Schemes, exporters

| Deliverable | State |
|---|---|
| Rounds list (search, chips, paging, delete with undo, iPad master‑detail) | 🟡 Mac simulator verified 2026‑11‑02; device checks open |
| Analysis (tiles, trends, tables, trap analysis) | 🟡 Mac simulator verified 2026‑11‑02; AX3 headers and tiles fixed |
| Analysis report as in 7.1.1 (results ring, direction, station, through the round, conditions, top lost, hit rate by trap, by-trap and by-station tables, breaks from above, height and distance, break histogram, timing), round filter (all, latest N, one round), Analysis PDF (`AnalysisPDFExporter`) | 🟡 Mac simulator verified 2026‑11‑13; built from the owner's 7.1.1 PDF, not golden‑tested (no 7.1.1 source in the repo); unit tests in `AnalysisReportTests` |
| Schemes table | 🟡 Mac simulator verified 2026‑11‑02 (cell wrap fixed); AX3 headers fixed |
| Exports through `ExporterFactory` and the share sheet, temp files removed | 🟡 |
| Performance gates on device | ⏳ iPhone |

## Phase 7 — Settings, data, platform

| Deliverable | State |
|---|---|
| Settings, Data, About screens | 🟡 Mac simulator verified 2026‑11‑02; device checks open |
| Lifecycle, power, network, reminder, MetricKit wired | 🟡 |
| `Web/`, Supabase and hybrid Swift files deleted; 7.0.7 page kept only as the golden reference in `Tools/golden/reference/` | ✅ |
| Backup → reinstall → restore on device | ⏳ iPhone |

## Phase 8 — Release

| Deliverable | State |
|---|---|
| Version 1.0.0 build 1 in the project (decision V2, the same number as Android; was 8.0.0) | ✅ 2026‑12‑01, `WhatsNewTests` green |
| Privacy manifest matches the APIs used (UserDefaults, file timestamps, disk space) | ✅ |
| Review notes match the native test path; NO TARGET bar 56 pt | ✅ |
| Privacy policy and support pages (`docs/privacy.md`, `docs/support.md`) | ✅ |
| Tag `v1.0.0-b1` on the commit that is uploaded to TestFlight (version 1.0.0, decision V2, 1 Dec 2026) | ⏳ first upload |
| App Store Connect API key and secrets for `release.yml` | ⏳ Apple Developer account |
| TestFlight internal, then external (three shooters, three range sessions) | ⏳ owner |
| Screenshots, privacy answers, review notes, submission | ⏳ owner + Mac |
| No sign-in wall: optional profile, Erase all data, an account kept as the profile (ADR‑021, mac-notes 25) | 🟡 built and tested on the Mac, 2026‑11‑29 (`ProfileTests`, simulator); upgrade from a signed-in build not driven on the simulator |
| "What's new" (ADR‑022, mac-notes 26) | 🟡 built and tested on the Mac, 2026‑11‑29 (`WhatsNewTests`, simulator) |
| New LIGOWSKY Lab logo: splash and sign-in mark (light and dark) and every report header (scorecard, analysis, finals analysis, final scorecard), both apps | ✅ 2026‑12‑01, `bee5d63`; TrapReports and trap_reports tests green |
| Development build 1.0.0 (1) for the owner's iPhone (`build/phone/ios/export/LIGOWSKY.ipa`, not in git) | ✅ archived and exported 2026‑12‑01; installing and checking it on the phone ⏳ owner |
| ~~Premium with StoreKit 2 (ADR‑023, mac-notes 27)~~ | removed 2026‑12‑01: the app is free (ADR‑024); `TrapStore`, the paywall, the Analysis lock and `LIGOWSKY.storekit` deleted on branch `free-app` |

## Phase 9 — Operate

| Deliverable | State |
|---|---|
| MetricKit service levels, support bundles, regression run per iOS beta | ⬜ after release; procedure written: `/operate` with the `support-triage` agent |

## Log

| Date | Commit | Change |
|---|---|---|
| 2026‑10‑22 | `d231a62` | CI publishes failure lines as annotations |
| 2026‑10‑22 | `d3dd287` | TrapCore: `toFixed` rounding fixed, CI TrapCore green |
| 2026‑10‑22 | `a769e74` | TrapData: NaN crash and test fixed; whole CI green |
| 2026‑10‑22 | `e268864` | Docs record the green CI |
| 2026‑10‑22 | `2aa796f` | ShotTimer: External microphone preferred; ShotTimer tests in CI |
| 2026‑10‑22 | `3964ab8` | TrapReports tested in CI; this tracker |
| 2026‑10‑22 | `27f40f5` | `TrapApp` package linked into the Xcode project (ADR‑017); hybrid sources out of the target |
| 2026‑10‑22 | `31cd9c7` | Native Record, Timer, Rounds, Analysis, Schemes, Settings; `TimingFlow`; CI green |
| 2026‑10‑22 | `e4375cf` | Phase 7 clean break: web app and hybrid sources deleted; README for the native app |
| 2026‑10‑22 | `77aed18` | Phase 8 code side: 8.0.0 (1), review notes, privacy and support pages |
| 2026‑10‑22 | `c0e247f` | Demo mode and screenshot workflow (`screenshots` branch) |
| 2026‑10‑22 | `d4852de` | CI corrected: simulator steps fail when xcodebuild fails |
| 2026‑10‑22 | `b7543a8` | First fully verified run: app build and every package test green; ink panel and tile fixes |
| 2026‑11‑29 | `780b0c6` | Mac Session 4: P1, P2, P3 in the Swift app (no sign-in wall, What's new, Premium with StoreKit 2) |
| 2026‑12‑01 | `2b077d2` | Premium and StoreKit removed; the app is free (ADR‑024) |
| 2026‑12‑01 | `bee5d63` | LIGOWSKY Lab logo in both apps and every report header |
| 2026‑12‑01 | — | iOS version 1.0.0 (1) (decision V2, mac-notes item 29); development build for the owner's iPhone |
| 2026‑12‑23 | — | iOS 1.0.1: Finals like Training and Competition: weather on the scorecard, Weather button, scorecard on the final's page; its button goes to Record, and on iPad the page closes with the place. Package tests green, iPhone and iPad simulators |
| 2026‑12‑23 | — | Android (still 1.0.0+3): the same three Finals changes, with the Dart twins of the new Swift tests. All Flutter tests green, checked on the emulator with real weather, not on a phone |
| 2026‑12‑23 | — | Android 1.0.1 (4) prepared: version, What's new, neutral names in the store pictures, two lines of the release script, store description and release notes. All Flutter tests green, no release build, nothing sent |

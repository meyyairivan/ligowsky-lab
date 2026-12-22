# Mac list — what the Android and desktop work leaves for the Mac

Owner's instruction, 20 Nov 2026: *"We can have whatever related to Mac at the end. First we will finish for Android
app and Desktop app (keep the notes separately for Mac need wherever possible)."*

So no Android or desktop phase waits for a Mac. Anything that needs one is written here instead, with the phase it
came from, and is done in one Mac session at the end. Every phase session adds its own Mac items to this file and
points to it from its gate record.

| # | From | What needs the Mac | Why only a Mac can do it | How, when the time comes | Done |
|---|---|---|---|---|---|
| 1 | A0, gate row 4 (second half) | Compare the Dart detector with the Swift detector on the same recordings: every call-to-shot time within 1 ms | `AudioDetector.swift` uses AVFoundation and only runs on Apple systems | Steps below | ☐ |
| 2 | A0, A4 | Compile the Swift test `testPrintTimesForAndroidComparison` (written in A0; in A4 its WAV folder became `ligowsky_flutter/build/wav` and it gained the line `A4 <wav> targets <n> rejects <n>`) in `Packages/ShotTimer/Tests/ShotTimerTests/DetectorRegressionTests.swift` | It was written on Windows and has never been compiled | `cd Packages/ShotTimer && swift build --build-tests`; fix what the compiler reports in that one test only | ☑ 29 Nov 2026 (Session 3): compiles with no change and runs; skipped with no WAV; on a temporary synthetic WAV it prints its `A0` and `A4` lines and the Dart runner gives the same times (`docs/android/gates/A4/mac-swift-shottimer.log`) |
| 3 | Desktop (D0–D2) | Build, run and certify the **macOS** desktop app: capture through Core Audio, the three plugin jobs for macOS, the Keychain, signing and notarisation, the same gate rows as D0–D2 | A macOS build can only be made and signed on a Mac | After D2: `flutter create --platforms=macos` on the app, then repeat the D0, D1 and D2 gate rows on the Mac and record them as `docs/android/gates/D0-macos.md` and so on | ☐ |
| 4 | A1, owner's decision 20 Nov 2026 | Compile and look at the two Record panel number colours changed in `Packages/TrapDesign/Sources/TrapDesign/BWColor.swift`: `targetNumber` light `0xB45309` (was `0xD97706`), `stationNumber` light `0x047857` (was `0x059669`) | The Swift package only builds on a Mac; the edit was made on Windows | `/mac-build`, then open Record and Finals in light mode and check "TARGET n · STATION n" on the card; dark mode is unchanged | ☑ 29 Nov 2026: Record light and dark, iPhone and iPad (`docs/mac-sessions/2026-11-29.md`); Finals uses the same two tokens (`FinalsScreen.swift:166`) |
| 5 | A2 | Run the Swift `TrapCoreTests` (48 tests) and write the result beside the Dart result in `docs/android/gates/A2.md` | The Dart twins were ported from the Swift tests by reading them; the Swift side cannot run on Windows, so "both pass on the same fixtures" is only half shown | `cd Packages/TrapCore && swift test 2>&1 \| tail -5`; expect 48 tests, 0 failures. If a Swift test fails, the Swift is wrong or the port copied a wrong expectation: compare with the Dart twin of the same name in `ligowsky_flutter/packages/trap_core/test/` | ☑ 29 Nov 2026 (Session 3): 48 tests, 0 failures (`docs/android/gates/A2/mac-swift-trapcore.log`, A2 row 2) |
| 6 | A2 | Check three things the Dart port takes from reading Swift, not from a fixture: (a) `JSText.number(0.00001)` is `"1e-5"` and `JSText.number(9007199254740992)` is `"9007199254740992.0"`; (b) the JSON that `JSONEncoder` writes for a `FinalsRound`; (c) the JSON it writes for `BreakSettings` | No golden fixture covers them (finals and settings never enter document v2), and the answer depends on Swift's own number printing and its synthesized `Codable` | Steps below | ☑ 29 Nov 2026 (Session 3): A2a, A2b and A2c are what the Dart side expects; no Dart change (`docs/android/gates/A2/mac-swift-trapcore.log`) |
| 7 | A3, gate row 3 | Make a backup file with the **Swift** app and put it in `Tools/backup-fixtures/` | Only the Swift app writes it, and it only runs on an iPhone or the iOS simulator | Steps below | ☑ 30 Nov 2026 (Session 5): demo library of the Swift app on the simulator (15 rounds, one with a hand-typed note, 7 finals, one recorded by hand) backed up from Settings → `Tools/backup-fixtures/swift-app-demo-2026-11-30.json`; `flutter test --tags swift-backup` → `All tests passed!`, no difference, no Dart change (`docs/android/gates/A3/mac-item7-swift-backup.log`, A3 row 3) |
| 8 | A3, gate row 4 ("confirmed on the Mac") | Restore a backup **made by Dart** with the Swift code and with the Swift app | The Dart side is checked by the ported validator only; whether Swift itself accepts the file can only be seen where Swift runs | Steps below | ☑ 30 Nov 2026 (Session 5): (a) the temporary Swift test passed (`12 added, 0 replaced, 0 already present. 1 with values to check.`, `r6abc` by design; finals `fdart1` Gold 26, `fdart2` out after 15), then removed (`A3/mac-item8a-swift-restore.log`); (b) the app's restore said `12 added, 0 replaced, 0 already present. 1 with values to check. 2 finals added.`, Rounds 12, Finals 2 (`A3/mac-item8b-restore.png`, `mac-item8b-finals.png`). Its Swift re-export, `Tools/backup-fixtures/dart-made-through-swift.json`, also passes the Dart comparison and is committed (owner's yes) |
| 9 | A3, gate row 1 | Run the Swift `TrapDataTests` (9 tests) and write the result beside the Dart result in `docs/android/gates/A3.md` | The Dart twins were ported by reading the Swift tests; SwiftData does not run on Windows | `xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test -only-testing:TrapDataTests 2>&1 \| tail -15` (or `/mac-build` stage 3 for TrapData); expect 9 tests, 0 failures | ☑ 29 Nov 2026 (Session 3): 9 tests, 0 failures (`swift test`; `docs/android/gates/A3/mac-swift-trapdata.log`, A3 row 1) |
| 10 | A4, gate row 1 (the 1 ms half) | Run the Swift detector over every regression recording and save its lines as `Tools/detector-fixtures/swift-times.txt` | The same reason as item 1, now for all recordings and with the counts of targets and rejects | Item 1 below, which A4 rewrote for the new runner; items 1 and 10 are one piece of work | ☐ |
| 11 | A4, gate row 3 | Run the Swift `ShotTimerTests` (18 tests in three files) and write the result beside the Dart result in `docs/android/gates/A4.md` | The Dart twins were ported by reading the Swift tests; AVFoundation does not run on Windows | `xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test -only-testing:ShotTimerTests 2>&1 \| tail -25` (or `/mac-build` stage 3 for ShotTimer); expect 18 tests, 0 failures, with `testEveryFixtureMatchesWithinTolerance` running, not skipped, once the recordings are there | ☑ 29 Nov 2026 (Session 3): 18 tests, 16 pass, 2 skipped (no recordings, no WAVs), 0 failures (`docs/android/gates/A4/mac-swift-shottimer.log`, A4 row 3); run again once the recordings are there (item 1) |
| 12 | A5, gate row 1 | Run the Swift `TrapAppTests` (41 tests in five files; the 20 of `RecordFlowTests`, `TrapAppTests`, `DemoModeTests`, `MachineLabelTests` and `HomeStatsTests` are the ones with Dart twins) and write the result beside the Dart result in `docs/android/gates/A5.md` | The Dart twins were ported by reading the Swift tests; SwiftUI and SwiftData do not run on Windows | `xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test -only-testing:TrapAppTests` | ☑ 29 Nov 2026 (Session 3): 41 tests, 0 failures (`docs/android/gates/A5/mac-swift-trapapp.log`, A5 row 1) |
| 13 | A5, the range flow | Look at one Swift behaviour the Dart port changed, and decide whether Swift should follow: in `RecordModel.handle`, `.restarted` re-arms only when `flow.phase == .armed`. If the audio engine is rebuilt between a call and its shot (receiver pulled out, watchdog), the flow stays in `.timing`, and `TimingFlow.changed` does nothing while it is in `.timing`, so the target is not listened for again until Time T#, NO TARGET or Arm is tapped. The Dart flow re-arms from `timing` too (`TimingFlow.restarted`, test "a rebuilt capture is armed again, also between call and shot") | It is a question about the iOS app on a device: pull the External microphone out between call and shot and see what the Timer says | On the iPhone with the receiver: Start timer, call, pull the receiver before the shot, put it back. If the status line stays "1st shot … Waiting for a 2nd shot." or the timer never arms again, port the three lines of `TimingFlow.restarted` to Swift with a test | ☐ |
| 14 | A6, gate row 2 (accepted by the owner on 20 Nov 2026; this is the confirmation, it no longer holds the gate) | Show that the **Swift** CSV export is the golden CSV: run `swift test --filter testBreakPerTargetAndCSVMatchWebApp` in `Packages/TrapCore`, or export the seven fixture rounds from the Swift app and compare the files | The golden CSV in `rounds.json` is the 7.0.7 page's output. The Dart export equals it byte for byte (gate A6 row 2); that the Swift export equals it too is a Swift test, and Swift only runs on a Mac | `cd Packages/TrapCore && swift test --filter testBreakPerTargetAndCSVMatchWebApp`; write the result into `docs/android/gates/A6.md`, row 2 | ☑ 29 Nov 2026 (Session 3): passed (A6 row 2) |
| 15 | A6, gate row 6 | Make the iOS exports for the side-by-side check: scorecard PNG and PDF, analysis PDF, finals scorecard, all demo reports | Only the Swift app draws them | In `Packages/TrapReports`: `REPORT_PREVIEW_DIR=<folder> swift test` (writes `scorecard-preview.png/.pdf`, `analysis-preview.pdf`, `finals-scorecard.pdf` from the same rounds as the Dart previews). In `Packages/TrapApp`: `REPORT_EXPORT_DIR=<folder> swift test --filter testWriteAllAnalysisPDFs` (16 PDFs with the same names as `docs/android/gates/A6/exports/all-reports/`). Put them beside the Android files and fill the check list of gate A6 row 6 | ☑ 29 Nov 2026 (Session 3): the four previews and the 16 PDFs are in `docs/android/gates/A6/exports/ios/`; the comparison is in A6 row 6 |
| 16 | A6 | Run the Swift `TrapReportsTests` (8 tests) and `ReportExportRun` (1 test) and write the result beside the Dart result in `docs/android/gates/A6.md` | The Dart twins were ported by reading; that the Swift tests pass today was not shown | `cd Packages/TrapReports && swift test`; `cd Packages/TrapApp && REPORT_EXPORT_DIR=/tmp/reports swift test --filter ReportExportRun` | ☑ 29 Nov 2026 (Session 3): `TrapReportsTests` 8 of 8, `ReportExportRun` 1 of 1 with the folder set (`docs/android/gates/A6/mac-swift-trapreports.log`, `A5/mac-swift-trapapp.log`) |
| 17 | A6, gate row 5 (accepted by the owner on 20 Nov 2026; this is the confirmation, it no longer holds the gate) (one cell) | See what the Swift app shows as the average first shot of trap 12 for the fixture set "other scheme only" of `analysis.json`: `0.768 s` or `0.769 s` | The 7.0.7 page's average is 0.7685000000000001 and it prints 0.769; Dart adds the same four times to 0.7685 and prints 0.768 (one bit apart; gate A2 compares within 1e-9). Swift adds as Dart does, so it should print 0.768 too, but that was read, not run | In `Packages/TrapCore` add a temporary test: build the report of that fixture set with scheme 7 and print `JSText.fixed(report.trap.traps[11].averageTime!, 3)`. If Swift prints 0.769, the Dart sum order is wrong and trap_core is corrected; if 0.768, the owner decides whether the last digit matters | ☑ 29 Nov 2026 (Session 3): **0.768**, the same as Android; the cause is the round order (oldest first in both apps), not the Dart sum; no Dart change (`docs/android/gates/A6/mac-item17-trap12.log`, A6 row 5) |
| 18 | A6, the Swift app itself | Decide whether Swift should follow two things the Android port does differently: the Finals analysis PDF packs whole cards onto pages (Swift cuts one tall view into page-high slices, through a card if it falls there), and `Exporters.safeFilename("..")` stays `".."` in both (harmless today: every file name starts with LIGOWSKY-) | A change to the Swift app is compiled and tested on the Mac | Read `FinalsAnalysisPDFExporter.render` and `Exporters.safeFilename`; nothing blocks Android | ☐ Owner's decision, asked 29 Nov 2026 (Session 3): the question is in `docs/mac-sessions/2026-11-29.md`, Session 3, "Needs the owner" |
| 19 | A7, gate row 1 (the hash) | Show that Swift's `PasswordHasher` (CommonCrypto `CCKeyDerivationPBKDF`) gives the same bytes as the Dart `Pbkdf2` | The Swift tests carry no PBKDF2 vector; the Dart hash is checked against the published RFC 7914 vectors only (`app/test/auth_test.dart`), and CommonCrypto only runs on Apple systems | Steps below | ☑ 29 Nov 2026 (Session 3): all three hashes equal byte for byte (`docs/android/gates/A7/mac-swift-a7.log`) |
| 20 | A7, gate row 1 | Run the Swift `TrapPlatformTests` (5), `TrapWeatherTests` (4) with `HTTPClientTests` (6), and `AuthRulesTests` (20, in `AuthAndHomeTests.swift`) and write the result beside the Dart result in `docs/android/gates/A7.md` | The Dart twins were ported by reading the Swift tests; the Swift side cannot run on Windows | `cd Packages/TrapPlatform && swift test`; `cd Packages/TrapWeather && swift test`; `xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test -only-testing:TrapAppTests/AuthRulesTests`; expect 5, 10 and 20 tests, 0 failures | ☑ 29 Nov 2026 (Session 3): 5, 10 and 20 tests, 0 failures (`docs/android/gates/A7/mac-swift-a7.log`, A7 row 1). The receiver's name on the iPhone (section "Item 20" below) is a device step, Session 6 |
| 21 | A7, gate row 1 (`testRecordingsStoreAndReport`) | See the text `ByteCountFormatter.string(fromByteCount: 1_048_576, countStyle: .file)` gives | The Swift test compares with the formatter itself; the Dart twin expects `1 MB` (decimal units, no trailing `.0`), read, not run | In a Swift playground or a temporary test print it, and the texts for 0, 512, 17,400, 1,240,000 and 3,450,000,000 bytes; if any differs from `trap_platform_test.dart`, correct `StorageReport.text` in Dart | ☑ 29 Nov 2026 (Session 3): `1 MB`, `Zero KB`, `512 bytes`, `17 KB`, `1.2 MB`, `3.45 GB`, all as the Dart test expects; no Dart change (`docs/android/gates/A7/mac-swift-a7.log`). The light theme and the mobile number fields (section "Item 21" below) are an owner decision, not done |
| 22 | A7, found on the Android emulator | Decide whether the Swift app should follow: the round open at launch keeps the session id it was made with. On a first sign-in Settings → Name is still empty when that round is made, so its id ends in `USR`, not the shooter's initials, until a new round. Android behaves as Swift does (`RecordModel.apply` leaves the round alone in both) | It is a change to the Swift app's behaviour, compiled and tested on the Mac; Android follows Swift | On the iPhone: delete the app, install, create an account, open Record: if the header ends in `USR`, either fill the round's shooter when the account arrives and the round has no target yet (both apps), or leave it | ☐ Owner's decision, asked 29 Nov 2026 (Session 3): the question is in `docs/mac-sessions/2026-11-29.md`, Session 3, "Needs the owner" |
| 23 | A8, gate row 7 | The iPhone ends of the backup round trip: an iPhone backup restored on Android, the Android backup restored on the iPhone, the library identical | The Swift app is installed on the iPhone from the Mac (Xcode signing), and only the Swift app makes and restores the iPhone backup. Same files as items 7 and 8, now through both apps | On the iPhone (`/mac-device` setup): Settings → Back up all rounds; on Android (release APK): create an account, Settings → Restore that file; note the count; Settings → Back up all rounds; on the iPhone: Settings → Restore the Android file. Compare the counts and one round field by field in both apps; save both files and the notes in `docs/android/gates/A8/` and fill A8 row 7 | ☐ |
| 24 | A8, build item 7 | Nothing to build: the Android launcher and notification icons are made from `LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (SHA-256 `433c4862…ad21b58`). If that file changes on the Mac, run `python Scripts/android-icons.py` on any machine with Pillow; `app/test/gate_test.dart` fails until then | Listed so a Mac session that changes the iOS icon knows Android follows it | — | ☐ |
| 25 | P1 (ADR-021, owner 26 Nov 2026), done on Android 27 Nov 2026 | Remove the required sign-in from the **Swift** app: no `AuthGate` in the tree, the optional profile, "Erase all data", an install with an account keeps its name, `AuthAndHomeTests` updated | The Swift packages only compile and test on a Mac; the Android phase did not edit them | Steps below | ☑ 29 Nov 2026 (Session 4): the root shows the shell, `AuthGate` only behind a debug demo flag; Profile, Erase all data, the account kept as the profile; `ProfileTests` 12 Swift twins of `p1_test.dart`; simulator: fresh install opens on Home, name set, Erase all data back to an empty Home. Not done on the simulator: the upgrade from a signed-in build (simulator typing unreliable; covered by the unit tests). Record `docs/mac-sessions/2026-11-29.md` |
| 26 | P2 (ADR-022), done on Android 27 Nov 2026 | "What's new" in the **Swift** app: the built-in text, shown once after a version change, Settings → About → What's new; the news link only when its address is decided | The Swift app only builds on a Mac | Steps in "Item 26" below | ☑ 29 Nov 2026 (Session 4): `WhatsNew.swift` (entry 8.0.0, the iOS MARKETING_VERSION), the page, Settings → About; `WhatsNewTests` 15 twins of `p2_test.dart`; simulator: fresh install no page, 0.9.0 → the page once, relaunch none. News link not built (address undecided) |
| 27 | P3 (ADR-023), done on Android 27 Nov 2026 against a scripted store | Premium in the **Swift** app with StoreKit 2: a `TrapStore` package, the entitlement, the paywall, the lock on Analysis, the Premium card in Settings | StoreKit only compiles and runs on a Mac, and the products are made in App Store Connect; the Android phase did not edit the Swift app | Steps in "Item 27" below | ☑ 29 Nov 2026 (Session 4), code side: `Packages/TrapStore` (StoreKit 2), the paywall, the lock, the Settings card, `LIGOWSKY.storekit` in the scheme; `PremiumTests` 16 twins of `p3_test.dart`, `TrapStoreTests` 6; simulator from Xcode: plans, prices and the 7-day trial from the StoreKit file, a StoreKit test purchase unlocks Analysis. **Open:** step 1 (App Store Connect, owner), the paywall's Terms of Use and Privacy Policy addresses (owner), step 8 (sandbox purchase on the iPhone) — **removed 1 Dec 2026 (ADR-024, the app is free):** `TrapStore`, the paywall, the lock, the Settings section and `LIGOWSKY.storekit` deleted on branch `free-app`; TrapApp 68 tests pass, the app builds |
| 28 | Session 7 (ADR-024, owner 1 Dec 2026) | Credit Open-Meteo where weather is shown, in **both** apps: the free API's data is CC BY 4.0 and needs attribution (a line such as "Weather data by Open-Meteo.com" under the weather fill on Record and in Settings → Weather, and in About) | The Swift half needs a Mac; the Dart half can be done on any machine | Same text and place in `RecordScreen`/`SettingsScreen` (Swift) and `record_screen.dart`/`settings_screen.dart` (Dart), with a test each; no new host or link opener (rule 3) | ☐ open |
| 29 | Session 7 (decision V2, owner 1 Dec 2026) | Set the **Swift** app to version 1.0.0, the same as Android: `MARKETING_VERSION = 1.0.0` in the four build configurations of `LIGOWSKY.xcodeproj/project.pbxproj` (build `CURRENT_PROJECT_VERSION` stays 1), the "What's new" entry `"8.0.0"` in `Packages/TrapApp/Sources/TrapApp/WhatsNew.swift` becomes `"1.0.0"` with the same text as Android's, and its doc comments; then `docs/privacy.md` ("8.0 and later" → "1.0 and later") and ADR‑022's note | The Xcode project and the Swift tests need a Mac | Edit, then TrapApp tests and `/mac-build`; a simulator install that saw 8.0.0 will count 1.0.0 as a change and show "What's new" once (harmless, no shooter has 8.0.0) | ☐ open |

## Item 6: three Swift behaviours the Dart port assumes

(a) and (b) decide nothing a shooter sees today: a round never holds 0.00001 or 2^53, and the finals store is phase A3.
They are here so A3 does not build the backup on an unchecked shape.

In `Packages/TrapCore`, add a temporary test (do not commit it) and run `swift test --filter testPrintForAndroid`:

```swift
func testPrintForAndroid() throws {
    print("A2a", JSText.number(0.00001), JSText.number(9007199254740992), JSText.number(1e19))
    var f = FinalsRound(id: "f", createdAt: "", date: "2026-11-13", startTime: "10:00")
    f.started = true; f.field = 3; f.temperature = 21.5
    for _ in 0..<10 { f.record(hit: true) }
    f.eliminate()
    let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
    print("A2b", String(data: try enc.encode(f), encoding: .utf8)!)
    print("A2c", String(data: try enc.encode(BreakSettings()), encoding: .utf8)!)
}
```

Expected, from the Dart side (`ligowsky_flutter/packages/trap_core/test/dart_only_test.dart`, tests "JSText.number
follows the Swift rules outside the usual range", "JSON has the shape of the Swift Codable" and "settings as JSON,
with the keys Swift writes"):

- A2a: `1e-5 9007199254740992.0 1e+19`
- A2b: keys `cleared`, `createdAt`, `date`, `field`, `finish`, `id`, `notes`, `place`, `results`, `scheme`,
  `sessionId`, `shooter`, `sky`, `startPosition`, `startTime`, `started`, `temperature`, `wind`; no `humidity` key;
  `"finish":{"eliminated":{"after":10}}`; `results` is 30 long with `null` from the 11th on.
- A2c: `{"claySpeed":28,"enabled":true,"timingOffsetMs":50,"shotSize":"7.5","shotSpeed":415}`

If any line differs, the Dart is wrong (rule 4): change `JSText.number`, `FinalsRound.toJson`/`fromJson` or
`BreakSettings.toJson`/`fromJson` in `ligowsky_flutter/packages/trap_core/lib/src/` and their tests to match.

## Item 1 (and 10): Dart beside Swift, within 1 ms

Rewritten in A4: the runner is now `ligowsky_flutter/packages/trap_audio/tool/regress.dart`, and the WAV files are in
`ligowsky_flutter/build/wav/` (the A0 spike's `bin/time_wav.dart` and `spike/build/wav/` are no longer used).

Needs: the recordings in `Tools/detector-fixtures/` (each `.m4a` or `.wav` with its JSON), and the folder
`ligowsky_flutter/build/wav/` **copied from the Windows machine**. That folder holds each recording as the WAV
file the Dart detector read (the runner writes it the first time it runs). Both detectors must read those same
files; never let the Mac decode the `.m4a` again, because two AAC decoders need not give the same samples.

On the Mac, from the repository root:

```sh
cd Packages/ShotTimer
swift test --filter testPrintTimesForAndroidComparison | tee ../../Tools/detector-fixtures/swift-times.txt
```

It prints one line per target, `A0 <wav name> <target> <first ms> <second ms or none>` to 3 decimals, and one line
per recording, `A4 <wav name> targets <n> rejects <n>`. Commit `swift-times.txt` with the fixtures.

Then the comparison, on either machine (it needs only Flutter and that file):

```sh
cd ligowsky_flutter/packages/trap_audio
dart run tool/regress.dart --require-swift
```

It prints, for every target, the Dart time, the expected time and the Swift time with the two differences, and ends
with `PASS  Dart beside Swift: … largest difference X ms` or `FAIL`. Exit code 0 only when every time is within 7 ms
of expected and within 1 ms of Swift, and the counts of targets and rejects are the same. That output goes into
`docs/android/gates/A4.md`, row 1, and the 2 or 3 recordings of A0 into `docs/android/gates/A0.md`, row 4. From then
on `tool/ci.sh` compares against `swift-times.txt` on every run.

If it fails: the Dart is wrong, not the Swift (rule 4 of `phases.md`). If the difference cannot be removed, gate A0
row 9 says the detector moves to C++ and phase A4 is re-scoped.

## Item 7: a backup file made by the Swift app (A3 row 3)

An iPhone with the app does this without a Mac; the simulator on the Mac does it too.

1. Have in the library: one full round with times, one unfinished round, one round with notes, weather and a
   range written like "Kongunadu (KRC)", and one final (Finals → record a few targets). In the simulator the demo
   mode of `/mac-build` stage 4 gives rounds; add a final by hand.
2. Settings → **Back up all rounds** → Save to Files (simulator: the file is under
   `~/Library/Developer/CoreSimulator/Devices/<id>/data/Containers/Shared/AppGroup/…/File Provider Storage/`, or
   use "Save to Files → On My iPhone" and find it with `find ~/Library/Developer/CoreSimulator -name '*.trapbackup.json'`).
3. Copy the file to `Tools/backup-fixtures/` (any name ending `.json`). See the README there.
4. On any machine: `cd ligowsky_flutter/packages/trap_data && flutter test --tags swift-backup`. It restores the
   file into both repositories, exports again and prints every field that differs. Expect `All tests passed!`;
   paste the output into row 3 of `docs/android/gates/A3.md`. A difference means the Dart is wrong (rule 4), with
   one exception to look at first: item 6b below. If the Swift `FinalsRound` JSON is not what the Dart port
   assumed, the finals of the file are skipped or differ, and the fix is in `trap_core` (`FinalsRound.toJson` /
   `fromJson`) and in `Backup._swiftWouldDecode`.

**Do item 6 first.** The finals part of rows 3 and 4 rests on 6b; the rounds part does not (document v2 is covered
by the golden fixtures).

## Item 8: a backup made by Dart, restored by Swift (A3 row 4)

Make the file on any machine (it is not committed; `build/` is ignored):

```sh
cd ligowsky_flutter/packages/trap_data
dart run tool/make_backup.dart          # → ligowsky_flutter/build/a3/dart-made.trapbackup.json
```

It prints what is in it: 12 rounds (`r1abc` … `r7abc` from the golden fixtures, `m00000` … `m00004`) and 2 finals
(`fdart1` Gold 26/30, `fdart2` 5th–6th 8/15).

(a) With the Swift code. In `Packages/TrapData/Tests/TrapDataTests/`, add a temporary test (do not commit it), with
the path of the file filled in, and run it (`-only-testing:TrapDataTests/TrapDataTests/testDartBackupRestores`):

```swift
func testDartBackupRestores() throws {
    let data = try Data(contentsOf: URL(fileURLWithPath: "<repo>/ligowsky_flutter/build/a3/dart-made.trapbackup.json"))
    let rounds = try Backup.decode(data)
    XCTAssertEqual(rounds.count, 12)
    let repo = InMemoryRoundRepository()
    let report = try Importer.merge(rounds, into: repo, policy: .skipExisting)
    print("A3-8", report.summary, report.issues.mapValues { $0.map(\.message) })
    XCTAssertEqual(report.added, 12)
    for r in rounds where r.id.hasPrefix("m") { XCTAssertEqual(Validation.issues(in: r), [], r.id) }
    for r in rounds { XCTAssertEqual(Validation.sanitized(r), r, r.id) }
    let finals = Backup.decodeFinals(data)
    XCTAssertEqual(finals.map(\.id).sorted(), ["fdart1", "fdart2"])
    XCTAssertEqual(finals.first { $0.id == "fdart1" }?.finish, .gold)
    XCTAssertEqual(finals.first { $0.id == "fdart2" }?.finish, .eliminated(after: 15))
    XCTAssertEqual(finals.first { $0.id == "fdart1" }?.hits, 26)
    // and back out: what Swift writes for these rounds, for the Dart comparison of item 7
    try Backup.encode(try repo.fetchAll(), finals: finals, appVersion: "mac-check")
        .write(to: URL(fileURLWithPath: "<repo>/Tools/backup-fixtures/dart-made-through-swift.json"))
}
```

Expected: passes; the print shows `12 added, 0 replaced, 0 already present.` with issues only for golden rounds
(on the Dart side one of the seven carries issues by design). The last line writes the same library as a
Swift-made backup into `Tools/backup-fixtures/`, so `flutter test --tags swift-backup` then compares it too.

(b) With the app: put the file on the simulator (drag it onto the simulator window → Save to Files), then
Settings → **Restore or import a backup**. Expected line: "12 added, 0 replaced, 0 already present. 2 finals
added." The rounds show in Rounds, the two finals in Finals.

If (a) or (b) fails, the Dart is wrong (rule 4). Write the result into row 4 of `docs/android/gates/A3.md`.

## Item 19: the PBKDF2 hash beside CommonCrypto (A7 row 1)

1. In `Packages/TrapApp/Tests/TrapAppTests/AuthAndHomeTests.swift` add a temporary test (do not commit it):

   ```swift
   func testPrintHashesForAndroidComparison() {
       func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
       print("A7 password/salt/1", hex(PasswordHasher.hash("password", salt: Data("salt".utf8), iterations: 1)))
       print("A7 password/salt/4096", hex(PasswordHasher.hash("password", salt: Data("salt".utf8), iterations: 4096)))
       print("A7 trap2026/zero16/600000", hex(PasswordHasher.hash("trap2026", salt: Data(count: 16), iterations: 600_000)))
   }
   ```

2. Run it: `xcodebuild … test -only-testing:TrapAppTests/AuthRulesTests/testPrintHashesForAndroidComparison`.
3. The Dart values (`app/test/auth_test.dart`, and `Pbkdf2.deriveKey` for the last line):
   `120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b`,
   `c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a`, and the third from
   `dart run` of `Pbkdf2.deriveKey('trap2026', Uint8List(16), 600000)`. All three must be equal byte for byte.
   Accounts never move between an iPhone and an Android phone, so a difference would not lose anyone's sign-in, but
   it would mean one of the two hashes is not PBKDF2-HMAC-SHA256.

## Item 20: the receiver's name on the iPhone

On the owner's Android phone (24 Nov 2026) the External microphone's name is "Wireless Mic Rx", with no "external microphone" in it, so
the Dart `ReferenceReceiver.matches` now goes by the maker's name the receiver reports over USB (read by the Kotlin
plugin through `UsbManager`) (`packages/trap_audio/lib/src/timer_types.dart`). Since 9 Dec 2026 the device name
"Wireless Mic Rx" alone no longer counts: other makers' receivers use the same words, and one of them would have
been shown as the external microphone and as tested. With no maker name, only a device name containing "mic" counts. iOS gives an app the port name only, never the USB maker, and
the Swift `ReferenceReceiver` still looks for "external microphone" in it.

1. With the receiver plugged into the iPhone, open Timer and read the audio check line and the input list.
2. If iOS also shows "Wireless Mic Rx", add the same name to the Swift `ReferenceReceiver` (`TimerTypes`, not the
   detector) with its test, and record the exact string in the device checklist.
   The name is generic, so on iOS, which has no maker name to check it against, this would also take another
   maker's "Wireless Mic Rx" for the external microphone: put it to the owner before adding it.

1 Dec 2026 (Session 6, no iPhone that day): a second Android phone (vivo V2338, Android 16) also names the receiver
`Wireless Mic Rx`, so iOS probably does too. Still open until read on the iPhone.

## Item 21: light theme by default, the theme switch, the mobile number in two fields

Owner, 24 Nov 2026, done on Android only:

- The app opens light whatever the phone's theme; `AppSettings.darkTheme` (key `darkTheme`, default false) is set
  by a "Dark theme" switch on Sign in and in Settings → Appearance. The Swift app still follows the system.
- Create account takes the mobile number in two fields: the country (flag and calling code) and the number at that
  country's length (`app/lib/countries.dart`: calling codes for every country, exact lengths for about 85, the
  E.164 limits for the rest). The stored value is unchanged: one E.164 string ("+919876543210").

1. Decide with the owner whether the iPhone app gets the same two changes.
2. If yes: port `darkTheme` to `AppSettings.swift` and the root view, the switch to Sign in and Settings, and the
   calling codes and lengths to `Countries` with the tests of `app/test/account_fields_test.dart`.

## Item 25: the Swift app without the required sign-in (phase P1, ADR-021)

Owner, 26 Nov 2026: sign-in is no longer required (App Store guideline 5.1.1(v); the on-device account unlocks
nothing and rounds are not tied to it). Done in the Flutter app on 27 Nov 2026; the Swift app was not edited. Read
ADR-021 in `docs/architecture.md` first. The Dart files named below are the reference for behaviour and wording.
Until this item is done, do not submit the iOS app with the review notes of `docs/app-store.md`.

1. **Open on Home.** In `Packages/TrapApp/Sources/TrapApp/TrapAppRoot.swift` (about line 19) take `AuthGate` out of
   the tree: the root shows the shell directly. Keep `AuthGate`, the auth screens, `AuthService` and
   `DeviceAuthService` in the package, with no path to them in a release build (Dart: `TrapAppRoot.gate` is nil in the
   app and set only by tests and the demo entry point, `app/lib/screens/app_shell.dart`). The coach-request sheet
   hung on `AuthGate`; it stays behind it (debug builds only).
2. **Optional profile.** Settings gets a Profile section with the photo and the name (Dart: `_ProfileCard` in
   `app/lib/screens/settings_screen.dart`); the name is `AppSettings.profile.name`, the photo one file with the id
   `profile` in `ProfilePhotos`. Remove the Account section (name, email, mobile, country, Profile link, Sign out,
   Delete account) and the Date of birth field of Settings → Shooter; ask for no mobile number, date of birth,
   country or password anywhere. `AppModel.shooterName` is the Settings name only; Home's identity card shows the
   profile name and photo, "Shooter" and "S" with none, and no role pills.
3. **Everything that read `auth.account` works with no profile:** Home, the scorecard and every export
   (`LibraryActions.shooter`), session ids, new rounds. Search for `auth.account` and `auth.photos` outside the
   auth files; in Dart only the kept screens still read them.
4. **Erase all data** where Delete account stood (Dart: `AppModel.eraseAllData`, `_EraseCard`). After a confirmation
   ("Erase all data?" with the Dart text) it stops the timer, clears the profile, deletes every round, starts a
   fresh unsaved round, deletes every final, every recording with its sidecar, every profile photo, the files made
   for sharing and every account record in the Keychain, cancels the reminder, and goes to Home. Timer, break
   distance and display settings stay. Every part is tried; a failure is one line ("Not everything could be erased.
   Restart the phone, then try again."), not an alert. It needs three additions the Dart side made:
   `RoundRepository.deleteAll()` (in-memory and SwiftData, one fetch-and-delete or a batch delete),
   `AuthService.removeAll()` (delete the Keychain item `accounts.v1`), and `RecordModel.reset()` /
   `FinalsModel.eraseAll()`. **The iOS Keychain outlives the app** (Android's keystore file does not): Erase all
   data must delete the item, and it is worth deleting it too when the app finds a Keychain item on a fresh install.
5. **An install with an account keeps its name** (Dart: `AppModel._adoptAccount`). At launch, when
   `auth.accountID` is set in UserDefaults: read that account; its full name becomes `profile.name` (saved), its
   photo file becomes the profile photo if there is none; then remove the key. If the Keychain cannot be read at
   that moment, leave the key and try at the next launch. Rounds are not touched.
6. **Tests.** Update `AuthAndHomeTests.swift`: `AuthRulesTests` (20) stays as it is, since the service is kept, and
   the Dart gate test counts exactly those 20 names (`app/test/gate_test.dart`); a Swift test added to that class
   needs a Dart twin. Add the Swift twins of `app/test/p1_test.dart` in a **new class or file** and add that file to
   the `twins` table of the Dart gate test: launch with no profile, a round and its exports with no name, erase all
   data (and one part failing), upgrade from an install with an account (name and photo adopted once, the record
   unreadable, the account gone). Update `SettingsScreen` and UI tests that tap Sign in, Sign out or Delete account,
   and demo mode (`-profile`, `-coachRequest` need the gate).
7. **Strings and store.** Update the legal text in the auth screens only if they become reachable again. Check the
   privacy manifest still says no collected data, and that `docs/privacy.md` and `docs/app-store.md` (already
   rewritten for ADR-021) match what the build does; then remove the two "until the Mac session" sentences from them
   and from `CLAUDE.md`.
8. Run `/mac-build`, then on the simulator: delete the app, install, launch: Home with no sign-in; record a round
   and share it as PDF with no name; set a name and a photo; Erase all data; Home is empty. Then install the
   previous build, create an account, record a round, install the new build over it: Home opens, the name is the
   account's, the round is there.

Items 22 and 23 above were written before this decision: item 22 (the `USR` session id at a first sign-in) no
longer has a first sign-in on Android, where a round made before the name is typed ends in `USR` as before; item
23's "create an account" step on Android is gone, the restore is in Settings directly.

## Item 26: "What's new" in the Swift app (phase P2, ADR-022)

Done in the Flutter app on 27 Nov 2026; the Swift app was not edited. Read ADR-022 in `docs/architecture.md` first.
Do item 25 before this one (the page opens over Home, with no sign-in in front of it).

1. **The text.** Port `ligowsky_flutter/app/lib/whats_new.dart` to TrapApp (or TrapCore: it is pure): `WhatsNewEntry`
   (version, changes), `WhatsNew.entries` newest first with the same sentences, and `WhatsNew.atLaunch(seen:current:)`
   with its three answers. "This phone" in the text becomes "this device" on iPad if the owner wants it.
2. **Shown once.** In `AppModel.init`: read `state.whatsNewSeen` from UserDefaults and compare it with
   `AppInfo.version`. No value: write the version, show nothing. Another value: set `whatsNewPending`. The root
   view presents the page (a sheet or a full-screen cover) once when `whatsNewPending` is true and writes the
   version as it appears (Dart: `AppModel.whatsNewShown`, `_AppShellState._showWhatsNew`). No alert, no permission,
   no network.
3. **Settings → About → "What's new"** opens the same page (Dart: `settings.whatsNew` in `_AboutCard`).
4. **The page** (Dart: `app/lib/screens/whats_new_screen.dart`): the heading, one card per version ("Version 1.0.0"
   and its changes), one "Continue" button. `TrapDesign` tokens only; light and dark; Dynamic Type; 44 pt targets.
5. **Erase all data must not remove `state.whatsNewSeen`.** If the Swift erase clears UserDefaults by domain, write
   the value back.
6. **Tests.** Swift twins of `app/test/p2_test.dart` in a **new file** added to the `twins` table of
   `app/test/gate_test.dart`: the newest entry is `AppInfo.version`; a fresh install shows nothing and keeps the
   version; a changed version shows once and not again; Settings opens it; erase does not bring it back.
7. **The news link** is not built on Android either. When the owner gives the address of the signup form, both apps
   get the row in the same change (ADR-022, item 5); on iOS it is `openURL` from the environment, the address one
   constant, and `docs/privacy.md` and the App Store privacy answers say that the link opens a website outside the
   app. Nothing to do until then.
8. On the simulator: delete the app, install, launch: Home, no page. Then set the value to an older version, launch:
   the page, once. The app's preferences live in its container, so name the plist by path (Session 4 found that
   `defaults write com.arthagnanam.ligowsky …` writes a different domain on Xcode 27.2's simulator):
   `P=$(xcrun simctl get_app_container booted com.arthagnanam.ligowsky data)/Library/Preferences/com.arthagnanam.ligowsky; xcrun simctl spawn booted defaults write "$P" state.whatsNewSeen 0.9.0`.

## Item 27: Premium in the Swift app with StoreKit 2 (phase P3, ADR-023)

*Removed 1 Dec 2026 by ADR-024 (the app is free); the steps below are history.*

Done in the Flutter app on 27 Nov 2026 against a scripted store; the Swift app was not edited. Read ADR-023 in
`docs/architecture.md` first, and do items 25 and 26 before this one. The owner's decisions are the same on iOS:
Premium is full Analysis and its PDF only; monthly and yearly; a 7-day free trial; everything else free; no round is
ever locked.

1. **App Store Connect (the owner).** Business → sign the Paid Applications Agreement, bank and tax forms. The app →
   Subscriptions → one subscription group "Premium" with two products, ids `ligowsky_premium_monthly` and
   `ligowsky_premium_yearly` (the same ids as on Google Play), each with an introductory offer "Free trial, 1 week".
   Prices are set there, never in the code.
2. **A new package `Packages/TrapStore`**, the Swift twin of `ligowsky_flutter/packages/trap_store`:
   - `PurchaseService` (protocol): `isAvailable`, `plans()`, `buy(_:)`, `purchases()`, `manage()`;
   - `StorePlan`, `StorePurchase`, `BuyOutcome`, `StoreError` (conforms to `UserFacingError`, the same sentences);
   - `Entitlement` and `PremiumState` with the same rules and the same JSON under `premium.v1` in UserDefaults;
   - `StoreKitPurchaseService`: `Product.products(for:)` for the plans (`displayPrice`, and
     `subscription.introductoryOffer` with `isEligibleForIntroOffer` for the trial), `product.purchase()` for buy
     (`.success` with a verified transaction, then `transaction.finish()`; `.userCancelled`; `.pending`),
     `Transaction.currentEntitlements` for `purchases()`, `AppStore.sync()` behind Restore purchases, and
     `AppStore.showManageSubscriptions(in:)` for Manage subscription (no web address is needed on iOS);
   - `ScriptedPurchaseService` for tests and demo mode, and no "no store" build on iOS.
   StoreKit 2 verifies the purchase on the device, so no server is needed. No third-party SDK (no RevenueCat).
3. **Differences from Android to keep in mind.** StoreKit gives an expiry date and says whether the transaction is
   in its introductory offer (`transaction.offer`), so on iOS "trial" can be shown on any device, not only the one
   that started it; decide with the owner whether to show that or to keep the two apps the same. A
   `Transaction.updates` task must run while the app is open (renewals, refunds, Ask to Buy); start it after launch
   work is done and make sure it asks nothing and shows nothing at launch.
4. **`AppModel`**: a `PremiumModel` (`@Observable`) built from the kept entitlement with no StoreKit call at launch;
   `refresh()` on the return to the foreground; Erase all data keeps `premium.v1` (Dart: `premium_model.dart`,
   `AppModel.appWillEnterForeground`).
5. **Screens** (Dart: `screens/premium_screen.dart`, `_PremiumCard` in `settings_screen.dart`, the lock in
   `analysis_screen.dart`): the paywall as a sheet with what Premium gives, the plans and prices from the store, the
   trial, Subscribe, Restore purchases, the renewal wording, and on iOS **links to the terms of use (EULA) and the
   privacy policy, which App Review requires on the paywall** (the owner must give both addresses; Apple's standard
   EULA address may be used for the terms). `TrapDesign` tokens only; every outcome a line of text.
6. **Privacy.** `PrivacyInfo.xcprivacy` and the App Store privacy answers: purchases are handled by Apple; the app
   collects nothing. `docs/privacy.md` already has the Android paragraph; add "and the App Store" to it.
7. **Tests.** A StoreKit configuration file (`LIGOWSKY.storekit`) with the two products for the simulator; Swift
   twins of `app/test/p3_test.dart` in a new file added to the `twins` table of `app/test/gate_test.dart`: free
   locks only Analysis; a purchase unlocks and survives a relaunch offline; restore; cancelled, failed and pending
   are lines of text; expiry locks again; nothing at launch; erase keeps the entitlement.
8. **On the iPhone**, with a sandbox tester: the rows of "The real-purchase check" in `docs/android/release.md`
   section 5, read for the App Store.

## Item 28: the opening animation of the logo in the Swift app (ADR-029)

**Done on the Mac, 9 Dec 2026** (owner's request, ahead of the Mac session): steps 1 to 5 and the Swift tests
(`Packages/TrapDesign/Tests/TrapDesignTests/LogoIntroTests.swift`, 8 pass on the iPhone 18 Pro simulator, the
timeline within 0.002 of the Dart values; in CI as "TrapDesign tests"). The tests are in TrapDesign, not
TrapAppTests, so they are not in the `twins` table. Demo mode plays it with `-intro`. Recorded in the simulator,
Release build, light and dark (`build/logo-intro/ligowsky-intro-ios-*.mp4`). **Still open:** the iPhone recording
(light, dark, Reduce Motion) and the 400 ms cold-launch budget measured to the first frame on a device.

Android has it (9 Dec 2026): `packages/trap_design/lib/src/logo_mark.dart` and its generated data, the overlay in
`TrapAppRoot`'s builder, tests in `packages/trap_design/test/logo_mark_test.dart` and `app/test/intro_test.dart`.

1. **Generate the Swift data.** Extend `Tools/brand/make_logo_mark.js` to write
   `Packages/TrapDesign/Sources/TrapDesign/LogoMarkData.generated.swift` from the same layers (paths as `Path` with
   `move`, `addLine`, `addCurve`; the ellipses rotated; the arcs and ticks; the gradients; the caption words).
2. **`LogoMark`** in TrapDesign: a `Canvas` view drawing one `LogoIntroFrame`, the Swift twin of `LogoMarkPainter`:
   the loop revealed by a thick stroke of the trimmed guide used as a mask, speed lines clipped behind the clay,
   the crosshair closing in (scale 1.5 → 1, 30° → 0), the clay on its flight path, ten chips at the hit.
3. **`LogoIntroTimeline`** with the same numbers (full 2.2 s, hit at 850 ms, Reduce Motion 1.6 s fade) and a
   **`LogoIntro`** overlay driven by `TimelineView(.animation)`, its clock started after the first frame; a tap
   fades it in 0.2 s; one `UIImpactFeedbackGenerator(style: .light)` at the hit, none with Reduce Motion; one
   accessibility label, "LIGOWSKY LAB. Precision, Performance, Intelligence."; the caption in Inter SemiBold
   (`BWFont`), one line or one word per line.
4. **`TrapAppRoot`** shows it over the shell once per process; not with `-demo` unless `-intro` is passed; not in
   UI tests.
5. **Launch screen.** `INFOPLIST_KEY_UILaunchScreen_Generation` gives a blank screen: set its background colour to
   `BW.surface` so the launch screen flows into the overlay.
6. **Tests.** Twins of the two Dart files' tests in a new `LogoIntroTests.swift`, added to `twins` in
   `app/test/gate_test.dart`. Check the 400 ms cold-launch budget (`docs/performance.md`) is still met to the first
   frame, and record the animation on the iPhone (light and dark, Reduce Motion on).

## What does not need a Mac (so it is not on this list)

The 7 ms check against the expected times, the phone and external microphone rows of every gate, building the APK, and all Dart tests
run on Windows.

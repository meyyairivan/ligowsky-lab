# LIGOWSKY LAB Android — device checklist and the phone day (phase A8)

This is the Android translation of the 18 iPhone rows of `.claude/skills/mac-device/SKILL.md`, row by row, plus every
phone row still open in gates A0, A3, A4, A5, A6, A7 and A8, put in the order to run them so **one phone day** closes
them together. Written 20 Nov 2026 (phase A8, build part); nothing in it has been run on a phone yet.

Gate A8 row 1 asks for **one filled checklist per listed phone, 18 of 18 rows passing with the external microphone**. A phone joins
the tested-phone list (`ligowsky_flutter/packages/trap_audio/lib/src/tested_phones.dart`) only with that file
(section 6).

## 1. What to have on the table

| Thing | Why |
|---|---|
| The phone (the reference phone first: the one the timing promise is made on) and, for A5 row 6, a Samsung and one phone of another brand | A0, A4, A5, A7, A8 rows |
| The **External microphone** (USB-C receiver in the phone, transmitter on the shooter) | rows 2–5, 9, 10; A0, A4 |
| A Windows PC with this repository, Flutter 3.50.0 and the Android SDK; `adb` at `"$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"` | installs and captures |
| **Wireless debugging** paired (the external microphone takes the USB-C port): phone → Developer options → Wireless debugging → Pair; on the PC `adb pair <ip:port>` then `adb connect <ip:port>` | adb while the receiver is plugged in |
| The regression recordings in `Tools/detector-fixtures/` (mono 48 kHz + JSON, the `/detector-fixtures` skill) and a speaker | A0 rows 4–5, A4 rows 1, 4, A8 row 2 |
| A second phone to ring this one; a stopwatch (or a second phone's stopwatch) | rows 6, 9 |
| **PCAPdroid** on the phone (open source, no root, per-app capture, exports a pcap and a connections CSV) | A7 rows 2, 4, 5 |
| The iPhone with the Swift app (for the side-by-side round and the backup round trip) | A5 row 7, A8 row 7 |
| A tablet, if one is at hand (or skip: the emulator layouts are recorded in A5/A6) | A5 row 8, A6 row 10 |
| The 2,000-round backup: `cd ligowsky_flutter/packages/trap_data && dart run tool/make_library.dart` → `ligowsky_flutter/build/a8/LIGOWSKY-2000-rounds.trapbackup.json` (6.0 MB, made and read back on 20 Nov 2026) | row 11 |

### Builds to install

| Build | Command (in `ligowsky_flutter/app` unless said) | Used for |
|---|---|---|
| **Release** (signed with the owner's key) | `pwsh Scripts/android-release.ps1` from the repository root; `adb install -r ligowsky_flutter/build/release/<version>/ligowsky-<version>.apk` | the 18 rows, A5, A6, A7, A8 |
| Timer check screen | `flutter build apk --release -t lib/timer_debug_main.dart` (needs `LIGOWSKY_KEY_PROPERTIES` since A8, like every release build) | A4 rows 4–10 (writes the `A4 …` lines) |
| A0 spike | `cd ligowsky_flutter/spike && flutter build apk --release` (the spike's own Gradle file, unchanged; application id `com.arthagnanam.ligowsky_spike`) | A0 rows 2, 3, 5, 6, 7 |
| Storage timing | `flutter run --release -t lib/storage_timing_main.dart` | A3 row 5 |
| Profile (DevTools) | `flutter run --profile` | A5 row 10, A6 row 1, row 14 |

The timer check screen, the storage timing and the release app share the application id `com.arthagnanam.ligowsky`, so
each install replaces the other: install the **release** app last and do the rows that need data (12, 13) on it.

### Captures: where, and the exact commands

Everything of one phone goes to `docs/android/gates/A8/phones/<maker>-<model>/` (for example
`samsung-SM-S921B/`), and the filled checklist to `docs/android/gates/A8/phones/<maker>-<model>.md`.
In Git Bash, first:

```bash
export MSYS_NO_PATHCONV=1
ADB="$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
P=docs/android/gates/A8/phones/<maker>-<model>; mkdir -p "$P"
"$ADB" shell getprop ro.product.manufacturer; "$ADB" shell getprop ro.product.model; "$ADB" shell getprop ro.build.version.release
```

| Capture | Command |
|---|---|
| The whole day's log (start first, stop last) | `"$ADB" logcat -c && "$ADB" logcat -v threadtime > "$P/logcat-day.txt"` (a second window) |
| The app's lines only | `"$ADB" logcat -v threadtime -s flutter trap_audio trap_platform > "$P/logcat-app.txt"` |
| Screenshot | `"$ADB" exec-out screencap -p > "$P/rowNN-<what>.png"` |
| Video (max 180 s) | `"$ADB" shell screenrecord --time-limit 180 /sdcard/rowNN.mp4`, then `"$ADB" pull /sdcard/rowNN.mp4 "$P/"` |
| Cold start | `"$ADB" shell am force-stop com.arthagnanam.ligowsky && "$ADB" shell am start -W -n com.arthagnanam.ligowsky/.MainActivity` → `TotalTime` |
| Battery | `"$ADB" shell dumpsys battery \| grep level`; before a long run `"$ADB" shell dumpsys batterystats --reset`, after it `"$ADB" shell dumpsys batterystats com.arthagnanam.ligowsky > "$P/batterystats.txt"` |
| Memory | `"$ADB" shell dumpsys meminfo com.arthagnanam.ligowsky > "$P/meminfo-timing.txt"` (while the timer runs) |
| Frames | `"$ADB" shell dumpsys gfxinfo com.arthagnanam.ligowsky reset`, do the thing, `"$ADB" shell dumpsys gfxinfo com.arthagnanam.ligowsky > "$P/gfxinfo-<what>.txt"`; or DevTools → Performance on a profile build, export the trace |
| Traffic | PCAPdroid: target app LIGOWSKY, start, do the session, stop; export the pcap and the Connections list (CSV) to the PC as `"$P/pcapdroid-<what>.pcap"` / `.csv` |
| Files of the app | `"$ADB" pull /sdcard/Android/data/com.arthagnanam.ligowsky/files/ "$P/app-files/"` |

## 2. The 18 rows, translated for Android

"Swift" is what the iPhone row checks; "Android" is how it is done here. "Also closes" names the earlier gate rows the
same run proves, so their proof can point at the same file.

| # | Check | What it checks | How on an Android phone | Proof to save | Also closes |
|---|---|---|---|---|---|
| 1 | Phone mic baseline | the timer starts on the built-in microphone, the meter moves, no error | Release app, no receiver. Timer → Start timer (the microphone permission is asked now, never at launch); say "pull", clap. The level meter moves; the audio check line reads `Phone microphone (built-in mic) · 48 kHz …`; no error line. Start to first reading: the `timer.start` event in DevTools on a profile build, < 300 ms | `row01-phone-mic.mp4` (video from launch, so the permission prompt is in it), `row01-check-line.png`, the `started:` lines in `logcat-app.txt` | A7 row 6 (the microphone part) |
| 2 | external microphone port name | Android's name for the receiver, recorded exactly | Plug the External microphone in, open Timer, open the input list. The plugin lists `AudioDeviceInfo` product names; write the **exact** string (for example `External microphone`) into the checklist. `"$ADB" shell dumpsys audio \| grep -i -A3 ext-mic > "$P/row02-dumpsys-audio.txt"`. Also on the A0 spike: Refresh inputs, choose the external microphone, Start | `row02-inputs.png`, `row02-dumpsys-audio.txt`, the `inputs`/`input id …: rates […]` lines | A0 row 2 (device by id, the unprocessed preset granted: the `started:` line names the preset), A0 row 3 (`48000 Hz (device 48000 Hz, miniaudio resampler off) · N ch`, the channel used) |
| 3 | Preferred under System default | with the input on System default, the external microphone is the one used | Settings → Shot timer → input left on System default, external microphone plugged in, Start timer. The audio check line names `External microphone (USB device)`; on this phone, before it is listed, the line ends `This phone is not tested for timing` | `row03-check-line.png` | A4 row 12 again with the external microphone; **A8 row 3** (the screenshot of the line on a phone off the list) |
| 4 | Explicit pick wins | a shooter's choice of the phone mic is kept while the external microphone is in | Pick Phone microphone in the input list with the external microphone plugged in; Start. The line stays on the phone mic; no switch back after a minute | `row04-explicit-pick.png` (taken after one minute) | — |
| 5 | Plug / unplug while timing | the receiver pulled and put back mid-timing: state line, phone-mic fallback, recovery, timing at 0.000 | Timing with the external microphone, pull the receiver, wait 5 s, put it back. Log: `route`, then `restarted (hardware change)`; on a profile build each rebuild is a `timer.restart` event in DevTools, < 500 ms; the readout back at 0.000 and armed; Settings unchanged | `row05-unplug.mp4`, the `route`/`restarted` lines with their times | A4 row 5 |
| 6 | Phone call interruption | a call stops the timer cleanly with a line of text; Start works again | Timing; ring the phone from the second phone; answer, hang up. The line `Timing stopped by a call or alarm. Tap Start timer again.` (text, no dialog); Start timer works | `row06-call.mp4`, the `interrupted` and `error` lines | A4 row 6 |
| 7 | Background | Home while timing stops the timer; no background audio; no microphone indicator left | Timing; press Home; wait 10 s. The green privacy dot (Android 12+) goes out; back in the app: `Timing stopped when the app left the screen. Tap Start timer to go on.` | `row07-background.mp4` (shows the status bar), the `stopped:` line | A4 row 10 |
| 8 | Battery Saver (Low Power Mode) | the meter slows to 5 Hz; timing unchanged | Settings → Battery → Battery Saver on; Start timer. The Timer shows `Battery saver is on…`; the meter updates at 5 Hz (`PowerMonitor.levelMeterHz`; 20 Hz without); time five claps against the stopwatch as in row 9 | `row08-battery-saver.png`, `row08-meter.mp4` (count the meter steps over 2 s: about 10) | — |
| 9 | Timing sanity | call to shot against a stopwatch, five times: within ±0.02 s | With the external microphone on the caller: "pull", then a clap (or a dry fire) at about 0.5–1.0 s, the stopwatch started on the call. Five times | `row09-timing.mp4` (the phone and the stopwatch in one picture), a table of the five readouts and stopwatch times | — |
| 10 | One-hour battery | 60 min of timing with the external microphone, screen on: < 10 % battery; lost samples 0 | Full or above 80 %; `batterystats --reset`; note the level; Start timer, screen on, leave it 60 min; Stop; note the level. On the timer check build the last `A4 minute 60:` line gives `lost 0`, `lag max` | levels before and after, `batterystats.txt`, the last minute line | A4 row 8 (the timer check build), A0 row 6 (the spike build, its own hour) |
| 11 | 2,000 rounds list | first screen < 50 ms; scrolling with no frame over 16 ms | Profile build; Settings → Data → Restore or import a backup → `LIGOWSKY-2000-rounds.trapbackup.json` (line: `2000 added …`); open Rounds; DevTools → Performance, scroll the list 30 s. Then the release app: `gfxinfo` before/after scrolling | `row11-import-line.png`, `row11-devtools-trace.json`, `gfxinfo-rounds.txt` (janky frames, 99th percentile) | A6 row 1; A3 row 5 is run beside it (section 4) |
| 12 | Backup → reinstall → restore | the same library after a reinstall | With rounds recorded: Settings → Data → Back up all rounds (save to Files); `"$ADB" uninstall com.arthagnanam.ligowsky`; install the release APK; (no account since P1: skip the old "create an account" step) Settings → Restore; compare the round count and one round field by field (open it; or pull both files and compare with `trap_data`'s restore test) | `row12-before.png`, `row12-after.png`, the backup file, the import line | A7 row 7 |
| 13 | Kill and resume mid-round | a killed app comes back on the same target with every entry | Record with the timer: 12 targets, the direction of the 13th; swipe LIGOWSKY out of recent apps (or `"$ADB" shell am force-stop com.arthagnanam.ligowsky`); open. It must open on Record, TARGET 13, 12 results and their times, the station right (as `app/test/store_test.dart` "kill the app at target 13" expects). On the Samsung **and** one other brand | `row13-kill-resume.mp4` per phone | A5 row 6 |
| 14 | Performance budgets | launch, save, timer start, memory within `docs/performance.md` | Cold start five times (`am start -W`, force-stop between): every `TotalTime` < 2,000 ms (A8 row 6) and noted against the iOS 400 ms launch-to-Record budget; memory while timing (`dumpsys meminfo`, TOTAL PSS) < 60 MB of Dart + native heap; `data.save` < 10 ms (enter three targets) and `timer.start` < 300 ms from the DevTools timeline of a profile build (F1, wired 20 Nov 2026) | `row14-cold-start.txt` (the five `am start -W` outputs), `meminfo-timing.txt`, `row14-devtools-trace.json` | **A8 row 6**; A5 row 10 (profile, Timer running, no frame over 16 ms) |
| 15 | Unfinished-round reminder | the local notification once, 20–35 min after leaving a round; a tap opens the round; a refusal is a line | Fresh install (uninstall every earlier build first: on the emulator the shade showed a cached Flutter logo, A8 finding F8), Record: the first target asks for notifications (owner's A7 decision; not at launch). Record 3 targets, Home, lock the phone, leave it still on the table. Within 20–35 min `Round not finished` appears **with the LIGOWSKY small icon** (A8 build item 7); a tap opens Record. Then refuse the permission on a second install: Settings shows a line, no dialog | `row15-notification.png` (the shade, expanded), the time left and the time posted, `row15-refused.png` | A7 row 8; the A8 notification icon on a phone |
| 16 | Data Saver and weather | no automatic fetch with Data Saver; the manual tap works; offline is a line | PCAPdroid on. Settings → Network → Data Saver on; new round with "Fill weather automatically" on: no request. Tap Weather: filled. Airplane mode, tap Weather: `No connection. Type the values.`; the round goes on | `row16-data-saver.pcap` + `.csv` (no `api.open-meteo.com` before the tap), `row16-*.png` | A7 row 5 |
| 17 | TalkBack | every control on Record and Timer reads a meaningful label | Settings → Accessibility → TalkBack on; swipe through Record (range form, then the entry) and Timer. Each field, picker and button reads its name; a chosen direction says "selected"; a result before a direction says why; the readout reads its time; the score strip reads "Target n, direction, result"; nothing reads "button" alone | `row17-talkback.mp4` with TalkBack's speech on (screenrecord takes no audio: also turn on TalkBack → Settings → Display speech output, or film the phone) | A5 row 9 |
| 18 | Scorecard PDF text | the PDF is text, not a picture; the name is clean; the share works | Rounds → a round → Share round → PDF: the share sheet opens; save to Files; open in a PDF viewer; long-press the shooter's name: it selects. The file name is `LIGOWSKY-…` with no stray characters. Also Image, CSV, Back up, Restore (picker), a final, round audio, Analysis report | `row18-pdf-select.png`, `row18-share-sheet.png`, the list of what opened | A6 row 11; A6 row 4 on a phone |

## 3. Open phone rows of the earlier gates that the 18 rows do not cover

| Gate row | What | How | Proof |
|---|---|---|---|
| A0 row 4 / A4 rows 1–3 / A8 row 2 (PC half) | Dart detector on the recordings: within 7 ms of expected | Recordings in `Tools/detector-fixtures/`, then `cd ligowsky_flutter/packages/trap_audio && dart run tool/regress.dart` and `flutter test` (the 1 ms half against Swift is Mac items 1, 2, 10, 11) | the runner's table |
| A0 row 5 | the recordings played at the spike, live with the external microphone | spike, Start; play each recording from the speaker at the transmitter; copy the `target N: first … ms` lines | table: expected / live / difference |
| A4 row 4 and **A8 row 2** | the same on the timer check build, then on the release app | timer check build: `A4 target N` lines; the A8 table is one per listed phone, every time within 7 ms | `a8-row02-regression.md` per phone |
| A4 row 7 | watchdog on a phone | timer check build: "Play a dead input (watchdog)", wait 6 s, again | the lines |
| A4 row 9 | the round audio `.m4a`: format, plays on an iPhone, re-timed within 1 ms | timer check build with Round audio on, a few targets, Stop, "Time the last recording"; `adb pull …/files/Recordings/`; `ffprobe`; AirDrop or mail it to the iPhone and play | `A4 file` lines, ffprobe output, "played on iPhone" |
| A3 row 5 | 2,000 rounds: first page < 50 ms, search < 100 ms on a mid-range phone | `flutter run --release -t lib/storage_timing_main.dart`; three runs | the three result screens |
| A5 row 2 | the range flow on video | release app with the external microphone: three targets; a shot fired while a result is open shows no time | `a5-row02-flow.mp4` |
| A5 row 7 | one real 25-target round, Android and iPhone side by side, every time within 7 ms | on the range | the 25-row table |
| A5 row 8, A6 row 10 | layouts on a real phone (and tablet): light, dark, largest font | look; screenshots of Home, Record, Timer, Rounds, a round, Analysis, Schemes, a final | screenshots; anything cut off |
| A7 row 2 | fresh install → Home → Settings → Erase all data: **zero** connections (no sign-in since P1; changed 1 Dec 2026) | PCAPdroid on, that session only | pcap + csv: no row for LIGOWSKY |
| A7 row 3 | cold start in airplane mode: usable, no dialog | airplane mode, force-stop, open; Home, Record, a target, Settings | video |
| A7 row 4 | a full session: the only host is `api.open-meteo.com`, only after a weather action | PCAPdroid during Record, Weather, a round, Analysis, exports, Settings | pcap + csv (host list) |
| A7 row 6 | permissions at first use: no prompt at launch; mic at Start timer, location at Record (approximate), notifications at the first target | fresh install, video from launch | video |
| A7 row 9 | release logs carry no round data | the day's `logcat-day.txt`: search the range, name, email, session id | the grep output (0 lines from the app's process) |
| A8 row 5 | the release build passes the A5 integration test and a manual 25-target round | the integration test cannot run on a release build (`docs/android/gates/A8.md`, row 5); on the phone: one manual 25-target round on the release APK | note + the round's scorecard |
| A8 row 7 | iPhone backup → Android → back to iPhone: library identical | iPhone Settings → Back up; restore on Android; back up on Android; restore on the iPhone; compare counts and one round (Mac items 7, 8 hold the file checks) | both backup files + note |
| A8 row 10 | owner's sign-off after one practice day with the release build | the range | the signed line |
| A0 row 9 | go / no-go | after A0 rows 2–7 | the owner's line in `A0.md` |

## 4. The phone day, in order

Long waits start first; short rows fill them. Times are rough.

| # | When | Do | Rows |
|---|---|---|---|
| 1 | 0:00 | Charge the phone to 100 %. Pair wireless debugging. Start `logcat-day.txt`. Note maker, model, Android version, build (`getprop`) | — |
| 2 | 0:10 | Install the **spike**: A0 rows 2, 3 (external microphone listed, preset, 48 kHz, channel), row 5 (recordings played live) | A0 2, 3, 5 |
| 3 | 0:40 | Spike: Start, screen on, **one hour** (A0 row 6) — meanwhile on the PC: `dart run tool/regress.dart` with the recordings (A0 row 4, A4 row 1 7 ms half) and the 2,000-round file | A0 6, A0 4 / A4 1 |
| 4 | 1:45 | Install the **timer check build**: rows 2, 3, 4 again (its line), A4 row 4 (recordings live), A4 row 5 (unplug), A4 row 6 (call), A4 row 7 (watchdog), A4 row 9 (round audio), A4 row 10 (Home) | 2–7, A4 4–10 |
| 5 | 2:45 | Timer check build: battery reset, Start timer, **one hour** with the external microphone (row 10 and A4 row 8) — meanwhile nothing else on this phone; on the second phone (if any): rows 13, 17 | 10, A4 8 |
| 6 | 3:50 | Install the **storage timing** build: A3 row 5, three runs | A3 5 |
| 7 | 4:10 | Install the **release** APK fresh (`adb uninstall` first). PCAPdroid on. Video from launch: no prompt (A7 row 6), fresh install → Home → Settings → Erase all data (A7 row 2; no sign-in since P1) | 1 (mic prompt), A7 2, 6 |
| 8 | 4:30 | Release: row 1 (phone mic), rows 3, 4 with the external microphone (**A8 row 3** screenshot), row 8 (Battery Saver), row 9 (stopwatch) | 1, 3, 4, 8, 9, A8 3 |
| 9 | 5:00 | Release: start a round, 3 targets, Home, lock, leave the phone still — **reminder wait 20–35 min** (row 15) — meanwhile on the PC: write up rows so far | 15 |
| 10 | 5:40 | Release: row 16 (Data Saver, weather, airplane), A7 row 3 (cold start in airplane mode), A7 row 4 (a full session under PCAPdroid: weather, round, Analysis, exports, Settings) | 16, A7 3, 4, 5 |
| 11 | 6:20 | Release: A5 row 2 (flow video), row 13 (kill at 13, also on the second brand), A8 row 5 (a manual 25-target round on the release build) | 13, A5 2, 6, A8 5 |
| 12 | 7:00 | Release: row 18 and A6 row 11 (share sheet, PDF text, picker, import), row 12 (backup → uninstall → install → restore) | 12, 18, A6 4, 11, A7 7 |
| 13 | 7:40 | Profile build (`flutter run --profile`): row 11 (2,000 rounds, DevTools), row 14 (timeline, meminfo; cold start five times on the **release** APK after reinstalling it), A5 row 10 (Timer frames) | 11, 14, A6 1, A5 10, A8 6 |
| 14 | 8:20 | Release: row 17 (TalkBack), A5 row 8 / A6 row 10 (layouts, light, dark, largest font) | 17, A5 8, 9, A6 10 |
| 15 | 8:50 | Stop `logcat-day.txt`; A7 row 9 grep; the iPhone backup round trip (A8 row 7) if the iPhone is here | A7 9, A8 7 |
| 16 | — | On the range, another day: A5 row 7 (side by side with the iPhone), A8 row 10 (practice day, sign-off) | A5 7, A8 10 |

## 5. Before the phone day (found while writing this list)

| # | Finding | Effect | Proposal |
|---|---|---|---|
| F1 | `docs/performance.md` names `timer.start`, `timer.restart` and `data.save`; nothing reported them | rows 1, 5 and 14 could not read those budgets | **Done (20 Nov 2026):** on a profile build (`flutter run --profile`), DevTools → Performance shows `timer.start` (granted microphone → first level reading), `timer.restart` (each capture rebuild) and `data.save` (each autosave) as timeline events; read their durations there |
| F2 | Every release-type build (the release app, the timer check build, the storage timing build) needs `LIGOWSKY_KEY_PROPERTIES` since A8 | without it the build stops with the reason | set it once in the PowerShell profile on the phone day; the spike keeps its own debug-signed release (it has its own Gradle file and is deleted after A0) |

## 6. One phone's filled checklist, and adding it to the list

File: `docs/android/gates/A8/phones/<maker>-<model>.md` (the name the list's `checklist` points at). The test
`packages/trap_audio/test/tested_phones_test.dart` reads it and fails unless these lines are there:

```
# <MANUFACTURER MODEL exactly as the support bundle's "Device:" line> — Android device checklist
Phone: <MANUFACTURER MODEL>   Android: <version> (API <n>)   Build: <ro.build.display.id>
Receiver: External microphone, port name "<exact string from row 2>"
App: LIGOWSKY <version+build> release, certificate SHA-256 <from the release script>
Date: <yyyy-mm-dd>   By: <name>

| # | Check | Result | Proof (file in phones/<maker>-<model>/, reading) |
| 1 | Phone mic baseline | PASS | … |
… 18 rows …
Result: 18 of 18 rows pass with the External microphone.

## Regression fixtures played live (gate A8 row 2)
| Recording | Target | Expected ms | Live ms | Difference ms |
… every target, every difference within 7 ms …

Owner's sign-off: <yyyy-mm-dd>   <name>
```

Then, in one edit: add `TestedPhone(model: '<MANUFACTURER MODEL>', checklist: 'docs/android/gates/A8/phones/<file>.md',
signed: '<yyyy-mm-dd>')` to `TestedPhoneList.phones`, set `reviewed` and `reviewer`, and change the test "today no
phone is certified" to the new count. Run `flutter test` in `packages/trap_audio`. A phone that did not pass all 18
rows with the external microphone is never listed, and neither is "the same model" bought elsewhere or on another Android version
without its own checklist.

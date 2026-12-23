# LIGOWSKY LAB for iPhone and iPad

A native SwiftUI app for Olympic Trap athletes: a call‑to‑shot timer that listens through the microphone or a
**External microphone** receiver, a 25‑target round recorder, break distance, analysis and exports.
**Local‑first: no account needed, no server.** The only network call is the optional weather fill. iOS 17+, iPhone and iPad.

| | |
|---|---|
| Progress by phase | [`docs/progress.md`](docs/progress.md) |
| Plan and exit gates | [`docs/phases/README.md`](docs/phases/README.md) |
| Architecture and decisions (ADR‑001…038) | [`docs/architecture.md`](docs/architecture.md) |
| Engineering, testing, security, performance | [`docs/engineering.md`](docs/engineering.md) |
| Design system | [`docs/design-system.md`](docs/design-system.md) |
| Building without a local Mac (CI) | [`docs/build-options.md`](docs/build-options.md) |
| Publishing | [`docs/app-store.md`](docs/app-store.md), [`docs/release-procedure.md`](docs/release-procedure.md) |
| Rules for Claude sessions | [`CLAUDE.md`](CLAUDE.md) |

## Layout

| Path | What |
|---|---|
| `LIGOWSKY/` | the app target: `@main` entry, icon, privacy manifest |
| `Packages/TrapApp` | screens and view models: Home, Record, Finals, Rounds, Analysis, Schemes, Settings |
| `Packages/TrapCore` | rules, schemes, round document, CSV, break distance, analysis (golden‑tested) |
| `Packages/ShotTimer` | the validated 7.0.7 detector and recorder, `TimerSession` |
| `Packages/TrapData` | SwiftData store, summaries, backup, import of 7.x data |
| `Packages/TrapReports` | scorecard PNG and PDF, analysis, finals and 12 Seconds reports, CSV and backup exporters |
| `Packages/TrapWeather` | Open‑Meteo weather fill, one‑shot location |
| `Packages/TrapPlatform` | lifecycle, power, network, notifications, storage, diagnostics |
| `Packages/TrapDesign` | black‑and‑white design system |
| `Tools/golden/` | golden fixture generator and the frozen 7.0.7 page it reads |
| `ligowsky_flutter/` | the Android app (Flutter), see [`docs/android/phases.md`](docs/android/phases.md) |

Every push to `main` that changes more than `docs/` is compiled and tested on GitHub's macOS runners (`.github/workflows/ci.yml`).

## Run it on your iPhone

1. On a Mac with Xcode 16 or newer, open `LIGOWSKY.xcodeproj`.
2. **Signing & Capabilities** → Team: your Apple ID. Keep the bundle id `com.arthagnanam.ligowsky`.
3. Connect the iPhone, pick it at the top of Xcode, press **Run**.
4. Open **LIGOWSKY LAB**. The microphone is asked the first time you tap **12 Seconds** on Record (or
   **Check microphone** in Settings); location the first time you tap **Weather**, or when a new round opens while **Fill
   weather automatically** is on in Settings (it is on at first).

Moving from 7.x: export your rounds from the old app or the Supabase table as JSON, then **Settings → Data → Restore or
import a backup**. Rounds you already have are never replaced.

## If the audio check line says NO AUDIO

1. Open **Settings → Microphone** and tap **Check microphone**. The **Audio in** line names the **External microphone** when that is the input.
2. **NO AUDIO**: unplug and replug the receiver, switch the transmitter off and on, then stop the timer and start it
   again (from version 1.0.1: Settings → Microphone, Stop microphone, then Check microphone).
3. **receiving** but no calls are heard: the transmitter is muted or not paired (check the receiver's screen).
4. Still stuck: **Settings → About → Send diagnostics** and mail the file.

## The range flow

1. On **Record**, tap **12 Seconds** when the athlete is ready. The timer listens for that one target and stops after 12 s
   without a shot. With **Arming** set to **Automatic** in Settings, tap **Start timer** once instead; the timer then
   arms for every next target by itself.
2. The athlete calls and shoots. The call starts the clock; Record shows the times to the 1st and 2nd shot.
3. Enter the direction and the result. Shots fired meanwhile are ignored. Record moves to the next target, back to 0.000.
4. **Skip** leaves a target without a time, **Undo** takes the last step back, and **NO TARGET** clears the target to be
   recorded afresh.

## History: the 7.0.x versions

How the timer and the rules came about, in the old app. Its Timer tab, the Re-time button, the Round audio switch and the
break distance settings are gone from version 1.0.1.

**Ver 7.0.1 timer fix.** The shot timer runs the same Swift detector as the Trap Shot Timer app, on the audio thread. The page only shows the results. The audio session is set once when the timer starts and is never changed while timing runs.

**Ver 7.0.2 round audio.** A switch saved what the microphone heard as an .m4a file. From version 1.0.1 the app no longer saves audio; files from an earlier version stay until you delete them (**Settings → Data**, or **Erase all data**).

**Ver 7.0.3 detector v3.** Validated on 9 range videos (Yugan, Khalid, Pittu): every 1st shot within 7 ms of the reference, 2nd shots correct, no false 2nd shots.
- A shot is confirmed by its sound above 3 kHz (gunshots 20 to 60% of energy, voices under 1%). Real shots are no longer rejected as loud voices.
- The echo of a shot no longer counts as a 2nd shot.
- Call onset is traced back to the background level. The fixed timing offset fell from about 5 ms to under 1 ms.

**Ver 7.0.4 range flow and external microphone fix.**
- Timing follows the target on screen: call and shots, then direction and result, then the timer arms for the next target and resets to 0.000. Shots fired while you enter a result are ignored.
- Skip = no time for this target.
- External receivers: a fresh audio engine after any hardware change, a watchdog that restarts audio if nothing arrives for 1.5 s (up to 3 times), the louder of 2 channels is used, and System default picks a plugged-in receiver over the phone mic.
- An audio check line (now in Settings → Microphone): input, type, sample rate, channels, and whether audio is arriving.

**Ver 7.0.5 break distance.**
- New **Break m** column after 2nd shot s, in the targets list, scorecard image, PDF and CSV.
- Hits only. A 1st shot time alone gives the 1st shot break. 1st and 2nd shot times give the 2nd shot break. A lost target has no break.
- Model: your Trap Trajectory clay path (scheme angle and height, station, machine position) plus the shot flight time with air drag.
- From version 1.0.1 the timing offset is fixed at **149 ms** (ADR‑025) and the other figures are no longer shown in Settings: clay speed **28 m/s**, shot speed V1 **415 m/s** (RC4 Champion Excellence 24 g), shot size **7.5**.
- CSV adds `break_m`, `break_shot`, `timing_offset_ms`, `shot_v1_ms`, `shot_size`.

**Ver 7.0.6 call onset fix (detector v3.1).**
- The timer now starts at the true start of your voice. Before, ordinary background noise before a call was sometimes counted as part of the call, so some times read up to 55 ms long.
- Rule: the trace back from the call stops 6 dB above the typical background of the last 0.3 s, not only 6 dB above its quietest dips.
- Checked on your 18 Oct mic test (collar mic + phone 5 m away): all 10 calls within 3 ms of the true voice start (7.0.5: up to 55 ms). A phone 5 m away hears the call about 19 ms later than the collar mic.

**Ver 7.0.7 NO TARGET.**
- New full-width **NO TARGET** bar under the Result row.
- Use it when the clay does not come or comes out broken. The target is cleared and you record it afresh.
- The target keeps its number and station. Direction, result, 1st and 2nd shot times clear. The timer drops what it heard (also between the 1st and 2nd shot) and listens for a new call. Readout back to 0.000.
- **Undo** restores the target. Result already entered and the app moved on: go back with the **previous target** arrow, then tap **NO TARGET**.
- Each press is counted: "No target ×n" next to the station, CSV column `no_target`.
- Timer readout no longer crowds on phone widths.

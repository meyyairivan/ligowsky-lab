# iOS Release Plan: status report, 11 Dec 2026

Status of the plan in the document "LIGOWSKY LAB iOS Release Plan" (Rajapandi, version 1.0.0, team
`KUAZAFWT95`), checked against the Swift app on the build Mac.

The app side of the plan is done: the code changes the plan asks for are in the app, tested on the simulators, and
saved in local `main` (commit `8aa82c3`, not pushed). The release itself is not done: nothing is uploaded to Apple,
the real-iPhone checks are open, and five inputs are waiting on the owner.

## Day 1: set-up

| Task | Status | Detail |
|---|---|---|
| Xcode setup | Done | Xcode 27.2, iPhone and iPad simulators present |
| Get the final code | Partly | The code is on this Mac in local `main`; it has not been pushed to or pulled from GitHub |
| First build | Done | App builds for the simulator |
| Run the tests | Done | All pass: TrapCore 58, TrapData 9, TrapWeather 10, TrapPlatform 5, ShotTimer 18, TrapReports 10, TrapApp 83, UI 3 on iPhone and 5 on iPad |
| Company signing | Partly | Team `KUAZAFWT95` and bundle ID `com.arthagnanam.ligowsky` are set; a signing identity exists on this Mac, but it was not checked to be the company's distribution certificate |
| Run on a real iPhone | Pending | Needs the owner with the phone |

## Day 2: fixes and tests

| Task | Status | Proof |
|---|---|---|
| Old Face ID text removed | Done | No Face ID key in the built app |
| Encryption setting | Done | `ITSAppUsesNonExemptEncryption = false` in the built app |
| Location about 1 km | Done | Test `testURLAndParsing` passes: 25.123456, 55.98761 is sent as 25.12, 55.99 |
| Weather credit | Done | "Weather data by Open-Meteo.com" on Record and in Settings (screenshot) |
| Company name in About | Done | "LIGOWSKY LAB is a product of Artha Gnanam Catalysts LLP." (screenshot) |
| Device testing, simulator | Done | See the next table |
| Device testing, real iPhone | Pending | Microphone, External microphone, timing |

Simulator checks (iPhone 18 Pro and iPad Pro 13-inch, commit `65fd82b`):

| Check | Result |
|---|---|
| Full 25-target round | Pass on both |
| PDF, image and CSV export | Pass on iPhone; PDF and CSV sheets opened on iPad |
| Backup → erase → restore | Pass on iPhone: 1 round saved, erased to 0, restored |
| Microphone refused, location refused | Plain message, no crash |
| Dark mode | All six sections fine on iPhone; iPad spot-checked |
| iPad landscape | Pass, including the two rotation tests |
| No internet | Not tested |

## Day 3: first upload

| Task | Status | Detail |
|---|---|---|
| Privacy and Support pages | Partly | Text is ready in `docs/privacy.md` and `docs/support.md`; the pages are not live |
| App record | Pending | All values are written in `docs/app-store.md`; the record must be created in App Store Connect |
| Privacy and age answers | Pending | Answers are written down; they must be entered in App Store Connect |
| Archive and upload 1.0.0 (1) | Pending | Needs the owner's go-ahead and the app record |
| TestFlight check | Pending | Follows the upload |

## Day 4: submission

| Task | Status | Detail |
|---|---|---|
| Screenshots | Done | 6 iPhone (1320 × 2868) and 6 iPad (2064 × 2752); `docs/app-store.md` records the owner's approval of 11 Dec. They come from the Debug demo build, not the release build |
| Listing text | Done | Subtitle 27 characters, keywords 92 bytes, promotional text 161 characters, description 1,238 characters, all within Apple's limits; approval of 11 Dec recorded |
| Review notes | Partly | Written, with the five test steps; the video link and review contact are missing, and the clap test is unverified on a real iPhone |
| Final check | Pending | |
| Submit, manual release | Pending | |

## Day 5–7: Apple review and release

All pending: review, approval, release, live check.

## What the plan needs from the owner (section 4)

| # | Item | Status |
|---|---|---|
| 1 | EU contact details (trader status) | Pending; only the Account Holder can do it |
| 2 | Bundle ID decision | Done: `com.arthagnanam.ligowsky` |
| 3 | Website and the two pages | Address chosen (www.meyyairivan.com); pages not live |
| 4 | Contact details | Support email set (ligowskylab@meyyairivan.com); review contact pending |
| 5 | Range video | Pending |
| 6 | Approvals | Listing, screenshots, name, copyright, price and countries recorded as approved; the signed approval sheet is pending |

Also open from "good to have": the preferred go-live day and time.

## Work beyond the plan

- **Wording:** "iPhone" and "phone" replaced by "device" in the microphone permission text, the location-refused
  message, the battery and heat warnings, and What's new, because the app also runs on iPad (commits `f39c50d`,
  `8aa82c3`).
- **`docs/app-store.md`:** version row corrected to 1.0.0 (1); app icon row now says the colour icon is final
  (commit `e36573b`).

## Open findings

- **Erase all data** showed "Not everything could be erased" on the unsigned test build (keychain error -34018,
  which an unsigned build causes). Rounds, profile and files were erased; only the account record step failed. It
  needs one re-check on a signed build or the real iPhone.
- **Detector regression test** is skipped: `Tools/detector-fixtures` has no range recordings yet, so shot detection
  is not checked against real shots.
- **Screen tour** (`ScreenTourUITests`) silently skips swipe-to-delete and round detail in its Rounds flow.
- **UI tests** last ran before the wording fixes; the package tests and the app build were re-run after them and
  pass.
- **Everything ran on the Debug build**; no release archive has been made.

## Where it is saved

- Local `main` and `feat/disclaimer`, both at `8aa82c3`. Nothing is pushed.
- Test results and pictures: `build/mac/20261211-180305/summary.md` and `build/mac/20261211-step4/` (git-ignored,
  on this Mac only).
- The plan leaves the GitHub upload setup (Xcode 16.4) alone, and it was left alone.

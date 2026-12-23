# LIGOWSKY screens and reports (demo data)

Made on 21 Nov 2026 from the Flutter app (`ligowsky_flutter/app`) with its built-in demo data (`DemoMode`): shooter
"Yugan", Perazzi MX8, 15 rounds and 6 finals at Kongunadu (KRC), Dr. Karni Singh (DKSR) and Moti Bagh (MBGC). This
is the same sample set the Swift app uses. Nothing here is a real shooter's rounds.

| Folder | What | Size |
|---|---|---|
| `Mobile App/Light`, `Mobile App/Dark` | Every phone screen, 23 screens (55 images) | 390 × 844 pt at 3× (1170 × 2532 px, iPhone 15/16 size) |
| `Web App/Light`, `Web App/Dark` | The same screens in a browser/desktop window with the sidebar | 1440 × 900 at 2× (2880 × 1800 px) |
| `PDF Reports/Analysis` | Analysis PDFs: all rounds, Training only, Competition only, per range; Finals analysis; one scorecard per final | |
| `PDF Reports/Preview` | The report package's own preview files (scorecard, analysis, finals scorecard) | |

Screens are numbered in app order: 01 Sign in, 02 Forgot password, 03 Create account, 04 Profile, 05 Home, 06 More
menu, 07 Home with a coach request, 08–11 Record (completed round, new round setup, target 1, mid round), 12 Record a
final, 13 Timer, 14 Rounds, 15 Round scorecard, 16 Share menu, 17 Finals list, 18 Final detail, 19 Analysis,
20 Analysis tables, 21 Finals analysis, 22 Schemes, 23 Settings. A long screen continues in "(2)", "(3)", ... as it
scrolls.

On 18 Dec 2026 the pictures of screens that have since changed were deleted: the round scorecard and Share menu
(15, 16), four Settings pictures (23) and the whole `PDF Reports/Scorecards` folder. The commands below make them
again from the current app.

On 23 Dec 2026 the pictures that showed the name of a microphone brand were deleted: Timer (13) in every
folder, and all Record pictures (08-12) in `Web App`.

To make them again:

```sh
cd ligowsky_flutter/app
SCREENS_OUT_DIR=<folder> flutter test test/screen_capture_test.dart
REPORT_EXPORT_DIR=<folder>/Analysis flutter test test/report_export_run_test.dart
```

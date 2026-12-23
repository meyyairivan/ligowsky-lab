# App review

Every screen and every report of both apps, captured on 9 Dec 2026 from the code as it was in the working folder,
with the demo data. To ask for a change, name the picture or the PDF.

| Folder | What | How it was made |
|---|---|---|
| `ios-screens/iphone-light`, `iphone-dark` | Every screen, sheet and dialog on the iPhone 18 Pro simulator, 57 pictures each, in seven flows (Start a round, Record targets, Timer, Rounds, Analysis, Schemes, Settings) | `LIGOWSKYUITests/ScreenTourUITests` with `TEST_RUNNER_SCREENS_DIR` |
| `ios-reports/pdf` | 19 PDFs from the Swift exporters: round scorecard, 6 Training & Competition reports, 4 Finals analyses, 6 Final scorecards, the 12 Seconds report and one round's shot record | `ReportExportRun` (TrapApp) and the TrapReports tests |
| `ios-reports/first-pages` | The first page of each PDF as a picture, and the scorecard's PNG export | rendered from the PDFs |
| `android-screens/phone-light`, `phone-dark` | Every screen at phone size (390 × 844), 57 pictures each; long screens are also shown scrolled ("(2)", "(3)") | `app/test/screen_capture_test.dart` with `SCREENS_OUT_DIR` (drawn by the app's own code in a test, not on the emulator) |
| `android-screens/wide-layout-light`, `wide-layout-dark` | The same screens in the wide layout (1440 × 900), 44 pictures each | same test |
| `android-reports/pdf` | 19 PDFs from the Dart exporters, the same set as iOS | `app/test/report_export_run_test.dart` and the trap_reports tests |
| `android-reports/first-pages` | The first page of each PDF as a picture | rendered from the PDFs |

Deleted on 18 Dec 2026, because the screens have since changed: the round scorecard, Share menu and some Settings
pictures in `ios-screens` and `android-screens`, and the folder `android-reports/round-scorecards`. The tests named
above make them again from the current app.

Deleted on 23 Dec 2026, because they showed the name of a microphone brand: the Timer pictures, and in the wide layout
all Record pictures too. The counts in the table are from before both deletions.

Made again on 23 Dec 2026 from the current app: the round scorecard (`00 Round scorecard`) in `ios-reports` and
`android-reports`, PDF and pictures.

Not here: the iPad screens (the iPad tour was not finished). The Sign in, Create account and Profile screens in
`android-screens` are reached from Settings → Account.

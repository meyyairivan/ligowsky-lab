# Logo review

Every place the logo appears, captured on 9 Dec 2026 from the code as it is in the working folder.
To ask for a change, name the picture (for example "3-opening-animation/iphone/iphone-dark-6-complete.png: caption too small").

Devices: Android emulator 1080 × 2400 (Android 16), iPhone 18 Pro and iPad Pro 13-inch simulators (iOS 27.2).

## 1-app-icon

| Picture | Shows | Change it in |
|---|---|---|
| `android-home-screen.png` | Launcher icon, bottom right | `ligowsky_flutter/app/android/app/src/main/res/mipmap-*/ic_launcher*.png` |
| `iphone-home-screen-light.png`, `-dark.png` | Home screen icon "LIGOWSKY LAB" | `LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (made by `Tools/brand/make_icon.swift`) |
| `ipad-home-screen-light.png`, `-dark.png` | The same on iPad | same file |

Not captured: Android's themed (single-colour) icon and the reminder's small notification icon
(`ligowsky_flutter/packages/trap_platform/android/src/main/res/drawable-*/ligowsky_stat_reminder.png`).

## 2-launch-screen

The screen the system draws before the app's first frame.

| Picture | Shows | Change it in |
|---|---|---|
| `android-launch-screen.png` | Android 12+: the app icon on the light ground | `ligowsky_flutter/app/android/app/src/main/res/values*/` (colour and theme) |
| `android-launch-screen-dark-theme.png` | The same with the app's Dark theme on: black ground (Android 12+) | `values-night-v31/styles.xml`, `values/colors.xml` (`launch_background_dark`) |
| `iphone-launch-screen.png`, `ipad-launch-screen.png` | iOS: the plain ground, no logo | `LIGOWSKY/Info.plist`, `LIGOWSKY/Assets.xcassets/LaunchBackground.colorset` |

## 3-opening-animation

Seven moments of the animation, in order, light and dark, per device:
`1-loop-drawing`, `2-clay-flying`, `3-crosshair-hit`, `4-burst`, `5-caption-words`, `6-complete`, `7-fading-into-app`.

- `android/` (profile build, the real app; its dark `7-fading-into-app` picture was deleted on 18 Dec 2026 with the other pictures of screens that have since changed), `iphone/` and `ipad/` (debug build, demo mode with `-intro`).
- Shapes and colours of the mark: `Tools/brand/make_logo_mark.js`, then run `node Tools/brand/make_logo_mark.js`
  (it writes the Swift and Dart data files; do not edit those by hand).
- Timing, size, caption: `Packages/TrapDesign/Sources/TrapDesign/LogoMark.swift` and
  `ligowsky_flutter/packages/trap_design/lib/src/logo_mark.dart` (keep the two the same).

## 4-round-scorecard-screen

Rounds → a round. The only screen inside the app that shows the logo (white tile on the header band).

The four pictures of this screen (iPhone and Android phone, light and dark) were deleted on 18 Dec 2026 with the other pictures of screens that have since changed;
the folder is empty until they are taken again.

| App | Change it in |
|---|---|
| iPhone | `Packages/TrapReports/Sources/TrapReports/ScorecardView.swift` (`ReportLogoTile`) |
| Android | `ligowsky_flutter/packages/trap_reports/lib/src/scorecard.dart`, `page.dart` (`logoTile`) |

The logo picture itself: `Packages/TrapReports/Sources/TrapReports/Resources/ligowsky-logo.png` and its copy
`ligowsky_flutter/packages/trap_reports/assets/ligowsky-logo.png` (a test keeps the two byte-identical).

## 5-exported-reports

What the shooter shares. Made by the Android (Dart) exporter from the demo data; the PDFs are included so you can zoom.

| Picture | Shows |
|---|---|
| `round-scorecard.pdf` | Round scorecard (its picture was deleted on 18 Dec 2026 with the other pictures of screens that have since changed) |
| `analysis-report-page1-header.png` | Analysis report, big header |
| `analysis-report-page2-footer-band.png` | Analysis report, the small logo on every later page |
| `finals-analysis-report-page1.png` | Finals analysis |
| `final-scorecard.png` | Final scorecard |

Change in: `ligowsky_flutter/packages/trap_reports/lib/src/` (`analysis_pdf.dart`, `finals_analysis.dart`,
`finals_scorecard.dart`, `scorecard.dart`) and the Swift twins in `Packages/TrapReports/Sources/TrapReports/`.
Not captured: the same PDFs from the iOS exporter.

## 6-sign-in-screens-not-in-release

Sign in shows the full logo with the name. These screens are kept in the code but nobody can reach them in the
released app (ADR-021). Pictures are from the Android app's screen-capture test, phone and wide layout.

Change in: `ligowsky_flutter/app/assets/brand/ligowsky-logo*.png` and
`Packages/TrapApp/Sources/TrapApp/Resources/Brand.xcassets/LigowskyLogo.imageset/`.

## 7-web-pages

`index-html.png`, `LIGOWSKY-html.png`: the project site's header (top left). File: `logo-ligowsky-light.png` in the project root.

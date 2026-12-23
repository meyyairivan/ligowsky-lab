# LIGOWSKY LAB on Google Play: store content

What goes into the Google Play listing, from section 6 of the Store Content Guide ("Later: what changes for Google
Play"). The App Store side is `docs/app-store.md`; texts approved there are reused here unless a row says otherwise.
The release key and the release build are in `docs/android/release.md`; the closed test and the production release
are phase A9 in `docs/android/phases.md` and are not part of this document.

All eight steps were approved on 11 Dec 2026; the description (step 3) and the screenshots (step 6) changed on
23 Dec 2026 for version 1.0.1 (4) and were approved again by the owner the same day. Nothing here has been entered in the Play Console, and nothing has been
uploaded to Google.

| Step | Guide row | State |
|---|---|---|
| 1 | App name | approved 11 Dec 2026 |
| 2 | Short description (80 characters) | approved 11 Dec 2026 |
| 3 | Description (4,000 characters); no keyword field | replaced with the App Store text of 1.0.1; approved 23 Dec 2026 |
| 4 | Icon, 512 × 512 PNG | approved 11 Dec 2026 |
| 5 | Feature graphic, 1024 × 500 | approved 11 Dec 2026 |
| 6 | Screenshots: phone, 7-inch tablet, 10-inch tablet | taken again for 1.0.1; approved 23 Dec 2026 |
| 7 | Data safety form and IARC age rating | approved 11 Dec 2026 |
| 8 | Video (a YouTube link, optional) | no video for the first release (owner, 11 Dec 2026) |

## 1. App name

- **Name on Google Play**: LIGOWSKY LAB (12 of 30 characters). The same name as on the App Store (ADR-028 as amended
  11 Dec 2026). Owner approved 11 Dec 2026.
- **In the app**: already LIGOWSKY LAB. The name under the icon is `android:label="LIGOWSKY LAB"` in
  `ligowsky_flutter/app/android/app/src/main/AndroidManifest.xml`; the screens read `AppConstants.displayName`.
  No app change was needed for this step.
- **Application id**: `com.arthagnanam.ligowsky`, unchanged. It is not shown to people and cannot be changed after
  the first upload.
- **Not in the name**: "Olympic", "ISSF" and "external microphone", for the same reason as on the App Store (other organisations'
  trademarks).

## 2. Short description

Google Play shows this line under the name (80 characters at most). It takes the place of the App Store subtitle,
which is too short for this field. 78 of 80 characters, owner approved 11 Dec 2026:

```text
Trap shot timer and scorecard: time every call, record 25 targets, no account.
```

Only words from the approved App Store text; "Olympic", "ISSF" and "external microphone" are left out as in the name.

## 3. Description

The App Store description, unchanged (1723 of 4,000 characters, plain text; paste the block as it is). Replaced on
23 Dec 2026 with the text the owner approved for the App Store that day (1.0.1), so both stores say the same.
**Approved for Google Play by the owner, 23 Dec 2026.** If the text in `docs/app-store.md` changes, change it here too.

```text
LIGOWSKY LAB is a precision shot timer, scorecard and performance analysis tool designed for Trap shooters.

TIME EVERY SHOT
• Measure the time from your call to your first and second shots, with millisecond-level timing.
• Capture the call and the shots through an external wireless microphone worn by the shooter (sold separately).
• Get ready for the next target with one tap, or choose automatic arming.

RECORD EVERY ROUND
• Record all 25 targets in station-by-station order.
• Track the direction and result of every target.
• Record hits with the first barrel, hits with the second barrel, or lost targets.
• Mark NO TARGET when the clay does not come.
• Undo entries when necessary.

ANALYSE YOUR PERFORMANCE
• Review performance by station, target direction and target angle.
• Examine hit and miss patterns across your rounds.
• View estimated clay break distance based on recorded shot timing.
• Save weather information with each round.

SHARE YOUR RESULTS
• Export scorecards as images or PDF files.
• Export your rounds in CSV format.
• Create full backups and restore your training records.

PRIVATE BY DESIGN
• No account or registration required.
• No advertisements.
• Core timing and scoring features work offline.
• Your records remain on your device unless you choose to share or export them.

BUILT FOR THE SHOOTING RANGE
LIGOWSKY LAB brings shot timing, structured scorekeeping and performance insights together in one dedicated Trap companion.

Works with external wireless microphones such as a Wireless Lavalier Mic Kit (Transmitter + Receiver). LIGOWSKY LAB is not affiliated with any shooting federation.

Weather data by Open-Meteo.com.

LIGOWSKY LAB is a product of Artha Gnanam Catalysts LLP.
```

- **Checked against the Android app** (by reading the screens' code, 11 Dec 2026, and again for the new text on
  23 Dec 2026): call to first and second shot on Record; analysis by trap angle; "12 Seconds" and "Automatic" in Settings; "NO TARGET"
  and "Undo" on Record ("Time T#" was removed on 18 Dec 2026); the analysis sections by direction, station and trap;
  break distance;
  weather with the Open-Meteo credit; Share round as "Image, PDF or CSV"; "Back up all rounds" and "Restore or
  import a backup" in Settings. Check every line again before each update.
- **No keyword field.** Google Play reads the name, the short description and the description. The App Store
  keywords are not entered anywhere and are not added to the description as a list (Google's metadata rules
  reject keyword lists).
- The last three paragraphs are required credits and disclaimers; keep them.

### Release notes

Google Play: at most 500 characters for each language. Version 1.0.1, the same sentences as Settings → About → What's
new (499 characters), **approved by the owner, 23 Dec 2026**:

```text
• Timing is now all on Record: tap 12 Seconds, call and shoot. The separate Timer page is gone.
• The microphone in the 12 Seconds button is green with an external microphone and red without one.
• Check your microphone in Settings, Microphone.
• Settings is shorter: the timer needs no tuning, and the timing offset is fixed at 149 ms.
• Use two fingers to enlarge the scorecard and the score strip.
• A new round starts with the scheme and type of your last round.
• The app no longer saves audio.
```

If 1.0.1 is the first version on Google Play, its readers never had the Timer page. The owner saw this remark and the
shorter text "First release on Google Play.", and approved the seven sentences.

## 4. Icon

Google Play takes the icon as a separate upload: 512 × 512 pixels, PNG, 1,024 KB at most. It rounds the corners
itself, so the picture fills the whole square.

- **File**: `build/store/play/02 Icon/icon-512.png` (not in git, like the App Store pictures).
- **Source**: `LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`, the same file the Android launcher
  icon is made from (`Scripts/android-icons.py`), so the store and the phone show the same picture. Owner approved
  the source 11 Dec 2026.
- **Made with**: `swift Tools/brand/make_play_icon.swift <source> "build/store/play/02 Icon/icon-512.png"` (Mac).
  It writes a 32-bit PNG, the format Google Play names; the picture has no transparent part. Make it again
  whenever the app icon changes.
- **Checked** 11 Dec 2026: 512 × 512, PNG, 8-bit RGBA, 87 KB. **Picture approved (owner, 11 Dec 2026).**

## 5. Feature graphic

The wide banner at the top of the Google Play listing: 1024 × 500 pixels, JPEG or 24-bit PNG with no transparency.
Required.

- **What it shows** (owner, 11 Dec 2026: "Logo and name"): the emblem of the app icon on the left; on the right
  "LIGOWSKY LAB" in Bebas Neue, "LIGOWSKY" in the logo's blue and "LAB" in its orange, and under it the approved
  subtitle "Trap shot timer & scorecard" in Inter; white ground, like the icon.
- **Not used**: `logo.jpeg` and the logo files made from it. Their wordmark reads "LIGOWSKY" without "LAB" and
  their tagline holds "Olympic", which stays out of store material.
- **File**: `build/store/play/03 Feature graphic/feature-1024x500.png` (not in git).
- **Made with**: `swift Tools/brand/make_play_feature.swift "build/store/play/03 Feature graphic/feature-1024x500.png"`
  from the repository root (Mac). Make it again when the icon, the name or the subtitle changes.
- **Checked** 11 Dec 2026: 1024 × 500, PNG, 8-bit RGB (no alpha), 91 KB; the group is centred with 54 px free at
  each side, so a crop at the edges loses nothing. **Picture approved (owner, 11 Dec 2026)**, with the
  name in the logo's blue and orange.
- **Google's rules for this picture**: no device frame, no words such as "free" or "best", no store badge, nothing
  important at the edges.

## 6. Screenshots

Google Play takes 2 to 8 pictures for each kind of device (phone, 7-inch tablet, 10-inch tablet), PNG or JPEG,
each side 320 to 3,840 pixels, and the long side at most twice the short side. That last rule is why the phone
set is 1080 × 1920: the everyday emulator `ligowsky_pixel` is 1080 × 2400 and its pictures would be refused.

- **Screenshots for 1.0.1** (23 Dec 2026): all 18 taken again, because the Timer screen is gone. Picture 01 is Record
  with a timed target; the sample names are "Shooter" and "Trap Gun" (`DemoMode`, with `store: true`). The script
  printed "ok" for all 18, and each one was looked at. They are in the Desktop folder `LIGOWSKY LAB Android 1.0.1`.
  **Approved by the owner, 23 Dec 2026.** The approvals below are the history of the 1.0.0 pictures, which must not be used.
- **The six screens**, the same and in the same order as on the App Store, light theme, demo data: 01 Record with a
  call-to-shot time (the file keeps the name `01-timer`), 02 Record during a round, 03 a finished round ("Round complete"),
  04 Analysis by direction and station, 05 the scorecard, 06 Home.
- **The three sets** (not in git):

  | Folder in `build/store/play` | Emulator | Device profile | Size |
  |---|---|---|---|
  | `04 Screenshots phone` | `ligowsky_store_phone` | `pixel_2` | 1080 × 1920 |
  | `05 Screenshots tablet 7-inch` | `ligowsky_store_tab7` | `Nexus 7 2013` | 1200 × 1920 |
  | `06 Screenshots tablet 10-inch` | `ligowsky_store_tab10` | `Nexus 10`, turned to portrait | 1600 × 2560 |

- **Made with**: `bash ligowsky_flutter/tool/store_screenshots.sh` (all three; or `phone`, `tab7`, `tab10`). It
  starts each emulator without a window, sets a plain status bar (9:41, Wi-Fi, full battery), runs
  `app/integration_test/store_shots_test.dart` and takes the emulator's screen each time the test prints
  `STORE_SHOT <name>`, then checks that each set has six pictures of the right size. The test is skipped unless
  the build defines `STORE_SHOTS`, so `flutter test integration_test` is unaffected.
- **Demo mode**: `DemoMode.makeApp(store: true)` (iOS: `-store`): the demo timer shows no "Demo mode" note and
  reads a voice and a peak level. Only the demo entry point and tests can turn it on; the shipped app cannot.
- **The emulators** use the system image already installed (`system-images;android-36;google_apis;arm64-v8a`):

  ```sh
  avdmanager create avd -n ligowsky_store_phone -k "system-images;android-36;google_apis;arm64-v8a" -d pixel_2
  avdmanager create avd -n ligowsky_store_tab7  -k "system-images;android-36;google_apis;arm64-v8a" -d "Nexus 7 2013"
  avdmanager create avd -n ligowsky_store_tab10 -k "system-images;android-36;google_apis;arm64-v8a" -d "Nexus 10"
  # Nexus 10 is a landscape device: in ~/.android/avd/ligowsky_store_tab10.avd/config.ini set
  # hw.lcd.width=1600 and hw.lcd.height=2560
  ```

- **Checked** 11 Dec 2026: the script printed "ok" for all 18 pictures and "All tests passed" for each set;
  `flutter analyze` on the app: no issues; the app's tests: 312 passed, 49 skipped (after the clock fix and the tablet page changes); `check_hardcoded` and
  `check_interfaces` passed. Emulators only: no real phone or tablet.
- **Tablet clock, fixed 11 Dec 2026** (owner: "Fix the tablet clock"). The clock of the status bar could not be
  seen on a tablet: it is dark and sat over the black sidebar. The sidebar now starts under the status bar
  (`_Sidebar` in `app/lib/screens/app_shell.dart`, test in `app/test/screens_test.dart`), and the two tablet sets
  were taken again: the script printed "ok" for all 12, and the clock reads 9:41 in the pictures.
- **Empty space on the tablet pages, changed 11 Dec 2026** (owner: "Fix the empty space on the tablet Timer and
  scorecard"; both apps). On the Timer page of a tablet the call-to-shot time is shown four times as large
  (`BWFont.readoutLargeSize`, scaled down to the panel's width). On the round's page the 12 Seconds shot record
  is a second sheet under the scorecard, on every size, when the round has such times. All 18 pictures were
  taken again: "ok" for all 18. The 10-inch Timer page still has free space under the microphone card.
- **Approval**: the 18 pictures were approved on 11 Dec 2026, then taken again after the Timer and round pages
  changed. **The changed Timer and scorecard pictures of the two tablet sets are approved (owner, 11 Dec 2026)**,
  so all 18 are approved as they are now.
- No sign-in or coach screen, no pictures of guns. Run the script again and ask again if a pictured screen changes.

## 7. Data safety form and age rating

Owner approved 11 Dec 2026. The answers match the App Privacy answers for Apple (`docs/app-store.md`) and the
privacy policy (`docs/privacy.md`). Type them as they are; if Google has reworded a question, answer it honestly
from the facts in the "Why" column.

### Data safety form

| Google's question | Answer | Why |
|---|---|---|
| Does your app collect or share any of the required user data types? | Yes | Only the approximate location, for the weather |
| Is all of the user data collected by your app encrypted in transit? | Yes | The one request goes to `https://api.open-meteo.com` |
| Account creation | Username and password | The optional account of Settings → Account (ADR-032). It exists only on the device, but a reviewer sees a "Create account" screen (owner, 11 Dec 2026) |
| Delete account URL | The privacy policy link | Its "Deleting" paragraph gives the steps: Settings → Account → Delete account, or Settings → Erase all data. Proposed link: https://www.meyyairivan.com/ligowsky-privacy.html, the one the App Store page uses; the owner confirms it for Google Play |
| Data type | Location → Approximate location | Rounded to two decimals (about 1 km) before it leaves the phone |
| Collected? | Yes | Sent once per round to Open-Meteo |
| Shared? | Yes | Open-Meteo is another company and there is no contract with it, so it is declared as shared, the safer answer (owner, 11 Dec 2026) |
| Processed ephemerally? | Yes | We keep no copy; only the weather that comes back is saved with the round, on the device |
| Required or optional? | Optional | It is sent only when the shooter allows location; everything works without it |
| Purpose (collected and shared) | App functionality | To fill in the range weather |
| Every other data type | Not collected, not shared | Rounds, the profile and the account's details stay on the device; audio is not saved; no analytics, no ads, no crash SDK |

Expected on the store page: "This app may share these data types with third parties: Location" and "This app may
collect these data types: Location".

The microphone needs no Data safety entry: the sound is measured on the device and never sent. The permissions in
the release (`RECORD_AUDIO`, `ACCESS_COARSE_LOCATION`, `INTERNET`, `ACCESS_NETWORK_STATE`, `POST_NOTIFICATIONS`)
agree with these answers: coarse location only, no fine location, no advertising ID.

### Age rating (IARC questionnaire)

| Question | Answer |
|---|---|
| Category | Utility, productivity, communication or other (not a game) |
| Violence, blood, fear | No |
| Sexual content, nudity | No |
| Bad language | No |
| Drugs, alcohol, tobacco | No |
| Gambling, simulated or real | No |
| Users can interact or exchange content | No |
| Shares the user's location with other users | No |
| Digital purchases | No |
| Unrestricted internet access (a browser) | No |

Expected result: the lowest rating (Everyone, PEGI 3). **The weapons question**: the app shows no pictures of
guns, but it is for a shotgun sport and the optional Profile page has text fields for the arms license and weapon
details. Read the question as Google words it on the day and answer it honestly; Google calculates the rating.

### Other "App content" declarations

| Declaration | Answer |
|---|---|
| Target age groups | 13–15, 16–17, 18 and over (owner, 11 Dec 2026). None under 13: the app is not aimed at children (privacy policy) and the children's-app rules would apply |
| Ads | No ads |
| App access | All of the app works without signing in or special access |
| Advertising ID | Not used |
| News app, health app, financial features, government app | No to each |
| App category | Sports |
| Contact email | ligowskylab@meyyairivan.com |
| Privacy policy | Proposed: https://www.meyyairivan.com/ligowsky-privacy.html, the one the App Store page uses; the owner confirms it for Google Play |
| Price | Free; no in-app purchases (ADR-024) |

## 8. Video

**No video for the first release** (owner, 11 Dec 2026). The field stays empty; the listing is complete without it.

If one is added later: Google Play takes a YouTube link, not an upload. The video must be public or unlisted, with
no ads and no age restriction, and show the app itself. It can be added at any time without a new app review. The
reviewer test video for Apple (`docs/app-store.md`, review notes) is a private test clip and is not this video.

## Open before the listing can be filled in

- The owner's confirmation of the two links the App Store page already uses: privacy policy
  https://www.meyyairivan.com/ligowsky-privacy.html (also the Delete account URL in section 7) and support
  https://www.meyyairivan.com/support.html.
- A Play Console developer account, and the owner's go-ahead for every upload.
- The closed test and the production release: phase A9 in `docs/android/phases.md` (12 testers for 14 days on a new
  personal account), not started.
- The release build and its key: `docs/android/release.md`.
- The pictures were made on emulators; no real Android phone or tablet has been used for them.

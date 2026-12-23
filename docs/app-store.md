# App Store publishing

What is in the code, what is in App Store Connect, and the order to do it in.

## In the repository

| Item | Where | Status |
|---|---|---|
| Bundle id `com.arthagnanam.ligowsky`, display name LIGOWSKY LAB, category Sports, iOS 17, iPhone + iPad | `project.pbxproj` | done |
| Microphone and location usage strings | `project.pbxproj` (`INFOPLIST_KEY_…UsageDescription`) | done; keep accurate |
| Privacy manifest (no tracking, one collected type: coarse location for the weather, not linked; required‑reason APIs) | `LIGOWSKY/PrivacyInfo.xcprivacy` | done |
| App icon 1024 | `Assets.xcassets/AppIcon` | done: the colour LIGOWSKY LAB icon, final for submission (owner, 11 Dec 2026); the earlier plan to redo it in the B&W system is dropped |
| Launch screen | generated (`UILaunchScreen_Generation`) | done |
| Versioning | `MARKETING_VERSION` (shooter‑visible, e.g. 1.0.0), `CURRENT_PROJECT_VERSION` (build, increases every upload) | **1.0.1 (2)** in the project since 23 Dec 2026, prepared as the first update, not uploaded. Before it: 1.0.0 (1) (checked in the built app, 11 Dec 2026), the same number as Android (decision V2 in `docs/release-2/README.md`, owner 1 Dec 2026); the first App Store upload uses it. Local builds of the native app before that were 8.0.0 (1); 7.0.7 (8) was the last hybrid build, under the old bundle id |
| Archive and upload | `Scripts/archive.sh`, `ExportOptions.plist` | done |
| Export compliance | `ITSAppUsesNonExemptEncryption = NO` in the app target (only HTTPS to a public API, PBKDF2 password hashing and the Keychain, all exempt), so App Store Connect stops asking on each upload | done (10 Dec 2026) |

## App Privacy answers (nutrition label)

Store Content Guide 3.13, owner approved 11 Dec 2026. This replaces the earlier answer "Data Not Collected": the
weather fill sends the position to another company's service, and Apple counts data sent off the device as
collected even when it is not kept. `LIGOWSKY/PrivacyInfo.xcprivacy` declares the same thing.

| Apple's question | Answer | Why |
|---|---|---|
| Do you collect data? | Yes | Only the approximate location, for the weather |
| Data type | Location → Coarse Location | Rounded to two decimals (about 1 km) before it is sent to Open‑Meteo |
| Purpose | App Functionality | To fill in the range weather |
| Linked to the user? | No | No account, name or identifier is sent |
| Used for tracking? | No | No ads, no analytics |
| Everything else | Not collected | Rounds, audio, profile and the optional account stay on the device |

Expected label on the App Store page: **"Data Not Linked to You: Location"**.

The optional profile (a name for the scorecard and a photo) and the optional on-device account (ADR‑032: name,
email, mobile and the athlete details: country, date of birth, category, national and ISSF ID, arms license number
and type, weapon details) are stored on the device only and never transmitted, so they are not collected. No
sign-in is needed (ADR‑021, guideline 5.1.1(v)): the app opens on Home.

## Review notes (paste into App Store Connect)

Review information (Store Content Guide 3.15). **Sign-in required: No.** The contact's name, phone and email and the
link of the reviewer test video come from the owner; the video line below stays "(link)" until then.

```text
LIGOWSKY LAB is a shot timer and scorecard for trap, a clay target shooting sport. It is free: no in-app purchases, no subscriptions, no ads.

SIGN-IN: Not required. The app opens on Home and every feature works without an account. An account is optional (Settings → Account); it is stored on the device only, there is no server. Settings → Account → Delete account removes it. Settings → Erase all data removes everything the app has stored.

MICROPHONE: LIGOWSKY LAB uses an external wireless microphone worn by the athlete, or the iPhone's built-in microphone, solely while the timer is running, to detect the athlete's call and gunshots for call-to-shot timing. Audio is processed in real time in memory on the device, is never uploaded and is not saved. At a shooting range the shooter wears an external wireless microphone (sold separately) and its receiver is plugged into the iPhone. You do not need one for this test: in a quiet room the iPhone's own microphone is enough.

HOW TO TEST THE TIMER WITHOUT A RANGE:
1. Open Record. Type any range name, pick Field 1 and tap "Start round".
2. Tap "12 Seconds" and allow the microphone.
3. Within 12 seconds say "pull" loudly, then clap twice within one second.
4. The target card on Record shows the times from the call to each clap and asks for the direction and result.
5. Tap a direction and a result, then tap "12 Seconds" for the next target.

VIDEO: (link) shows the app timing real shots at a range.

LOCATION: Optional. Used once per round to fill in the weather from Open-Meteo, with the approximate position only. The app works without it.

DATA: Everything stays on the device. The user can export it as CSV, PDF or a backup file.
```

Open before submission:

- **The clap test is not verified on a real iPhone.** The description says timing needs an external wireless
  microphone; the notes tell the reviewer the phone's own microphone is enough in a quiet room. Try steps 1 to 5 on
  an iPhone with no receiver. If they fail, change the MICROPHONE paragraph and rely on the video.
- **Reviewer test video** (about 1 minute at the range: the shooter, the call, the clay, the shot, then the phone
  screen with the time; two or three targets; YouTube "Unlisted" or a Drive link anyone can view). Without it the
  common rejection is "we could not test the main feature".
- "Olympic" and "ISSF" are left out of the notes as well, by choice; the guide forbids them only in the name,
  subtitle and keywords.

These notes describe ADR‑021 as amended by ADR‑032 (9 Dec 2026): no sign-in wall, so guideline 5.1.1(v) has nothing
to object to; the optional account can be deleted in the app (Settings → Account → Delete account), as the same
guideline asks, and Erase all data is offered as well. Release builds show no Coach role, no Apple or Google button
and no coach links (guideline 2.1): they need the server.

**The app is free (ADR‑024, 1 Dec 2026).** Nothing is sold: no in-app purchase, no subscription, no ads, no
StoreKit code. Price tier: Free. No Paid Applications Agreement is needed for a free app (the Free Apps agreement is
part of the Developer Program). The review notes say so.

## Listing

- **Name**: LIGOWSKY LAB (30 chars max; the repository, project and bundle id keep the short `LIGOWSKY` identifier). **Subtitle**: Trap shot timer & scorecard (27 of 30 characters).
- **Keywords** (92 of 100 bytes): trap,shotgun,clay,shooting,clay target,range,training,practice,coach,score,stats,bunker,shot
- **Not in the name, subtitle or keywords**: "Olympic", "ISSF" and "external microphone" (other organisations' trademarks; Apple rejects them in these fields, Store Content Guide 3.1). Owner approved 11 Dec 2026.
- **Promotional text** (161 of 170 characters; can be changed at any time without review):

  > Time every call to the millisecond, record your 25 targets station by station, and see where you lose targets. No account needed. Your rounds stay on your phone.

- **Description** (1723 of 4,000 characters, plain text; paste the block as it is). The owner's wording of 14 Dec 2026,
  corrected for 1.0.1 on 23 Dec 2026 (approved by the owner the same day): "Export shooting data" is now "Export your
  rounds", "re-time" is out (the button is gone), "default timing" is now "automatic arming", and the NO TARGET line
  says the clay does not come. The last three paragraphs are required credits and disclaimers; keep them. Check
  every line against the app again before each update (guideline 2.3).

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

- **What's New in This Version**, 1.0.1 (the same sentences as Settings → About → What's new; approved by the
  owner, 23 Dec 2026):

```text
• Timing is now all on Record: tap 12 Seconds, call and shoot. The separate Timer page is gone.
• The microphone in the 12 Seconds button is green with an external microphone and red without one.
• Check your microphone in Settings, Microphone.
• Settings is shorter: the timer needs no tuning, and the timing offset is fixed at 149 ms.
• Use two fingers to enlarge the scorecard and the score strip.
• A new round starts with the scheme and type of your last round.
• The app no longer saves audio.
```

- **Screenshots for 1.0.1** (23 Dec 2026): all 12 taken again, because the Timer screen is gone. Picture 01 is Record
  with a timed target; the sample names are "Shooter", "Trap Gun" and no maker's name (`DemoMode`, with `-store`).
  Approved by the owner on 23 Dec 2026. The next paragraph is the history of the 1.0.0 pictures.
- **Screenshots** (Store Content Guide 3.4): six for each device, light mode, demo data, made by
  `Scripts/store-screenshots.sh` (the UI test `StoreScreenshotsUITests`, launch arguments `-demo -store`). iPhone
  6.9-inch 1320 × 2868 and iPad 13-inch 2064 × 2752; the script checks every size. Order: 01 Timer with a
  call-to-shot time, 02 Record during a round, 03 a finished round ("Round complete"), 04 Analysis by direction and
  station, 05 the scorecard, 06 Home. Output: `build/store/screenshots/03 Screenshots iPhone` and
  `04 Screenshots iPad` (the folder names of the guide's section 5). No sign-in or coach screen, no pictures of guns.
  The shooter's name in the demo data, "Yugan", stays in the pictures (owner, 11 Dec 2026).
  The 12 pictures were approved by the owner on 11 Dec 2026. Later that day two pictured screens changed at the
  owner's request (the bigger readout on the iPad Timer page; the 12 Seconds shot record as a second sheet under
  the scorecard, visible in the iPhone scorecard picture) and all 12 were taken again: the script printed "ok"
  for all 12. **The changed pictures (iPad 01-timer, iPhone 05-scorecard) are approved (owner, 11 Dec 2026)**, so all 12
  are approved as they are now. Run the
  script again and ask again if a pictured screen changes.
- **Support URL and privacy policy URL**: two pages on the owner's public website, www.meyyairivan.com (Store
  Content Guide 3.11: a public page that opens without signing in; a private GitHub page is not accepted). The text
  is `docs/support.md` and `docs/privacy.md`; the copies and the remarks for the website were handed over on
  11 Dec 2026. **Links in use on the App Store page** (read there on 23 Dec 2026):
  privacy https://www.meyyairivan.com/ligowsky-privacy.html, support https://www.meyyairivan.com/support.html,
  website https://ligowskylab.com. Before each update, open each in a private browser
  window first.
- **Disclaimer**: `docs/disclaimer.md`, the same words as Settings → About → Disclaimer (ADR‑034). It names no
  artificial intelligence, exercise suggestions or recommendations: the app's analysis is arithmetic done on the device.

## App Store Connect record

Owner approved 11 Dec 2026 (Store Content Guide 3.9, 3.10, 3.12, 3.14, 3.16). Type these values as they are.

| Field | Value |
|---|---|
| Primary category | Sports |
| Secondary category | Utilities |
| Copyright | `2026 Artha Gnanam Catalysts LLP` (no © sign; Apple adds it) |
| Age rating | "None" or "No" to every content question; expected result 4+ (see below) |
| Price | Free; no in-app purchases |
| Countries | All except mainland China (a Chinese government licence is needed there) |
| Europe | The 27 EU countries open once Apple has verified the EU contact details |
| Release | Manual: after approval the app goes live only on the owner's go-ahead |
| Version | 1.0.1, build 2 (as in the project), with the "What's New" text above. 1.0.0 (1) was the first version |
| Sign-in required | No |

- **Age rating, the weapons question.** The app shows no violence, no pictures of guns, no chat, no web browsing,
  no ads, no gambling and no content made by other users, so the guide expects 4+. But it is for a shotgun sport,
  and the optional Profile page has text fields for the arms license and weapon details. Read the questionnaire's
  weapons question as Apple words it on the day and answer it honestly; if the answer is not "None", the rating may
  be higher than 4+. Apple calculates the number; it cannot be chosen.
- **For the owner to confirm**: that the LLP owns the app and its code (the copyright line), and the EU contact
  details (address, phone, email) that Apple verifies before the app opens in Europe.
- **Still to come from the owner**: the two page links, the review contact (name, phone with country code, email),
  the reviewer test video link, the clap test on a real iPhone, and the signed approval sheet (guide section 4).
- Google Play (guide section 6): the store content is in `docs/android/play-store.md` (started 11 Dec 2026); its
  Data safety answers match the App Privacy answer above.

## Order of work

1. Apple Developer Program membership; create the App ID and the app record in App Store Connect with the bundle id.
2. `Scripts/archive.sh` → TestFlight internal testing (you), then external testing (Yugan, Khalid, Pittu). External
   TestFlight needs a short beta review; the review notes above work for it too.
3. Fix what the range finds. Run the detector regression set on the final build.
4. Screenshots, listing text, privacy answers, export compliance.
5. Submit for review. Expect questions about the microphone; the notes answer them.

## Accessibility and quality gates before submission

- Dynamic Type up to accessibility sizes on Record and Timer without clipped controls.
- VoiceOver labels on every target entry button ("Station 3, target 11, left", "Hit first barrel").
- Dark mode on every screen. Reduce Motion respected (no spring overshoot).
- 44 pt targets everywhere; the NO TARGET bar and result buttons at least 56 pt tall for gloved hands.
- No crash with the microphone denied, location denied, Low Data Mode, Airplane Mode, disk nearly full.

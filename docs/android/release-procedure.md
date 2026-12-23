# LIGOWSKY LAB: how to release on Android (Google Play)

Use this for the first release on Google Play and for every update after it. Work from top to bottom and tick each box.
Written on 23 December 2026, with Flutter 3.50.0. Updated the same day, after the project was set to 1.0.1, build 4. The iPhone and iPad document is `docs/release-procedure.md`.

---

## Where Android stands now

**Version 1.0.1, build 4. Prepared on this Mac. By the project's records, nothing has been sent to Google and the app is not on Google Play.** These records cannot see your Google account, so correct this line if you already have one.

The app itself has the same changes as iPhone 1.0.1: timing on Record, no Timer page, microphone in Settings, and Finals with the weather and the scorecard.

| Part | Status |
|---|---|
| App code | Ready. Saved and committed on this Mac on 23 December 2026. |
| Tests | Passed. See the table below. |
| Release build | **Open.** The owner wants to build later. A trial passed on 23 December 2026 with a throwaway key, before the change to 1.0.1. |
| Version number | 1.0.1, build 4. Confirmed by the owner on 23 December 2026. |
| What's new inside the app | Done. The same seven sentences as on iPhone. |
| Google Play texts | Ready in `docs/android/play-store.md`: the description approved for the App Store, and the release notes. **The owner's approval for Google Play is open.** |
| 18 store pictures | Taken again on 23 December 2026 and checked. They are in the hand-over folder. **The owner's approval is open.** The older ones in `build/store/play` must not be used. |
| Hand-over folder | Made: `LIGOWSKY LAB Android 1.0.1` on the Desktop |
| Icon and wide banner | Approved on 11 December 2026 |
| Signing key | **Open.** None is set up on this Mac. |
| Google Play developer account | **Open.** None is recorded. |
| Real Android phone | **Open.** Not done with this version. |

**What the owner decides or does next, in this order**

1. Read the texts and look at the 18 new pictures, then approve them (step 8).
2. Decide about the release notes. If 1.0.1 is the first version on Google Play, its readers never had the Timer page. A short text such as "First release on Google Play." fits better.
3. Open the Google Play developer account (part A1). Start early: it can take weeks.
4. Make the signing key and two backups of it (part A2).
5. Test on a real Android phone with the external microphone (step 9).

**Tests on Android, 23 December 2026**

| Test | Result |
|---|---|
| Rules and scoring | 93 passed |
| Storage | 70 passed |
| Weather | 15 passed |
| Reports | 29 passed |
| Design system | 53 passed, 2 skipped |
| Platform and files | 21 passed |
| Shot timer | 87 passed. **The range recording tests did not run**: there are no range recordings in the project. |
| Project checks | 24 passed |
| App | 325 passed, 45 skipped: they only make pictures on request |
| Finals weather and scorecard on the Android emulator | Seen working, in light mode, with real weather |

---

**How far each part of this procedure is proven**

| Part | Status |
|---|---|
| Step 6 (tests) | Done on 23 December 2026 for 1.0.1, build 4. The same checks were run in two parts at the same time, not with the single command. |
| Step 7 (release build) | Tried on 23 December 2026 with a throwaway key. Not done with the real key. |
| Step 5 (pictures) | Done on 23 December 2026 for 1.0.1. |
| Part A2, steps 9 and 10 | Written from the project's own papers. Not done yet. |
| Parts A1, A3, A4 and steps 11 to 15 | Written from Google's help pages, read on 23 December 2026. Google can rename buttons, so trust the screen if it differs. |

**Four rules**

1. Nothing goes to Google, to GitHub or into a commit without the owner's clear yes for that one step.
2. The signing key and its password never go into the project folder, a chat, an email or a picture. Only the owner types the password.
3. A build number that was uploaded can never be used again.
4. A released version cannot be taken back from phones that have it. A mistake is fixed with a new version.

**Words used here**

| Word | Meaning |
|---|---|
| Version | The number users see, for example `1.0.1` |
| Build | The number of the upload, for example `4`. Google calls it the version code. |
| NEW | The version you are preparing. Put the real number in its place. |
| AAB | The file you upload to Google Play |
| APK | The file you can put on a phone yourself |
| Track | A place for a release: internal testing, closed testing, open testing or production |
| Production | The track for all users |

Run every command from the project folder. Start with this one:

```bash
cd ~/Desktop/ligowsky-lab
```

---

# Part A. Only once, before the first release

## A1. Open the Google Play developer account

Google has two kinds of account. **For LIGOWSKY LAB choose Organization**, because the app belongs to a company, Artha Gnanam Catalysts LLP. Google asks companies to use this kind.

| | Organization | Personal |
|---|---|---|
| For | Companies | Students, hobby |
| Needs a D-U-N-S number | Yes, free | No |
| 12 testers for 14 days before the release | Not required | Required for accounts made after 13 November 2023 |

- [ ] Find the company's D-U-N-S number. It is a company number from Dun & Bradstreet. If the company already gave one to Apple, it is the same number. A new one can take up to 30 days.
- [ ] Have ready: the company registration paper, an identity document, an email address and a phone number. The company name must be exactly the same on the registration paper and at Dun & Bradstreet.
- [ ] Check that you are happy to show the public email address and phone number. Google shows them on the store page of a company.
- [ ] The owner opens the account, pays Google's one-time fee (25 US dollars in Google's guide; check the amount on the payment page) and finishes the identity check.

Claude cannot do this step: it needs your identity papers, payment and password.

## A2. Make the signing key

The key proves that an update comes from you. Do this yourself in Terminal. Claude must not see the password.

- [ ] Make a folder outside the project:

```bash
mkdir -p ~/ligowsky-signing
```

- [ ] Make the key. It asks for a new password and for the company name:

```bash
keytool -genkeypair -v -keystore ~/ligowsky-signing/ligowsky-release.jks -storetype PKCS12 -keyalg RSA -keysize 4096 -validity 10000 -alias ligowsky
```

- [ ] With a text editor, make the file `key.properties` in the same folder, with these four lines:

```properties
storeFile=ligowsky-release.jks
storePassword=<your password>
keyAlias=ligowsky
keyPassword=<the same password>
```

- [ ] Put the password in a password manager.
- [ ] Copy `ligowsky-release.jks` to two safe places that are not this Mac.

Google keeps the final app key for you (Play App Signing). Your own key is then only the upload key. If you lose it, the account owner can ask Google for a reset.

## A3. Create the app in Play Console

- [ ] **The owner says yes to creating the app.**
- [ ] In Play Console, click **Create app** and fill in:

| Field | Answer |
|---|---|
| App name | LIGOWSKY LAB |
| Package name | `com.arthagnanam.ligowsky` (it can never be changed after the first upload) |
| App or game | App |
| Free or paid | Free |
| Contact email | ligowskylab@meyyairivan.com |

- [ ] The owner reads and accepts Google's declarations and the Play App Signing terms, then clicks **Create app**.

## A4. Answer Google's questions about the app

All approved answers are in `docs/android/play-store.md`, section 7. The most important ones:

| Question | Answer |
|---|---|
| Privacy policy | `https://www.meyyairivan.com/ligowsky-privacy.html` (the page exists; the owner confirms it is the right one) |
| Data collected or shared | Yes: approximate location only, for the weather. Optional. |
| Encrypted while it is sent | Yes |
| Account creation | Username and password. The account is optional and stays on the phone. |
| Link for deleting an account | The privacy policy page |
| Ads | No |
| Access to the app | Everything works without signing in |
| Age groups | 13 to 15, 16 to 17, 18 and over |
| Category | Sports |
| Weapons question in the age rating | Read Google's exact words on the day and answer honestly |

- [ ] Open the privacy page in a private browser window. It must also be true for the Android app and explain how to delete the account.
- [ ] Fill in every item that Play Console shows as a setup task. The release button stays off until they are finished.
- [ ] Look at the preview of the Data safety section and compare it with the table above.

---

# Part B. For every release

## Step 1. Look at what will be released

- [ ] See which files are changed and not yet committed:

```bash
git status --short
```

- [ ] See the version and build now in the project:

```bash
(cd ligowsky_flutter && dart run tool/version.dart)
```

- [ ] In Play Console, check the live version and the highest build number ever uploaded.
- [ ] Write a short list of what changed for the user since the live version.

## Step 2. Set the version and the build

- [ ] The version is higher than the live one.
- [ ] The build is higher than **every** build uploaded before, also in the test tracks.
- [ ] The owner agrees to both numbers.
- [ ] Change the version by hand in two files:
  - `ligowsky_flutter/app/pubspec.yaml`, the line `version: 1.0.1+4` (version, plus sign, build);
  - `ligowsky_flutter/app/lib/app_settings.dart`, the lines `version` and `build`.
- [ ] Run the second command of step 1 again. It must show the new numbers. It gives an error if the two files differ.

To raise only the build by one, in both files at once:

```bash
(cd ligowsky_flutter && dart run tool/version.dart bump)
```

## Step 3. Write "What's new" inside the app

- [ ] Open `ligowsky_flutter/app/lib/whats_new.dart`.
- [ ] Add a new entry **at the top** of the list, with exactly the new version number:

```dart
WhatsNewEntry('NEW', [
  'First change, in one short sentence.',
  'Second change.',
]),
```

The tests fail unless all of these are true:

- the first entry has the same version as the project;
- there are not more than 8 lines;
- each line has 10 to 120 characters;
- no line contains a web address.

If the iPhone app has the same changes, use its approved sentences, in `Packages/TrapApp/Sources/TrapApp/WhatsNew.swift`. People who install the app for the first time do not see this page.

## Step 4. Update the Google Play texts

The texts are in `docs/android/play-store.md`. Change them there first, then copy them to Google.

| Text | Limit |
|---|---|
| App name | 30 characters |
| Short description | 80 characters |
| Full description | 4,000 characters |
| Release notes | 500 characters for each language |

- [ ] The description is the same as the approved one in `docs/app-store.md`. Read each line and check that it is true on Android.
- [ ] Write the release notes in `docs/android/play-store.md`. Google allows only 500 characters, much less than Apple. The seven sentences for 1.0.1 just fit: 499 characters.
- [ ] No list of keywords in the description. Google does not allow it.
- [ ] If the microphone, the location or the stored data changed, also update the Data safety answers and `docs/privacy.md`.

**Words that must not appear** in the app, the store text, the pictures or the website:

- Repeat, Repeated Shot
- Release Delay, Release Time, Reaction Time
- Recommended Choke, or any link between distance and choke
- Controls, Commands or Triggers Trap Machine
- Shooting Data, Doctor Shooting
- The words on the owner's private list. They are not written here, so that the project stays at zero.

- [ ] Search the app code and the store document:

```bash
grep -rniE 'repeated shot|release (delay|time)|reaction time|recommended choke|shooting data|doctor shooting' ligowsky_flutter/app/lib ligowsky_flutter/packages/*/lib docs/android/play-store.md
```

Read each line it finds. A code comment is not shown to users. A text on a screen or in the store is a problem.

- [ ] Search once for each word on the private list. Put the word in place of `WORD`. It must find nothing:

```bash
git grep -niw 'WORD'
```

## Step 5. Take the store pictures

Take new pictures whenever a screen shown in them has changed.

| Device | Size in pixels | Number |
|---|---|---|
| Phone | 1080 × 1920 | 6 (Google allows 2 to 8) |
| 7-inch tablet | 1200 × 1920 | 6 (at least 4, not more than 8) |
| 10-inch tablet | 1600 × 2560 | 6 (at least 4, not more than 8) |

- [ ] Copy the old pictures to another folder if you want to keep them. The script **deletes the old ones first**.
- [ ] Run the picture script. It starts three Android emulators, one after the other:

```bash
bash ligowsky_flutter/tool/store_screenshots.sh
```

- [ ] The script says `ok` for all 18. They are in `build/store/play`. For 1.0.1 the script ran in a separate copy, so that folder still has the pictures of 11 December.
- [ ] Open all 18 at full size and check:
  - the name is "Shooter" and the gun is "Trap Gun";
  - no real person, no maker's name, no picture of a gun;
  - no screen or button that is gone from the app;
  - the scorecard shows the new version number;
  - the clock shows 9:41.

One of Google's pages asks for tablet pictures in the shape 9:16; another also allows 10:16. Ours are 10:16. If Play Console refuses them, take them again in 9:16, for example 1080 × 1920 or 1440 × 2560.

The icon (`02 Icon`) and the wide banner (`03 Feature graphic`) are in the same folder. Make them again only if the logo or the name changes.

## Step 6. Run all the tests

- [ ] Run everything with one command:

```bash
bash ligowsky_flutter/tool/ci.sh --no-apk
```

- [ ] Write down what was **skipped**. Skipped is not the same as passed. The range recording tests do not run until there are range recordings in the project.
- [ ] If a test fails, stop. Correct the app, then run step 6 again.

## Step 7. Make the release build

This is the way that worked on this Mac on 23 December 2026. It sends nothing. It needs the key from part A2.

- [ ] Make the file for Google Play (AAB). Put the version and build in place of `NEW`:

```bash
(cd ligowsky_flutter/app && LIGOWSKY_KEY_PROPERTIES=~/ligowsky-signing/key.properties flutter build appbundle --release --split-debug-info=build/symbols/NEW)
```

- [ ] Make the file for your own phone (APK), from the same code:

```bash
(cd ligowsky_flutter/app && LIGOWSKY_KEY_PROPERTIES=~/ligowsky-signing/key.properties flutter build apk --release --split-debug-info=build/symbols/NEW)
```

Without the key both commands stop with the reason. They never use a test key by themselves.

- [ ] Check the numbers and the rights the app asks for:

```bash
"$ANDROID_HOME/build-tools/36.1.0/aapt2" dump badging ligowsky_flutter/app/build/app/outputs/flutter-apk/app-release.apk | grep -E "^package|targetSdk|uses-permission|application-label:"
```

| Line | Must show |
|---|---|
| `name` | `com.arthagnanam.ligowsky` |
| `versionName` and `versionCode` | The new version and build |
| `targetSdkVersion` | 36 or higher. Google requires this for new apps and updates since 31 August 2026. |
| `application-label` | LIGOWSKY LAB |
| `uses-permission` | Only these: internet, record audio, network state, approximate location (`COARSE`), notifications, and one line ending in `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` that Android adds |

- [ ] Check who signed the file for Google. It must show your company, never "Android Debug":

```bash
keytool -printcert -jarfile ligowsky_flutter/app/build/app/outputs/bundle/release/app-release.aab | grep Owner
```

- [ ] Copy the AAB, the APK and the folder `ligowsky_flutter/app/build/symbols/NEW` to a safe place outside the project. The symbols are needed to read a crash report of this build.

**There is also a release script**, `Scripts/android-release.ps1`. It does the same work and more checks in one command, but it needs the program PowerShell 7, which is not on this Mac. Two wrong lines in it were corrected on 23 December 2026. The corrected check was tried on the trial build and passed, but the whole script has not been run since. It also raises the build number by one, unless you add `-NoBump`.

## Step 8. Make the hand-over folder

- [ ] Make a folder on the Desktop named `LIGOWSKY LAB Android NEW` with:
  - the icon and the wide banner;
  - the three picture folders (18 pictures);
  - one document with the short description, the full description and the release notes.
- [ ] The owner reads the texts and looks at the pictures.
- [ ] **The owner approves the texts and the pictures.**

If the app changes after this, do steps 6 and 7 again, and step 5 if a screen in the pictures changed.

## Step 9. Test on a real Android phone

The emulator cannot check the external microphone or the timing.

- [ ] Connect the phone with a cable, allow USB debugging, then install the APK over the app that is there:

```bash
"$ANDROID_HOME/platform-tools/adb" install -r ligowsky_flutter/app/build/app/outputs/flutter-apk/app-release.apk
```

If Android refuses because the signature is different, the old app was signed with another key. **Make a backup in the app first** (Settings, Back up all rounds) and copy it off the phone. Only then remove the old app, because removing it deletes its rounds.

- [ ] Old rounds, the profile and the settings are still there.
- [ ] What's new opens once after an update, and does not open again.
- [ ] Plug in the external microphone. The microphone in the 12 Seconds button is green.
- [ ] Unplug it. The microphone is red.
- [ ] Time a few targets, at the range if possible. The times look right.
- [ ] Record a full round of 25 targets and share the scorecard.
- [ ] Open a final: the Weather button and the scorecard work, in light and in dark mode.
- [ ] Turn on Airplane Mode. The timer and the scoring still work.

The longer checklist is `docs/android/device-checklist.md`.

## Step 10. Save the work (commit)

- [ ] **The owner says yes to the commit.**
- [ ] Look at the list of changed files again. There must be no `.jks` file, no `key.properties` and no password in it.
- [ ] Commit. The message says what changed and why.
- [ ] `git status --short` now shows nothing.
- [ ] The tests of step 6 passed and the build of step 7 was made on exactly this code. If not, do them again.

Pushing to GitHub is a separate step and needs its own yes. The project's rule is that releases are made from `main` (`docs/git-workflow.md`). This work is on the branch `timing-offset-wording`, so the owner decides whether to merge it first.

## Step 11. Send the build to internal testing

Internal testing is for up to 100 people you choose. It is the safe way to try the real download from Google.

- [ ] **The owner says yes to sending this version and this build to Google.**
- [ ] In Play Console, open **Test and release**, **Testing**, **Internal testing**.
- [ ] On the **Testers** tab, make an email list with your own address and your testers. Save it.
- [ ] Click **Create new release**.
- [ ] At the first upload, read what Google says about app signing. Keep the normal choice: Google makes and keeps the app key.
- [ ] Add the file `app-release.aab`. Check that Google shows the right version and build.
- [ ] Paste the release notes, then click **Next** and read every warning.
- [ ] Finish the release. Google may review the first one before it is available.
- [ ] Copy the testers' link and open it on a real phone. The first time, the link can take a few hours to work.
- [ ] Install from Google Play and repeat the checks of step 9.

The app from Google Play and the APK of step 7 are signed with different keys. Neither can update the other. Back up the rounds and remove the APK before you install from Google Play.

## Step 12. Closed test, only for a personal account

Skip this step with an Organization account.

- [ ] In **Closed testing**, make a release and invite more than 12 people, in case somebody leaves.
- [ ] At least 12 testers stay in the test for **14 days without a break**.
- [ ] Collect what they say and answer every problem.
- [ ] On the Dashboard, click **Apply for production** and answer the questions. Google usually answers within 7 days.

## Step 13. Prepare the production release

- [ ] In **Grow users**, **Store presence**, **Store listings**, paste the short and full description. Add the icon, the banner and the pictures in number order.
- [ ] Leave the video empty.
- [ ] For an update, turn on **Managed publishing** on the **Publishing overview** page. Then an approved update waits for you. It does not work for the very first release, which goes live after Google approves it.
- [ ] Open **Test and release**, **Production**. The first time, choose the countries.
- [ ] Click **Create new release** and choose the same build that you tested.
- [ ] Paste the release notes, click **Next** and read every warning.
- [ ] For an update, choose a percentage of users, for example 10%. This is not possible for the first release.
- [ ] Read everything once more: version, build, texts, pictures, countries.

## Step 14. Send it for review and release it

- [ ] The website and the user manual are ready.
- [ ] **The owner says yes to sending it for review.** For the very first release this is also the yes to the release, because it goes live after approval.
- [ ] Save the release. Then open **Publishing overview** and send the changes for review.

| Status | Meaning |
|---|---|
| Changes not yet sent for review | Prepared, but not sent |
| Changes in review | Google is checking them. Up to 7 days, sometimes longer. |
| Changes ready to publish | Approved. It waits for you (Managed publishing). |
| Update rejected | Read Google's message and correct the problem |

- [ ] For an update: **the owner says yes to the release**, then click **Publish changes**.

**To give an update to more users:** open the release, click **Manage rollout**, **Update rollout**, and type a higher percentage. It does not grow by itself.

**To stop it:** click **Manage rollout**, **Halt rollout**. Phones that already have the update keep it.

**If Google rejects it:** correct the problem and send it again. If the app itself must change, raise the **build** and go back to step 6.

## Step 15. After the release

- [ ] Install the app from Google Play on a real phone and open it.
- [ ] Check the store page: texts, pictures, version and the Data safety section.
- [ ] Update the website and the user manual with the Google Play link.
- [ ] After a yes from the owner, tag the release, for example `android-v1.0.1-b4`.
- [ ] Write the release in `docs/android/progress.md` and in the table below.
- [ ] Look at crashes and reviews in Play Console every day in the first week.
- [ ] If all is well, raise the update to 100%.

---

## The owner's yes: one page

| Step | Yes needed for | Date | Yes |
|---|---|---|---|
| A3 | Create the app in Play Console | | |
| 2 | Version and build number | 23 Dec 2026 (1.0.1, build 4) | Yes |
| 3 | What's new text on Android | 23 Dec 2026 (1.0.1) | Yes |
| 5 | Change the sample names for the pictures | 23 Dec 2026 | Yes |
| 7 | Correct the two lines in the release script | 23 Dec 2026 | Yes |
| 8 | Texts and pictures | | |
| 10 | Commit, on this Mac only | 23 Dec 2026 (1.0.1) | Yes |
| 10 | Release from this branch, or merge into `main` first | | |
| 11 | Send the build to Google, internal testing | | |
| 14 | Send for review | | |
| 14 | Release to users | | |
| 15 | Tag for the release | | |
| Any time | Push to GitHub | | |

## Record of releases

| Version | Build | Prepared | Sent to Google | Released | Note |
|---|---|---|---|---|---|
| 1.0.0 | 3 | | | | Not sent to Google, by the project's records. |
| 1.0.1 | 4 | 23 Dec 2026 | | | Prepared for the first release on Google Play. Not built with the real key yet. |

## Ask Claude to do the preparation

> Prepare Android release NEW with docs/android/release-procedure.md. Do steps 1 to 6 and step 8. Do not ask for my key password. Do not commit, push or send anything to Google. Ask me for each yes.

The owner does step 7, because it needs the signing key.

## Sources

Google's help pages, read on 23 December 2026:

- [Choose a developer account type](https://support.google.com/googleplay/android-developer/answer/13634885?hl=en)
- [Information needed for a developer account](https://support.google.com/googleplay/android-developer/answer/13628312?hl=en)
- [Guide to the Android Developer Console, with the 25 dollar fee](https://developer.android.com/developer-verification/guides/pdf-guides/adc-guide.pdf)
- [Create and set up your app](https://support.google.com/googleplay/android-developer/answer/9859152?hl=en)
- [Testing rule for new personal accounts](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)
- [Internal, closed and open tests](https://support.google.com/googleplay/android-developer/answer/9845334?hl=en)
- [Prepare and roll out a release](https://support.google.com/googleplay/android-developer/answer/9859348?hl=en)
- [Staged rollouts](https://support.google.com/googleplay/android-developer/answer/6346149?hl=en)
- [Managed publishing](https://support.google.com/googleplay/android-developer/answer/9859654?hl=en)
- [Publishing status and review time](https://support.google.com/googleplay/android-developer/answer/9859751?hl=en)
- [Pictures, icon and banner](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en)
- [Taking tablet pictures](https://developer.android.com/google/play/requirements/screenshots-android-cli)
- [Target API level](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en)
- [Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756?hl=en)

In the project: `docs/android/release.md`, `docs/android/play-store.md`, `docs/android/device-checklist.md`, `docs/android/progress.md`, `Scripts/android-release.ps1`, `ligowsky_flutter/tool/store_screenshots.sh`.

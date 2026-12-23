# LIGOWSKY LAB: how to release an update (iPhone and iPad)

Use this for every new version. Work from top to bottom and tick each box.
Written on 23 December 2026 from the preparation of update 1.0.1 (build 2), with Xcode 27.2.
Updated later the same day, after Finals got the weather and the scorecard.

---

## Where update 1.0.1 stands now

**Version 1.0.1, build 2. Ready on this Mac. Nothing has been sent to Apple.** The app code is commit `933d458`. After it, only the location permission text changed, in commit `5fca0f0`; the owner approved that text the same day.

**New since the first preparation:** Finals now has a Weather button, the scorecard on its page, and the weather on that scorecard. "Open on the Record tab" goes to Record, and on iPad a final's page closes when you go to another place.

| Step | Status |
|---|---|
| 1. What will be released | Done |
| 2. Version and build | 1.0.1 and 2, confirmed by the owner on 23 December 2026 |
| 3 and 4. What's New and store texts | Written. They do not mention the Finals change: the owner decided on 23 December 2026 to leave it out. **Approved by the owner on 23 December 2026.** The range video link is still missing in the reviewer notes. |
| 5. Pictures | Done. All 12 were taken again after the Finals change and show the same screens as the hand-over folder. **Approved by the owner on 23 December 2026.** |
| 6. Tests | Passed on commit `933d458`. See the table below. They were not run again after the new location text, which changes no code. |
| 7. Trial release build | Passed again after the new location text. It shows 1.0.1, 2 and the new text. |
| 8. Hand-over folder | Made: `LIGOWSKY LAB Update 1.0.1` on the Desktop. Its document still lists the commit as open. |
| 9. Real iPhone | **Open.** Not done with this version. |
| 10. Commit | Done on 23 December 2026, on this Mac only |
| 11 to 15. Upload, review, release | **Open.** The owner wants to do this later. |

**What the owner does next, in this order**

1. Put the link of the range video in place of `(link)` in the reviewer notes.
2. Test on a real iPhone with the external microphone (step 9).
3. Decide about `main`. The project's rule is to release from `main`, but this work is on the branch `timing-offset-wording`, which was 46 commits ahead of it on 23 December 2026.
4. Say yes to sending build 2 to Apple (step 11).

**Tests for 1.0.1, 23 December 2026**

| Test | Result |
|---|---|
| Reference check (rules, schemes, exports) | Same as the reference |
| Rules and scoring (TrapCore) | 60 passed |
| Storage (TrapData) | 10 passed |
| Weather (TrapWeather) | 11 passed |
| Reports (TrapReports) | 11 passed |
| Platform (TrapPlatform) | 5 passed |
| App (TrapApp) | 87 passed, 1 skipped (it only writes PDF files on request) |
| Shot detector, release version (ShotTimer) | 16 passed, **2 skipped**: there are no range recordings in the project |
| Record flow on the iPhone simulator | 3 passed |
| Three full rounds on the iPhone simulator | Passed |
| Rounds and Finals pages on the iPad simulator | 4 passed |
| Store pictures, iPhone and iPad simulators | 5 passed on each |
| Design system | Builds |
| Android checks, needed because of the shared tests | Passed; the tests that need range recordings did not run |

These were started one by one, not with the single command of step 6. The screen tour, which only takes pictures on request, was not run.

---

**How far each part of this procedure is proven**

| Part | Status |
|---|---|
| Steps 1 to 8 (prepare, test, build, hand-over folder) | Done for 1.0.1 on 23 December 2026. Where a command here differs from the one used that day, the step says so. |
| Step 10 (commit) | Done for 1.0.1 on 23 December 2026. |
| Steps 9 and 11 (real iPhone, upload) | Written from the project's own scripts and rules. Not yet done for 1.0.1. |
| Steps 12 to 15 (App Store Connect) | Written from Apple's help pages, read on 23 December 2026. Apple can rename buttons, so trust the screen if it differs. |

**Three rules**

1. Nothing goes to Apple, to GitHub or into a commit without the owner's clear yes for that one step.
2. A released version cannot be changed. A mistake is fixed only with a new version.
3. A build number that was uploaded can never be used again.

**Words used here**

| Word | Meaning |
|---|---|
| Version | The number users see, for example `1.0.1`. In Xcode: `MARKETING_VERSION` |
| Build | The number of the upload, for example `2`. In Xcode: `CURRENT_PROJECT_VERSION` |
| NEW | The version you are preparing. Put the real number in its place. |

Run every command from the project folder. Start with this one:

```bash
cd ~/Desktop/ligowsky-lab
```

---

## Step 1. Look at what will be released

- [ ] See which files are changed and not yet committed:

```bash
git status --short
```

- [ ] See the version and build now in the project:

```bash
grep -E 'MARKETING_VERSION|CURRENT_PROJECT_VERSION' LIGOWSKY.xcodeproj/project.pbxproj | sort | uniq -c
```

You must see **one** version and **one** build, each 4 times.

- [ ] In App Store Connect, check the live version. Its status must be **Ready for Distribution** before you can add a new one.
- [ ] Write a short list of what changed for the user since the live version. You need it in steps 3 and 4.

## Step 2. Set the version and the build

| Kind of update | Example |
|---|---|
| Small fixes and text | 1.0.1 to 1.0.2 |
| New feature | 1.0.2 to 1.1.0 |
| Very large change | 1.1.0 to 2.0.0 |

- [ ] The version is higher than the live one.
- [ ] The build is higher than **every** build uploaded before. If an upload must be repeated, keep the version and raise only the build.
- [ ] The owner agrees to both numbers.
- [ ] In `LIGOWSKY.xcodeproj/project.pbxproj`, change both numbers in all 4 places. Run the second command of step 1 again to check.

Android has its own number in `ligowsky_flutter/app/pubspec.yaml`. Leave it alone when the update is only for iPhone and iPad.

## Step 3. Write "What's new" inside the app

- [ ] Open `Packages/TrapApp/Sources/TrapApp/WhatsNew.swift`.
- [ ] Add a new entry **at the top** of the list, with exactly the new version number:

```swift
WhatsNewEntry("NEW", [
    "First change, in one short sentence.",
    "Second change."
]),
```

The tests fail unless all of these are true:

- the first entry has the same version as the project;
- there are 1 to 8 lines;
- each line has 10 to 120 characters;
- no line contains a web address.

For an Android update, do the same in `ligowsky_flutter/app/lib/whats_new.dart`.

## Step 4. Update the App Store texts

All texts are in `docs/app-store.md`. Change them there first, then copy them to Apple.

| Text | Limit | When Apple lets you change it |
|---|---|---|
| What's New in This Version | 4,000 characters | With each new version. Required for every update. |
| Description | 4,000 characters | With a new version |
| Keywords | 100 bytes | With a new version |
| Subtitle | 30 characters | With a new version |
| Promotional text | 170 characters | At any time |
| Notes for the reviewer | Not checked for this document | At any time |

- [ ] Write the What's New text. Use the same sentences as in step 3.
- [ ] Read every line of the description. Each line must be true in the new version.
- [ ] Remove every screen and button that is no longer in the app.
- [ ] Read the reviewer notes as if you had never seen the app. The steps must work exactly.
- [ ] Put the real range video link in place of `(link)` in the reviewer notes.
- [ ] Update the version and build in the "App Store Connect record" table.
- [ ] If the microphone, location or stored data changed, also update the App Privacy answers, `LIGOWSKY/PrivacyInfo.xcprivacy` and `docs/privacy.md`.

**Words that must not appear** in the app, the store text, the pictures or the website:

- Repeat, Repeated Shot
- Release Delay, Release Time, Reaction Time
- Recommended Choke, or any link between distance and choke
- Controls, Commands or Triggers Trap Machine
- Shooting Data, Doctor Shooting
- The two brand names and the old timing number on the owner's private list. They are not written here, so that the project stays at zero.

- [ ] Search the app code and the store document:

```bash
grep -rniE 'repeated shot|release (delay|time)|reaction time|recommended choke|shooting data|doctor shooting' Packages/*/Sources LIGOWSKY docs/app-store.md
```

Then search the whole project once for each word on the private list. Put the word in place of `WORD`. It must find nothing:

```bash
git grep -niw 'WORD'
```

This reads text only. Look at new pictures and PDFs yourself.

Read each line the first search finds. A code comment, or a note that says a word was removed, is not shown to users. A text on a screen or in the store is a problem.

## Step 5. Take the store pictures

Take new pictures whenever a screen shown in them has changed.

| Device | Size in pixels | Number |
|---|---|---|
| iPhone 6.9-inch | 1320 × 2868 | 6 (Apple allows 1 to 10) |
| iPad 13-inch | 2064 × 2752 | 6 (Apple allows 1 to 10) |

- [ ] Run the picture script. Put the new version in the folder name:

```bash
bash Scripts/store-screenshots.sh build/store/NEW
```

The script **empties its two picture folders first**, so always use a new folder name. It takes the iPhone pictures, then the iPad pictures, and checks every size. Every line must start with `ok`. For 1.0.1 the same picture test was run on both devices at once, without this script.

- [ ] Open all 12 pictures at full size and check:
  - the name is "Shooter" and the gun is "Trap Gun";
  - no real person, no maker's name, no picture of a gun;
  - no screen or button that is gone from the app;
  - the scorecard shows the new version number;
  - the clock shows 9:41.

| File | Screen |
|---|---|
| `01-timer.png` | Record with a timed target (the file kept its old name) |
| `02-record.png` | Record during a round |
| `03-finished-round.png` | A finished round |
| `04-analysis.png` | Analysis |
| `05-scorecard.png` | The scorecard |
| `06-home.png` | Home |

If a screen moved or was renamed, first correct `LIGOWSKYUITests/StoreScreenshotsUITests.swift`.

## Step 6. Run all the tests

- [ ] Run everything with one command:

```bash
bash .claude/skills/mac-build/scripts/build-all.sh
```

It ends with **All steps passed** or a list of what failed. The results are in `build/mac/<date-time>/summary.md`. The three-round screen test alone takes about 20 minutes. For 1.0.1 the same tests were started one by one, not with this command.

- [ ] Run the iPad page tests, because an iPhone cannot check them. There are two groups. Use the name of an iPad on your Mac:

```bash
SIM="iPad Pro 13-inch (M5)" bash .claude/skills/mac-build/scripts/test-package.sh ui --filter RoundsLayoutUITests
```

```bash
SIM="iPad Pro 13-inch (M5)" bash .claude/skills/mac-build/scripts/test-package.sh ui --filter FinalPageUITests
```

- [ ] Run the shot detector tests on the release version:

```bash
(cd Packages/ShotTimer && xcodebuild -scheme ShotTimer -configuration Release -destination 'platform=iOS Simulator,name=iPhone 18 Pro' ENABLE_TESTABILITY=YES test)
```

It must end with **TEST SUCCEEDED**. Use the name of an iPhone simulator on your Mac. Do not use `test-package.sh ShotTimer --release` for this: on 23 December 2026 it failed to build, because it leaves out `ENABLE_TESTABILITY=YES`.

- [ ] Run the Android checks too, even when the update is only for iPhone and iPad. Every new iPhone test needs an Android test with the same name, or the Android checks fail:

```bash
bash ligowsky_flutter/tool/ci.sh --no-apk
```

- [ ] Write down what was **skipped**. Skipped is not the same as passed. The range recording test is skipped until there are range recordings in the project.
- [ ] If a test fails, stop. Correct the app, then run step 6 again.

## Step 7. Make a trial release build

This checks the release version. It is not signed and sends nothing.

```bash
xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build/release-check CODE_SIGNING_ALLOWED=NO build
```

- [ ] The last lines say **BUILD SUCCEEDED**.
- [ ] Check the numbers inside the finished app:

```bash
plutil -p build/release-check/Build/Products/Release-iphoneos/LIGOWSKY.app/Info.plist | grep -E 'ShortVersion|CFBundleVersion|DisplayName|Encryption|Usage'
```

| Line | Must show |
|---|---|
| `CFBundleShortVersionString` | The new version |
| `CFBundleVersion` | The new build |
| `CFBundleDisplayName` | LIGOWSKY LAB |
| `ITSAppUsesNonExemptEncryption` | false |
| Microphone and location texts | Still true for this version |

## Step 8. Make the hand-over folder

- [ ] Make a folder on the Desktop named `LIGOWSKY LAB Update NEW` with:
  - `03 Screenshots iPhone` (6 pictures);
  - `04 Screenshots iPad` (6 pictures);
  - one document with What's New, the description and the reviewer notes.
- [ ] The owner reads the texts and looks at the pictures.
- [ ] **The owner approves the texts and the pictures.**

If anything changes after this, go back to the step it belongs to. A change in the app means steps 6 and 7 again, and step 5 if a screen in the pictures changed.

## Step 9. Test on a real iPhone

The simulator cannot check the microphone or the timing.

- [ ] Install the new version on an iPhone **over the live version**. Do not delete the old app first.
- [ ] Old rounds, the profile and the settings are still there.
- [ ] What's new opens once, and does not open again at the next start.
- [ ] Plug in the external microphone. The microphone in the 12 Seconds button is green.
- [ ] Unplug it. The microphone is red.
- [ ] Time a few targets, at the range if possible. The times look right.
- [ ] Record a full round of 25 targets and share the scorecard.
- [ ] Turn on Airplane Mode. The timer and the scoring still work.

The longer checklist is `/mac-device` in Claude Code.

## Step 10. Save the work (commit)

- [ ] **The owner says yes to the commit.**
- [ ] Look at the list of changed files again. There must be no password, key or `.p8` file in it.
- [ ] Commit. The message says what changed and why.
- [ ] `git status --short` now shows nothing.
- [ ] The tests of step 6 passed on exactly this code. If any code changed after them, run them again.

Pushing to GitHub is a separate step and needs its own yes. The project's rule is that releases are made from `main` (`docs/git-workflow.md`). Check the branch you are on, and how many commits it is ahead of `main`:

```bash
git branch --show-current
```

```bash
git rev-list --count main..HEAD
```

If the branch is not `main`, the owner decides before step 11 whether to merge it first.

## Step 11. Send the build to Apple

**Before you start**

- [ ] **The owner says yes to sending this version and this build.**
- [ ] Xcode is signed in to the company's Apple account: Xcode, Settings, Accounts. The Team ID is shown there.

**This command uploads to Apple.** Put your Team ID in place of `YOUR_TEAM_ID`. Never write the Team ID into `ExportOptions.plist`.

```bash
TEAM_ID=YOUR_TEAM_ID bash Scripts/archive.sh
```

- [ ] It ends with **Uploaded**.
- [ ] In App Store Connect, open the TestFlight tab and wait until the build has finished processing.
- [ ] Check that the build number there is the one you sent. The export settings let Xcode manage the number, so it can be changed during the upload.
- [ ] Install this build from TestFlight and repeat the short checks of step 9.
- [ ] After a yes from the owner, tag the exact commit that was uploaded. Example for version 1.0.1, build 2:

```bash
git tag -a v1.0.1-b2 -m "TestFlight build 2: first update"
```

If the upload fails because of signing, check the account in Xcode. Do not change the signing settings in the project.

## Step 12. Create the version in App Store Connect

Role needed: Account Holder, Admin or App Manager.

1. [ ] Open **Apps** and choose LIGOWSKY LAB.
2. [ ] In the sidebar, click **+** next to the iOS platform.
3. [ ] Type the new version number and click **Create**. Apple copies the old texts and pictures.
4. [ ] Paste **What's New in This Version**.
5. [ ] Replace the **Description** if it changed.
6. [ ] Delete the old pictures. Add the new ones in number order, first iPhone, then iPad.
7. [ ] In the App Review information, paste the reviewer notes. Sign-in required: **No**.
8. [ ] In **App Store Version Release**, choose **Manually release this version**.
9. [ ] Choose whether to use **Phased Release for Automatic Updates** (see step 14).
10. [ ] In **Build**, click **+**, select the new build and click **Done**.
11. [ ] Click **Save**.

If the build shows **Missing Compliance**, answer the encryption question. The app uses only standard, exempt encryption.

## Step 13. Send it for review

- [ ] Read the whole page once more: version, build, texts, pictures, manual release.
- [ ] **The owner says yes to sending it for review.**
- [ ] Click **Add for Review**. The status becomes **Ready for Review**. It is **not sent yet**.
- [ ] Click **Submit for Review**. Now it is sent.

| Status | Meaning |
|---|---|
| Ready for Review | Prepared, but not sent |
| Waiting for Review | Apple has it |
| In Review | Apple is checking it |
| Pending Developer Release | Approved. It waits for you. |
| Ready for Distribution | Live in the App Store |

**To take it back:** open the version and click **remove this version from review**, then **Remove**. The status becomes **Developer Rejected**. After you send it again, the review starts from the beginning.

**If Apple rejects it:** read the message, correct the problem and send it again. If the app itself must change, raise the **build**, keep the version, and go back to step 6.

## Step 14. Release it

- [ ] The status is **Pending Developer Release**.
- [ ] The new user manual and the website are ready for the same day.
- [ ] **The owner says yes to the release.**
- [ ] Open the version, click **Release This Version**, then **Confirm**. It can take up to 24 hours to appear.

**Phased release** gives the automatic update to users slowly:

| Day | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|
| Users | 1% | 2% | 5% | 10% | 20% | 50% | 100% |

- You can pause it for up to 30 days in total.
- **Release to All Users** ends it early.
- Anyone can still get the update by hand from the App Store.

## Step 15. After the release

- [ ] Install the update from the App Store on a real iPhone and open it.
- [ ] Check the App Store page: texts, pictures and version.
- [ ] Publish the new user manual and update the website.
- [ ] After a yes from the owner, tag the release, for example `v1.0.1`.
- [ ] Write the release in `docs/progress.md`: version, build, upload date and release date.
- [ ] Look at crashes and reviews in App Store Connect in the first week.

---

## The owner's yes: one page

| Step | Yes needed for | Date | Yes |
|---|---|---|---|
| 2 | Version and build number | 23 Dec 2026 (1.0.1, build 2) | Yes |
| 8 | Texts and pictures | 23 Dec 2026 (1.0.1) | Yes |
| 10 | Commit | 23 Dec 2026 (1.0.1) | Yes |
| 11 | Release from this branch, or merge into `main` first | | |
| 11 | Upload to Apple | | |
| 11 | Tag for the uploaded build | | |
| 13 | Send for review | | |
| 14 | Release to users | | |
| 15 | Tag for the release | | |
| Any time | Push to GitHub | | |

## Record of releases

| Version | Build | Prepared | Uploaded | Released | Note |
|---|---|---|---|---|---|
| 1.0.0 | 1 | | | | First version. Fill in the dates from App Store Connect. |
| 1.0.1 | 2 | 23 Dec 2026 | | | First update. Finals weather and scorecard added the same day. |

## Ask Claude to do the preparation

> Prepare update NEW with docs/release-procedure.md. Do steps 1 to 8. Do not commit, push or send anything to Apple. Ask me for each yes.

## Sources

Apple's help pages, read on 23 December 2026:

- [Create a new version](https://developer.apple.com/help/app-store-connect/update-your-app/create-a-new-version)
- [Choose a build to submit](https://developer.apple.com/help/app-store-connect/manage-builds/choose-a-build-to-submit)
- [Submit an app](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app)
- [Remove a submission from review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/remove-a-submission-from-review)
- [Select a release option](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option)
- [Release an update in phases](https://developer.apple.com/help/app-store-connect/update-your-app/release-a-version-update-in-phases)
- [Screenshot sizes](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications)
- [Version information and text limits](https://developer.apple.com/help/app-store-connect/reference/platform-version-information)

In the project: `docs/app-store.md`, `docs/git-workflow.md`, `Scripts/archive.sh`, `Scripts/store-screenshots.sh`, `ExportOptions.plist`, `.claude/skills/mac-release/SKILL.md`.

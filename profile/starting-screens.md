# LIGOWSKY — Starting screens (Registration, Shooter Profile, Coach Profile)

> **Status, 9 Dec 2026.** This folder was written when sign-in was required (ADR-018).
> It has since been applied to LIGOWSKY in a changed form (ADR-032 in `docs/architecture.md`): the app still opens
> on Home, and these screens are reached from **Settings → Account**. Fixes A (privacy text), B ("this device") and
> C (no Coach role in Release) are done as written; fix D became "Continue without an account" inside the account
> flow, with no guest state. The screenshots show the old build and the old name.

What a shooter or coach sees from the moment the app opens until Home, as it is built today (Phase 1, device-only
accounts, ADR-018). Source: `Packages/TrapApp/Sources/TrapApp/AuthScreens.swift`, `Auth.swift`, `CoachLinks.swift`.

> **Important.** The app has **one** Create account screen for everyone. Athlete (shooter) and Coach are not separate
> sign-up forms. They are two modes of the **Profile** page, which opens right after Create account (or Sign in). The
> Role switch at the top of Profile (Athlete | Coach) decides which detail cards are shown.

---

## Release-ready version (App Store fixes)

The current build has three things that could get it rejected by App Review. This section shows the screens with
those fixed. **Only this document changed. The app's source files are unchanged.** The screenshots below come from a
throwaway copy of the app, edited and built outside the project. Use them as the target when the app is changed.

| # | Problem in the current build | App Store guideline | Fix shown here |
|---|---|---|---|
| 1 | Sign-in is required, but the account is local only and unlocks no account-based feature | 5.1.1(v): apps without significant account-based features must let people use them without a login | **"Continue without an account"** link on Sign in, below Create account |
| 2 | Release builds still show the **Athlete \| Coach** switch and invitation code. A coach code can never be approved before the server exists, so "Coach pending" stays forever | 2.1: no features that cannot work | **Role card hidden** in Release builds. Profile opens straight on Athlete details. Coach role returns with the server (release 2) |
| 3 | The privacy policy lists only name, email, mobile, country, date of birth and role | 5.1.1(i): the policy must describe all the data the app handles | **Privacy policy rewritten** to name every profile field, including the arms license and weapon serial number |
| — | iPad screens say "Your account stays on this **iPhone**" | Accuracy (not a rejection cause on its own) | Text changed to **"this device"** on Sign in, Create account and Profile |

In these screenshots the Apple and Google buttons and the Coach access card are hidden too, as they already are in
Release builds.

### Release-ready screenshots (light)

| Sign in (iPhone) | Sign in (iPad) | Privacy policy (iPad) |
|---|---|---|
| ![Sign in, release, iPhone](starting-screens/release/r01-sign-in-iphone-light.png) | ![Sign in, release, iPad](starting-screens/release/r02-sign-in-ipad-light.png) | ![Privacy policy, release](starting-screens/release/r03-privacy-policy-ipad-light.png) |

| Create account (iPad) | Profile, no Role card (iPhone) | Profile, top (iPad) | Profile, bottom (iPad) |
|---|---|---|---|
| ![Create account, release](starting-screens/release/r03-create-account-ipad-light.png) | ![Profile, release, iPhone](starting-screens/release/r04-profile-athlete-iphone-light.png) | ![Profile top, release](starting-screens/release/r05-profile-athlete-ipad-light.png) | ![Profile bottom, release](starting-screens/release/r06-profile-athlete-bottom-ipad-light.png) |

### 1. Sign in: Continue without an account

```
New to LIGOWSKY?
[      Create account      ]
  Continue without an account      ← new text button, 44 pt tall
🔒 Your account stays on this device. Nothing is sent to a server.
   Privacy policy   Terms of service
```

- Opens Home straight away. Record, Timer, Rounds, Analysis, Schemes and exports work the same as for a signed-in shooter.
- The shooter's name for session ids comes from Settings → Shooter, as before.
- Settings → Account offers **Create account** or **Sign in** later. Rounds made without an account stay.
- In the screenshot the link is a visual target only. Making it work needs a guest state in `AuthModel`. Earlier
  builds had a `retiredGuestKey`, so the idea has been in the app before.
- This reverses the owner's decision of 13 Nov 2026 (ADR-018: sign-in required). It is the recommended way to remove
  the 5.1.1(v) risk. The other way is to keep the sign-in and argue the case with App Review if the app is rejected.

### 2. Profile: no Role card in Release builds

The Profile page starts with the photo card, then **Athlete details**, **Arms License details**, **Weapon details**
and **Your details**. Every account is an athlete account until the server can approve coach codes. Nothing else on
the page changes. In the app this would be one flag, like the existing `CoachLinks.isShown` and `SocialSignIn.isShown`.

### 3. Privacy policy (new text)

> LIGOWSKY keeps everything on your iPhone or iPad. There is no server, no analytics and no advertising. Nothing you
> enter is sent to us or to anyone else.
>
> Account: your name, email and mobile number are stored on this device only. Your password is never stored; only a
> salted hash is kept in the device Keychain, which is not synced or backed up to other devices.
>
> Profile (all optional): country, date of birth, shooter category, national shooter ID, ISSF ID, arms license number
> and type, weapon type, make, model and manufacturing details (which may include a serial number), and a profile
> photo. They are stored on this device only and are never uploaded.
>
> Rounds, settings and round audio stay on the device and leave it only when you share or export a file yourself.
>
> Microphone: used only while the shot timer runs. Location: used only for the optional weather fill; the rounded
> position is sent once to Open-Meteo and not stored.
>
> Deleting: Settings → Account → Delete account removes the account and profile from this device. Deleting the app
> removes everything.
>
> Questions: ligowskylab@meyyairivan.com

The same text belongs in the public privacy policy (`docs/privacy.md`), which is the URL given to App Store Connect.

### Still the same

- **App Privacy label:** "Data Not Collected". Nothing leaves the device except the optional weather lookup.
- **Delete account** stays in Settings → Account (required by 5.1.1(v)).
- **Create account** fields and rules are unchanged.

---

## Screenshots: current build (before the fixes)

Taken on 9 Dec 2026 from a Debug build in the simulator: iPhone 17 and iPad Pro 13-inch, light and dark. The profile
screens use demo mode (`-demo -profile`, `-demo -coachRequest`), so the name "Yugan" and the coach "Arun Menon" are
sample data. Images are in [`starting-screens/`](starting-screens/).

### Light theme

| Sign in (iPhone) | Sign in (iPad) | Create account (iPad) |
|---|---|---|
| ![Sign in, iPhone, light](starting-screens/01-sign-in-iphone-light.png) | ![Sign in, iPad, light](starting-screens/02-sign-in-ipad-light.png) | ![Create account, iPad, light](starting-screens/03-create-account-ipad-light.png) |

| Athlete profile (iPhone) | Athlete profile, top (iPad) | Athlete profile, bottom (iPad) |
|---|---|---|
| ![Athlete profile, iPhone, light](starting-screens/04-profile-athlete-iphone-light.png) | ![Athlete top, iPad, light](starting-screens/05-profile-athlete-ipad-light.png) | ![Athlete bottom, iPad, light](starting-screens/06-profile-athlete-bottom-ipad-light.png) |

| Coach profile (iPad) | Coach request (iPhone) | Coach request (iPad) |
|---|---|---|
| ![Coach profile, iPad, light](starting-screens/07-profile-coach-ipad-light.png) | ![Coach request, iPhone, light](starting-screens/08-coach-request-iphone-light.png) | ![Coach request, iPad, light](starting-screens/08-coach-request-ipad-light.png) |

### Dark theme (iPad)

| Sign in | Create account | Athlete profile, top |
|---|---|---|
| ![Sign in, dark](starting-screens/02-sign-in-ipad-dark.png) | ![Create account, dark](starting-screens/03-create-account-ipad-dark.png) | ![Athlete top, dark](starting-screens/05-profile-athlete-ipad-dark.png) |

| Athlete profile, bottom | Coach profile |
|---|---|
| ![Athlete bottom, dark](starting-screens/06-profile-athlete-bottom-ipad-dark.png) | ![Coach profile, dark](starting-screens/07-profile-coach-ipad-dark.png) |

---

## 1. The flow

```
App launch
   │
   ├─ a saved session exists ──► 01 Splash (logo + spinner) ──► session reopened ──► Home
   │                                                         └─ not found ───────► 02 Sign in
   └─ no session ─────────────────────────────────────────────────────────────────► 02 Sign in
                                                                                     │
                     ┌───────────────────────────────────────────────────────────────┤
                     │                                                               │
              "Create account"                                               "Sign in" succeeds
                     ▼                                                               │
            03 Create account ── "Create account" succeeds ──┐                       │
                                                              ▼                       ▼
                                            04 Profile (first run) — Role: Athlete | Coach
                                                    │
                              "Save and continue" or "Skip for now"
                                                    ▼
                                                  Home
```

- `AuthGate` decides which screen shows, from `AuthModel.state` (`restoring`, `signedOut`, `signedIn`).
- After any successful Sign in or Create account, `profileFirst = true`, so the Profile page opens before Home.
  It is not remembered: a relaunch goes straight to Home.
- Sign-in is required: there is no "continue without an account" (owner's decision, 13 Nov 2026).
- Nothing is sent to a server. The account lives on the iPhone: a salted PBKDF2-SHA256 hash (600,000 rounds) of the
  password in the Keychain, never the password itself.

---

## 2. Screen 01 — Splash

| Element | Detail |
|---|---|
| Logo | `BrandMark` — the LIGOWSKY logo with tagline, max 280 pt wide, light and dark variants |
| Spinner | `ProgressView` in the brand tint |
| Background | `BW.surface` |
| Controls | None |
| Accessibility | Read as "LIGOWSKY, loading" |

Shown only while the last session is being reopened.

---

## 3. Screen 02 — Sign in

Layout: a scrolling single column, max 520 pt wide (centred on iPad, gutter on iPhone). No navigation bar.

```
┌──────────────────────────────────┐
│          [ LIGOWSKY logo ]       │
│                                  │
│ ┌──────────────────────────────┐ │
│ │ Email                        │ │
│ │ [ name@example.com         ] │ │
│ │ Password                     │ │
│ │ [ Password            👁 ]   │ │
│ │ (error line)                 │ │
│ │ [        Sign in         ]   │ │  ← primary
│ │        Forgot password?      │ │
│ └──────────────────────────────┘ │
│  ──────────── or ────────────    │  ← Debug builds only
│ [   Continue with Apple   ]      │
│ [   Continue with Google  ]      │
│                                  │
│        New to LIGOWSKY?          │
│ [      Create account      ]     │  ← secondary
│                                  │
│ 🔒 Your account stays on this    │
│    iPhone. Nothing is sent to a  │
│    server.                       │
│   Privacy policy   Terms of service │
└──────────────────────────────────┘
```

| Field / control | Behaviour |
|---|---|
| Email | Email keyboard, no auto-capitalisation or autocorrect; Return moves to Password |
| Password | Secure field with a show/hide eye (44 pt tap target); Return submits |
| Sign in | Primary button; shows a spinner and is disabled while checking |
| Forgot password? | Opens the Reset sheet (see 3.1) |
| Continue with Apple / Google | **Debug builds only** (App Review rejects buttons that do nothing). A tap only shows "Sign in with Apple comes with the LIGOWSKY server in a later version." |
| Create account | Pushes screen 03 |
| Privacy policy / Terms of service | Open a sheet with the text |

**Errors shown on the line above the button**

- "Email is required." / "Password is required."
- "The email or the password is wrong." — *Check both and try again.*
- After 5 wrong passwords in a row: "Too many attempts. Try again in 30 seconds." The lock doubles each further miss,
  up to 15 minutes.
- "Your account could not be read from this iPhone." — *Unlock the iPhone, then try again.*

A missing account takes as long to reject as a wrong password, so nobody can probe which emails exist.

### 3.1 Forgot password sheet

There is no server, so there is no reset email. The sheet (medium/large height) says so and offers to remove the
sign-in for that email from this iPhone. There is no Face ID or passcode check (ADR‑033). Rounds, settings and recordings stay.

| Element | Detail |
|---|---|
| Title | "Reset your sign-in" |
| Email | Pre-filled from Sign in |
| Button | "Reset on this iPhone" (destructive style), disabled while Email is empty |
| Success | Green box: "The sign-in was removed. Create the account again to continue." then **Done** |
| Toolbar | Cancel |

---

## 4. Screen 03 — Create account (Registration)

Same page layout as Sign in, with a back arrow. Title "Create account", subtitle "Fields marked * are required."

```
┌──────────────────────────────────┐
│ ‹                                │
│ Create account                   │
│ Fields marked * are required.    │
│ ┌ YOUR DETAILS ────────────────┐ │
│ │ Full name *   [First and last name ] │
│ │ Email *       [name@example.com    ] │
│ │ Mobile number [+91 98765 43210     ] │
│ │ With the country code. SMS       │ │
│ │ verification comes with the      │ │
│ │ LIGOWSKY server.                 │ │
│ └──────────────────────────────┘ │
│ ┌ PASSWORD ────────────────────┐ │
│ │ Password *         [At least 8 characters 👁] │
│ │ Confirm password * [Type it again        👁] │
│ │ At least 8 characters, with a    │ │
│ │ letter and a number.             │ │
│ └──────────────────────────────┘ │
│ ┌──────────────────────────────┐ │
│ │ I accept the Terms of service  ◯│ │  ← toggle
│ │ and the Privacy policy. *        │ │
│ │ Privacy policy  Terms of service │ │
│ └──────────────────────────────┘ │
│ (error line)                     │
│ [       Create account       ]   │  ← primary
│        Back to sign in           │
│ 🔒 Your account stays on this iPhone… │
└──────────────────────────────────┘
```

### Fields and rules

| Field | Required | Keyboard / input | Rule (`AuthRules.issues(Registration)`) |
|---|---|---|---|
| Full name | Yes | Words capitalised, name autofill | 2–80 characters after trimming and single-spacing |
| Email | Yes | Email keyboard, lower-cased | `x@y.zz` shape, ≤ 254 characters; must not already exist on this iPhone |
| Mobile number | No | Phone pad | If given: E.164, a `+`, then 8–15 digits, first not 0 (spaces and dashes are stripped) |
| Password | Yes | New-password autofill, eye toggle | 8–128 characters, at least one letter and one number |
| Confirm password | Yes | Same | Must match Password |
| Terms toggle | Yes | Toggle | Must be on |

Only the **first** problem is shown, in field order. Messages:

| Problem | Message |
|---|---|
| Empty name / email / password | "Full name is required." etc. |
| Name length | "Your name must be between 2 and 80 characters." |
| Bad email | "That email address does not look right." |
| Bad mobile | "The mobile number must start with + and the country code." |
| Short password | "The password must have at least 8 characters." |
| Long password | "The password can have at most 128 characters." |
| No letter or digit | "The password needs at least one letter and one number." |
| Mismatch | "The two passwords are not the same." |
| Terms off | "Accept the terms and the privacy policy to continue." |
| Email exists | "An account with this email already exists on this iPhone." — *Sign in instead, or reset the account from Forgot password.* |

### What is saved

A new `Account` with: id (UUID), full name, email, mobile, **role = Athlete**, no requested role, `emailVerified =
false`, created-at timestamp. Country and date of birth are empty until the Profile page. Role and details are kept off
this screen on purpose, so a later sign-in with Apple or Google (name and email only) lands in the same place.

On success the shooter is signed in and the Profile page opens.

---

## 5. Screen 04 — Profile (first run)

Title "Profile". Opens after Sign in / Create account, and later from **Settings → Account → Profile**.
**Everything on it is optional.** First run shows **Save and continue** and **Skip for now**; from Settings it shows
**Save** only.

### 5.1 Identity card (top, both roles)

| Element | Detail |
|---|---|
| Avatar | 88 pt circle: photo, or initials (up to two). Badge: camera icon (no photo) or pencil (has photo). Tap opens the Photos picker; long press → "Remove photo" |
| Greeting | Time-of-day greeting (e.g. "Good morning") |
| Name | First name in display type, shrinks to fit |
| Pills | Current role, e.g. **ATHLETE**; plus an amber "Coach pending" pill when a coach role is requested |

### 5.2 Role card (both roles)

| Element | Detail |
|---|---|
| Role | Segmented control: **Athlete** \| **Coach** |
| Invitation code | Athlete: optional. Coach: **required** (`Invitation code *`). Placeholder "From your club or organisation", upper-case, 4–32 letters, digits, dashes |
| Note (Athlete) | "Optional. Links you to a club or coach once approved." |
| Note (Coach) | "Coach access starts once your organisation approves the code. Until then the account works as an athlete account." |

Nobody can make themselves a coach. Choosing Coach only **requests** it (`requestedRole = coach`); the role in force
stays Athlete until an organisation approves the code (needs the server, release 2). Administrator is never offered.
Switching back to Athlete clears the request.

---

## 6. Shooter (Athlete) Profile registration

Shown when Role = **Athlete**. Three detail cards, then Your details.

### 6.1 Athlete details

| Field | Input | Options / rule |
|---|---|---|
| Shooter category | Picker | Not set, Men, Women, Junior men, Junior women, Youth, Veteran, Other |
| Category name * | Text (only when Other) | Required then; ≤ 40 letters, numbers, spaces and `+ / & ( ) . -`. Placeholder "For example Para, Masters, Ladies" |
| Shooter ID (National) | Text, upper-case | e.g. NRAI ID. 3–32 letters/digits with dashes, slashes or single spaces |
| ISSF ID | Text, upper-case | Same rule as national ID |

Note: "Optional. Used for competition entries and results."

### 6.2 Arms License details

| Field | Input | Rule |
|---|---|---|
| Arms License no | Text, upper-case, "As printed on the license" | ≤ 40 letters, digits, dots, dashes, slashes, spaces |
| Type | Text, "For example Sports, Target shooting" | ≤ 60 characters |

Note: "Optional. Kept on this iPhone only."

### 6.3 Weapon details

| Field | Placeholder | Max |
|---|---|---|
| Type | For example Over-and-under shotgun | 60 |
| Model | For example MX8 | 60 |
| Make | For example Perazzi | 60 |
| Mfg Details | Year, serial number, country (1–3 lines) | 200 |

Note: "Optional. Kept on this iPhone only."
On save, **Make + Model** (e.g. "Perazzi MX8") becomes the Gun in Settings → Shooter and prints on new rounds and
scorecards.

### 6.4 Coach access (Debug builds only)

Lists coaches who asked for or have access, each with initials, name, credentials and either an amber **Waiting** pill
or **Remove**. Empty state: "No coach can see your details. A coach asks for access by your national or ISSF ID; you
decide."

---

## 7. Coach Profile registration

Shown when Role = **Coach**. The athlete cards (category, IDs, licence, weapon) are hidden.

### 7.1 Coach details

| Field | Input | Options |
|---|---|---|
| Coach class | Picker | Not set, Certified, Non certified |
| Certification | Picker (only when Certified) | Not set, A, B, C |
| Grade | Picker | Not set, National, International |
| ISSF Coach | Picker | Not set, Yes, No |

Note: "Optional. Certification applies to certified coaches only." Certification is cleared if the class is not
Certified. The coach is shown to athletes as one line, e.g. **"Certified · B · International · ISSF coach"**.

### 7.2 Map athlete (Debug builds only, until the server exists)

| Element | Detail |
|---|---|
| Find an athlete | Search field with magnifier and clear button: "Name, national ID or ISSF ID"; searches after 2 characters (250 ms debounce) |
| Results | Athlete rows with a **Request** button (shows requested state after tapping) |
| No result | "No athlete found. Check the ID, or ask the athlete for their national or ISSF ID." |
| Your athletes | Requested athletes with status pill: **Pending** (amber), **Access given** (green), **Declined** (red); tap to expand details; long press → "Remove athlete" |
| Note | "The athlete gets a request and decides. Their details appear here only after they give access." |

### 7.3 What the athlete sees: Coach request sheet

When a coach asks for access, the athlete gets a full-height sheet anywhere in the app (cannot be swiped away):

- Avatar with the coach's initials, label "Coach request", coach name, credentials line.
- "wants to follow your training. If you accept, they will see:"
  - Your name, category, national and ISSF ID
  - Your rounds, scores and times
  - **Not** your arms license or weapon serial number
- **Accept** (primary) / **Decline** (secondary).
- "You can remove a coach at any time in Settings → Account → Profile."

Today this runs on sample data on the device; real requests between phones come with the server (release 2).

---

## 8. Your details (both roles, bottom of Profile)

| Field | Input | Rule |
|---|---|---|
| Country | Picker of all ISO countries in the phone's language, "Not set" first | Must be a real ISO region |
| Date of birth | "Add date of birth" button → date picker (no future dates, starts 25 years ago) with **Clear** | Not in the future, not over 120 years, **13 or older** |

Note: "Used for age categories and safeguarding. You must be 13 or older."
Under 13: "You must be at least 13 to create an account." — *Ask a parent or guardian to set up the app.*

Then:

- **Save and continue** (primary, spinner while saving) → validates with `AuthRules.issues(RoleDetails)`, saves,
  goes Home.
- **Skip for now** (secondary) → Home without saving.
- "Everything here is optional. You can change it later in Settings → Account → Profile."

The name and date of birth also fill Settings → Shooter if those are empty (the name ends every session id).

---

## 9. Design and accessibility (all starting screens)

- Built only with TrapDesign tokens: `BW.*` colours, `BWFont`, `BWMetrics`, `.bwCard()`, `.bwPrimary`, `.bwSecondary`,
  `.bwDestructive`, `BWSectionLabel`, `BWPill`. Light and dark both supported.
- Column max 520 pt; centred on iPad.
- 44 pt minimum tap targets (eye icon, photo, links, Remove).
- Dynamic Type; keyboard dismisses on scroll.
- Accessibility identifiers for UI tests: `signin.email`, `signin.password`, `signin.submit`, `signin.create`,
  `signin.apple`, `signin.google`, `register.name`, `register.email`, `register.password`, `register.confirm`,
  `register.terms`, `register.submit`, `role.picker`, `role.code`, `role.country`, `athlete.category`,
  `athlete.categoryOther`, `athlete.nationalID`, `athlete.issfID`, `license.number`, `license.type`, `weapon.type`,
  `weapon.model`, `weapon.make`, `weapon.mfg`, `coach.class`, `coach.certification`, `coach.grade`, `coach.issf`,
  `coach.search`, `coachRequest.accept`, `coachRequest.decline`, `profile.photo`, `profile.save`, `profile.skip`.

## 10. Data saved per account

| Group | Fields |
|---|---|
| From Create account | id, fullName, email, mobile, role (athlete), emailVerified (false), createdAt |
| Role | role, requestedRole, invitationCode |
| Your details | country (ISO code), dateOfBirth (`yyyy-MM-dd`) |
| Athlete | shooterCategory, shooterCategoryOther, nationalShooterID, issfID |
| Arms licence | armsLicenseNumber, armsLicenseType |
| Weapon | weaponType, weaponModel, weaponMake, weaponMfgDetails |
| Coach | coachClass, coachCertification, coachGrade, issfCoach |
| Photo | stored separately per account id (`ProfilePhoto`) |

## 11. Not built yet (needs the server, release 2)

- Sign in with Apple / Google (screens exist in Debug only).
- Email verification and SMS verification of the mobile number.
- Password reset by email (today: reset on device only).
- Approval of invitation codes, so Coach becomes the role in force.
- Real coach ↔ athlete requests between devices (today: sample data, Debug only).

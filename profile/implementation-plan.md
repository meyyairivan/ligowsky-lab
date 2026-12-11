# Implementation plan: App Store fixes for the starting screens

> **Status, 9 Dec 2026.** This folder was written when sign-in was required (ADR-018).
> It has since been applied to LIGOWSKY in a changed form (ADR-032 in `docs/architecture.md`): the app still opens
> on Home, and these screens are reached from **Settings → Account**. Fixes A (privacy text), B ("this device") and
> C (no Coach role in Release) are done as written; fix D became "Continue without an account" inside the account
> flow, with no guest state. The screenshots show the old build and the old name.

How to change the app so it matches the release-ready screens in
[starting-screens.md → Release-ready version](starting-screens.md#release-ready-version-app-store-fixes).
Written 9 Dec 2026 against the code on `main` (commit `91b49c8`). **Nothing in this plan has been done yet.**

| Fix | Why (App Store guideline) | Size | Needs a decision? | Target screens |
|---|---|---|---|---|
| A. Privacy policy names every field | 5.1.1(i) | Small: text only | No | [Privacy policy](starting-screens/release/r03-privacy-policy-ipad-light.png) |
| B. "this iPhone" → "this device" | Accuracy on iPad | Small: text only | No | [Sign in](starting-screens/release/r02-sign-in-ipad-light.png), [Create account](starting-screens/release/r03-create-account-ipad-light.png), [Profile bottom](starting-screens/release/r06-profile-athlete-bottom-ipad-light.png) |
| C. Hide the Coach role in Release builds | 2.1 | Small: one flag | No | [Profile, iPhone](starting-screens/release/r04-profile-athlete-iphone-light.png), [Profile, iPad](starting-screens/release/r05-profile-athlete-ipad-light.png) |
| D. "Continue without an account" | 5.1.1(v) | Medium: new auth state | **Yes**: reverses ADR-018 | [Sign in, iPhone](starting-screens/release/r01-sign-in-iphone-light.png), [Sign in, iPad](starting-screens/release/r02-sign-in-ipad-light.png) |

Recommended order: A → B → C → D, one commit each (CLAUDE.md rule 10). A, B and C can ship even if D is not
approved.

---

## Fix A: Privacy policy names every field

**Files**

| File | Change |
|---|---|
| `Packages/TrapApp/Sources/TrapApp/AuthScreens.swift`, `LegalDocument.paragraphs` (`.privacy`) | Replace the paragraphs with the text in [starting-screens.md § 3](starting-screens.md#3-privacy-policy-new-text) |
| `docs/privacy.md` | Same content in the public policy, which is the URL given to App Store Connect. Extend the **Account** bullet and add a **Profile** bullet (category, national and ISSF IDs, arms license number and type, weapon type, make, model and manufacturing details, profile photo). Update the "Effective" date |
| `docs/app-store.md`, "App Privacy answers" | Add the profile fields to the list of on-device data; the answer stays **Data Not Collected** |

**Check before writing the text:** whether a backup or export can contain the account or profile fields. The account
lives in the Keychain (`DeviceAuthService.key = "accounts.v1"`), so it should not be in the rounds backup, but confirm
in `TrapData` backup code and in the support bundle (`Settings → About → Send diagnostics`) before the policy says so.

**Test:** none needed for text. Read both texts side by side; they must say the same thing.

---

## Fix B: "this iPhone" → "this device"

The app runs on iPad too (screenshots in [starting-screens.md](starting-screens.md) show the iPad saying "this iPhone").

| File | Strings to change |
|---|---|
| `AuthScreens.swift`, `LocalOnlyNote` | "Your account stays on this iPhone. Nothing is sent to a server." |
| `AuthScreens.swift`, `ProfileScreen` (2×) | "Optional. Kept on this iPhone only." |
| `AuthScreens.swift`, `ForgotPasswordSheet` | "…remove the sign-in for this email from this iPhone…", "Reset on this iPhone" |
| `SettingsScreen.swift`, `AccountSection` | Sign-out message, Delete-account message, footer "Your account is kept on this iPhone only." |
| `Auth.swift`, `AuthError.emailTaken`, `.storeUnavailable` | "…already exists on this iPhone.", "…could not be read from this iPhone." / "Unlock the iPhone…" |

Find any others with:

```bash
grep -rn "this iPhone\|the iPhone" Packages/TrapApp/Sources
```

Use "this device" in all of them, or choose iPhone/iPad at run time with
`UIDevice.current.userInterfaceIdiom` if the wording should stay specific.

**Test:** `AuthAndHomeTests` compares error *cases*, not text, so no test should break. Run it anyway.

---

## Fix C: Hide the Coach role in Release builds

Today `CoachLinks.isShown` and `SocialSignIn.isShown` hide unfinished features in Release builds, but the **Role card**
(Athlete | Coach switch, invitation code) and **Coach details** are always shown. A coach code can never be approved
before the server exists, so "Coach pending" stays forever.

**Files**

| File | Change |
|---|---|
| `AuthScreens.swift` | Add a flag beside `SocialSignIn`: `enum RoleChoice { #if DEBUG static let isShown = true #else static let isShown = false #endif }` with a doc comment naming guideline 2.1 |
| `AuthScreens.swift`, `ProfileScreen.body` | Wrap the Role card in `if RoleChoice.isShown { … }`. The coach cards are already behind `details.wantsCoachRole`, which stays `false` when the switch is hidden |
| `AuthScreens.swift`, `ProfileScreen.profileCard` | The "Coach pending" pill: show only when `RoleChoice.isShown` |
| `SettingsScreen.swift`, `AccountSection` | The Profile row's value: show the requested role only when `RoleChoice.isShown` |

**Existing accounts:** an account saved with `requestedRole = .coach` keeps it in storage. When the Role card is
hidden, saving Profile sends `wantsCoachRole = false`, which clears the request (`DeviceAuthService.updateRole`). That
is the wanted result; say so in the commit body.

**Tests:** `testCoachRoleIsOnlyRequested` and `testCoachDetails` test the service, not the screen, so they keep
passing. Add nothing unless a UI test in `LIGOWSKYUITests/ScreenTourUITests.swift` taps `role.picker`: check with

```bash
grep -rn "role.picker\|coach\." LIGOWSKYUITests
```

UI tests run Debug builds, where the flag is still `true`.

---

## Fix D: "Continue without an account"

> **Decision needed first.** This reverses the owner's decision of 13 Nov 2026 (ADR-018, "sign-in is required").
> Without it, App Review may reject the app under 5.1.1(v): the account is local only and unlocks no account-based
> feature. The other choice is to keep sign-in required and argue the case in Resolution Center if rejected.

Earlier builds had this option; its flag survives as `AuthModel.retiredGuestKey` (`"auth.guest"`), which is cleared at
launch, and `testRetiredGuestChoiceOpensSignIn` checks that.

### 1. Auth model (`Packages/TrapApp/Sources/TrapApp/Auth.swift`)

| Change | Detail |
|---|---|
| New state | `enum State { case restoring, signedOut, guest, signedIn(Account) }` |
| New key | `static let guestKey = "auth.guest.v2"`: a **new** name, so devices that chose guest in the old build still open on Sign in once (keeps `retiredGuestKey` behaviour and its test) |
| `continueWithoutAccount()` | Sets `guestKey`, `profileFirst = false`, `state = .guest`, logs `TrapLog.auth.notice("continued without an account")` |
| `launchState` | Session id → `.restoring`; else `guestKey` set → `.guest`; else `.signedOut` |
| `run(_:)` (sign in / register succeeds) | Remove `guestKey` before setting the session |
| `signOut()` | Remove `guestKey` too, so Sign out from a guest returns to Sign in |
| `account` | Unchanged: `nil` for `.guest` |

### 2. Gate and screens

| File | Change |
|---|---|
| `AuthScreens.swift`, `AuthGate` | `case .guest:` shows `content`, like `.signedIn` without the Profile-first step. The coach request sheet already needs a waiting request, so it never shows |
| `AuthScreens.swift`, `SignInScreen` | Below the Create account link: `Button("Continue without an account") { app.auth.continueWithoutAccount() }`, font `BWFont.secondary.weight(.semibold)`, `minHeight: BWMetrics.actionHeight`, `accessibilityIdentifier("signin.guest")` (as in [the screenshot](starting-screens/release/r02-sign-in-ipad-light.png)) |
| `SettingsScreen.swift`, `AccountSection` | When `app.auth.account == nil`: a line "No account. Your rounds are kept on this device." and two rows, **Create account** (pushes `CreateAccountScreen`) and **Sign in** (pushes `SignInScreen`) |
| `HomeScreen.swift`, `IdentityCard` | Nothing: it already falls back to `app.settings.profile.name` when there is no account |
| `ProfileScreen` | Reached only from Settings when signed in; no change |

After a guest creates an account or signs in, `run(_:)` sets `profileFirst = true`, so the Profile page opens as for
anyone new. Rounds made as a guest stay, because rounds were never tied to an account.

### 3. Tests (`Packages/TrapApp/Tests/TrapAppTests/AuthAndHomeTests.swift`)

| Test | Checks |
|---|---|
| `testContinueWithoutAccount` | `continueWithoutAccount()` → state `.guest`, `account == nil`, `guestKey` set |
| `testGuestSurvivesRelaunch` | A new `AuthModel` with the same defaults starts in `.guest` |
| `testGuestThenRegister` | Register from guest → `.signedIn`, `guestKey` removed, `profileFirst == true` |
| `testGuestSignOut` | `signOut()` from guest → `.signedOut`, `guestKey` removed |
| `testRetiredGuestChoiceOpensSignIn` | Keep as it is: the old key still opens Sign in once |

UI test: add one step to `ScreenTourUITests` that taps `signin.guest` and expects Home.

### 4. Documents to update in the same change

| File | Change |
|---|---|
| `docs/architecture.md`, ADR-018 | Record the new decision, its date and the reason (5.1.1(v)) |
| `CLAUDE.md`, Architecture → UI | "`AuthGate` shows Sign in until someone signs in; sign-in is required" → sign-in is optional |
| `docs/app-store.md`, review notes | Replace "To sign in, tap Create account…" with "Tap Continue without an account, or create one; the account stays on the device" |
| `docs/profile/starting-screens.md` | Move the release-ready screenshots to "current", retake them from the real build |

---

## Verification (all fixes)

```bash
cd Packages/TrapCore && swift test
```

```bash
xcodebuild -project LIGOWSKY.xcodeproj -scheme LIGOWSKY -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

Then, on the Mac with `/mac-build`:

1. Run the app in a **Release** configuration in the simulator and check against the target screens:
   no Apple/Google buttons, no Role card, no Coach access card, "this device" everywhere.
2. Light and dark, iPhone and iPad (CLAUDE.md rule 4).
3. Fresh install → Continue without an account → record a round → Settings → Create account → the round is still there.
4. Delete account → back to Sign in; rounds stay.
5. Retake the screenshots in `docs/profile/starting-screens/` from the real build.

## Done when

- [ ] Privacy policy in the app and in `docs/privacy.md` names every stored field (A)
- [ ] No "iPhone" wording on screens that also run on iPad (B)
- [ ] Release build shows no Role card and no "Coach pending" (C)
- [ ] Decision on D recorded in ADR-018; if yes, guest mode works and its tests pass (D)
- [ ] `swift test` and the app scheme tests green; CI green before merging
- [ ] Screenshots retaken from the real build

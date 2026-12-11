# LIGOWSKY starting screens: profile folder

> **Status, 9 Dec 2026.** This folder was written when sign-in was required (ADR-018).
> It has since been applied to LIGOWSKY in a changed form (ADR-032 in `docs/architecture.md`): the app still opens
> on Home, and these screens are reached from **Settings → Account**. Fixes A (privacy text), B ("this device") and
> C (no Coach role in Release) are done as written; fix D became "Continue without an account" inside the account
> flow, with no guest state. The screenshots show the old build and the old name.

Sign in, Create account and the Athlete and Coach profile pages: how they work today, what App Review could reject,
and how to fix it. Made 9 Dec 2026. Nothing in this folder changes the app.

| File | What it is |
|---|---|
| [starting-screens.md](starting-screens.md) | Every starting screen: fields, rules, error messages, saved data. Includes the **release-ready version** with the App Store fixes |
| [implementation-plan.md](implementation-plan.md) | How to make those fixes in the code: files, changes, tests, order, checks |
| [starting-screens/](starting-screens/) | Screenshots of the **current build**: 9 light, 5 dark, iPhone and iPad |
| [starting-screens/release/](starting-screens/release/) | Screenshots of the **release-ready screens** (target design), 7 light, iPhone and iPad |

## Screenshots

**Current build**

| File | Screen |
|---|---|
| `01-sign-in-iphone-light.png` | Sign in, iPhone |
| `02-sign-in-ipad-light.png`, `02-sign-in-ipad-dark.png` | Sign in, iPad |
| `03-create-account-ipad-light.png`, `03-create-account-ipad-dark.png` | Create account |
| `04-profile-athlete-iphone-light.png` | Athlete profile, iPhone |
| `05-profile-athlete-ipad-light.png`, `05-profile-athlete-ipad-dark.png` | Athlete profile, top |
| `06-profile-athlete-bottom-ipad-light.png`, `06-profile-athlete-bottom-ipad-dark.png` | Athlete profile, bottom |
| `07-profile-coach-ipad-light.png`, `07-profile-coach-ipad-dark.png` | Coach profile |
| `08-coach-request-iphone-light.png`, `08-coach-request-ipad-light.png` | Coach request, as the athlete sees it |

**Release-ready (target)**, in `release/`

| File | Screen |
|---|---|
| `r01-sign-in-iphone-light.png`, `r02-sign-in-ipad-light.png` | Sign in with "Continue without an account", no Apple/Google buttons |
| `r03-privacy-policy-ipad-light.png` | New privacy policy |
| `r03-create-account-ipad-light.png` | Create account, "this device" wording |
| `r04-profile-athlete-iphone-light.png`, `r05-profile-athlete-ipad-light.png` | Profile without the Role card |
| `r06-profile-athlete-bottom-ipad-light.png` | Profile bottom, "this device" wording |

The profile screenshots use the app's demo mode, so "Yugan" and the coach "Arun Menon" are sample data. The
release-ready screens were built from a temporary copy of the app outside the project; the "Continue without an
account" link in them does nothing yet.

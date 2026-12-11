# Release 2 — Server accounts with OTP to email and mobile

**Status:** planned for version 2, not started. Kept apart from `docs/phases/` on purpose. Version 1 is a local build
only and is never released (owner, 16 Nov 2026), so version 2 is the **first App Store release** and has no existing
shooters to move over (see `README.md`).
**Version:** 9.0.0 (decision V1 in `README.md`, decided 16 Nov 2026).

## Requirement

**Every OTP goes to both the email and the mobile number.**

| Flow | Email | Mobile (SMS) |
|---|---|---|
| Create account | 6‑digit code, must be entered | 6‑digit code, must be entered |
| Forgot password | 6‑digit code sent | 6‑digit code sent |
| Change email or mobile in Settings | code to the new email | code to the new number |

The local version‑1 build keeps accounts on the iPhone (`DeviceAuthService`, ADR‑018): no OTP, no email or SMS, Forgot
password works with Face ID or the passcode, and an account cannot move to another device. Version 2 adds a server
`AuthService` so that:

1. **Create account** sends a code to the email **and** a code to the mobile; the account becomes active only when
   both are entered.
2. **Forgot password** sends a code to the email **and** the mobile; either code lets the shooter set a new password
   (so a lost phone or an unreachable inbox does not lock anyone out).
3. **Sign in** works on any iPhone or iPad with the same email and password.
4. **Delete account** removes the account from the server, not only from the phone (guideline 5.1.1(v)).
5. **Mobile becomes required** at Create account (today it is optional), because the SMS code needs a number.

Rounds, recordings, settings and the Basic/Pro/Premium plans are in `server-data-and-plans.md`: in version 2 the
server is primary for all of them. Sign‑in stays required, as in version 1 (no "Continue without an account").

## Owner decisions before work starts

| # | Decision | Recommendation | Why |
|---|---|---|---|
| D1 | Auth backend | **Supabase Auth**, called over its REST API with `URLSession` (no `supabase-swift` SDK) | 7.0.7 already used Supabase; email OTP, phone OTP and password reset are built in; calling REST keeps CLAUDE.md "no third‑party SDKs". Alternatives: Firebase Auth (needs Google's SDK), own server (most work and most to secure). |
| D2 | SMS provider | **Twilio Verify** (Supabase supports it directly); MessageBird or Vonage as alternatives | Sends and checks the SMS code; handles retries and fraud limits. Paid per verification; price varies by country. |
| D3 | India SMS registration | Register the sender and the OTP template on **DLT** (TRAI) before launch if shooters have Indian numbers | Unregistered commercial SMS to Indian numbers is blocked. Takes days to weeks; start early. |
| D4 | Email sender | **Custom SMTP** (Resend, Postmark or Amazon SES) on a domain you own | Supabase's built‑in mailer is rate‑limited and not meant for production. Needs SPF, DKIM and DMARC so codes do not land in spam. |
| D5 | Server region | Nearest to most shooters (for India: Mumbai) | Latency on range networks; data‑residency questions in the privacy policy. |
| D6 | Plan | **Supabase Pro** for production; free project for staging | Free projects pause after a week without activity, which would break sign‑in. |
| D7 | ~~Release‑1 device accounts~~ | **Not needed** (16 Nov 2026) | Version 1 is never released, so no shooter has a device account to move. |
| D8 | Sign in with Google and Apple | **Both, together** | The buttons are already drawn on Sign in (Debug builds only, `SocialSignIn` in `AuthScreens.swift`). Google needs Google's sign‑in (Supabase supports it as an OAuth provider; the app can use `ASWebAuthenticationSession` instead of Google's SDK). Offering Google makes Sign in with Apple **required** (guideline 4.8). Neither gives a mobile number, so the SMS code step still follows. |

## Proposed ADR‑019 (to move into `docs/architecture.md` when accepted)

**ADR‑019 Server accounts with email and SMS verification (amends ADR‑001, ADR‑018 and CLAUDE.md rule 3).** Accounts
move to Supabase Auth with Twilio Verify for SMS. `ServerAuthService` implements `AuthService` over HTTPS with
`URLSession`; no SDK. An account is active only when both the email and the mobile are confirmed. The anon
(publishable) key ships in the app through an `.xcconfig`; the service‑role key and the Twilio credentials never leave
the server. Access and refresh tokens are kept in the Keychain (`WhenUnlockedThisDeviceOnly`). No network at launch
still holds: a stored session is trusted offline and refreshed only when the shooter does something that needs the
server. This ADR covers the account (name, email, mobile, country, date of birth, role request); rounds, recordings
and settings go to the server too, under `server-data-and-plans.md`. `DeviceAuthService` stays for tests and for
offline development; it is not offered in Release builds.

## Flows

**Create account**
1. Form as today, with **Mobile now required** (same `AuthRules`: E.164, `+` and country code) → `POST /auth/v1/signup`
   with email and password.
2. Screen **"Check your email"**: 6 boxes, paste‑from‑Mail (`.oneTimeCode`), *Resend code* after 60 s, *Change email*.
   Verify (type `signup`) → email confirmed.
3. Screen **"Check your messages"**: the SMS code to the mobile, iOS offers it above the keyboard (`.oneTimeCode`),
   *Resend* after 60 s, *Change number*. Verify (type `phone_change`) → mobile confirmed.
4. Both confirmed → profile row written (name, country, birth date) → Home.
5. Leaving half‑way is safe: Sign in with an account that is missing a confirmation takes the shooter straight to the
   step still open.

**Forgot password**
1. Enter email → the server sends a code to the email **and** an SMS code to the mobile on that account. The screen
   always says "If an account exists, we sent codes to its email and mobile" (no account enumeration) and shows the
   number masked (`+91 ••••• ••210`) only after a code is entered.
2. Enter **either** code + new password (same password rules) → verify → update password → signed in.
3. All other sessions of that account are signed out.
4. Implementation: email via `POST /auth/v1/recover`; SMS via an Edge Function `send-reset-sms` that looks up the
   account's confirmed phone server‑side and starts a Twilio Verify check (the app never learns the number from the
   email alone).

**Change email or mobile** (Settings → Account): code to the new address or number; the old one stays until confirmed.

**Sign in**: email + password → tokens in the Keychain. Offline with a stored session: the app opens signed in. Offline
without one: "Sign‑in needs a connection. Connect to the internet and try again."

**Delete account**: confirm → Edge Function `delete-account` deletes the auth user, the profile **and all rounds,
settings and recordings on the server** → tokens wiped → signed out → the local cache is cleared.

**Sign in with Google or Apple** (D8)
1. Sign in → *Continue with Apple* (`ASAuthorizationAppleIDProvider`, Apple's own framework) or *Continue with Google*
   (Supabase OAuth through `ASWebAuthenticationSession`, so no Google SDK in the app).
2. The server creates or finds the account by the provider's verified email; no email code is needed.
3. First time only: "Add your mobile" → SMS code (the requirement above), then Home.
4. The Profile page opens next, as in version 1 (photo, role, country, date of birth; all optional, Skip goes to
   Home); the provider's profile picture can prefill the photo if the shooter agrees.
5. Turn `SocialSignIn.isShown` on for Release builds only when both buttons work end to end.

## No migration of device accounts

Version 1 never reaches shooters, so there are no device accounts to move (D7). Release builds of version 2 use
`ServerAuthService` only. The owner's own test accounts on their devices are simply created again on the server; the
first launch of version 2 on a device that still has a version‑1 device account opens Sign in, and the old Keychain
record is removed.

## Code changes

| Area | Change |
|---|---|
| `AuthService` protocol (`Packages/TrapApp/Sources/TrapApp/Auth.swift`) | add `verifyEmail(code:)`, `verifyMobile(code:)`, `resendCode(channel:)`, `requestPasswordReset(email:)`, `resetPassword(email:code:channel:newPassword:)`, `changeEmail`, `changeMobile`, `signOut()` (server revoke), `deleteAccount()`; `register` returns *pending verification* (which channels are still open) instead of an `Account` |
| `Account` | add `mobileVerified: Bool` next to `emailVerified` |
| `AuthRules` | mobile required in `issues(_:)`; new `AuthError` cases `codeWrong`, `codeExpired`, `tooManyCodes`, `offline`, `emailNotVerified`, `mobileNotVerified`, `smsUnavailable` — all `UserFacingError` |
| New `ServerAuthService` | REST calls, token store, refresh on demand, error mapping |
| HTTP | reuse the `HTTPClient` seam from `TrapWeather` (move it to `TrapPlatform` so both packages share it) |
| Gating | `NetworkMonitor`: auth calls only on a tap, never at launch; clear "needs a connection" state, not an alert (rule 11) |
| Screens (`AuthScreens.swift`) | one `CodeEntryView` used for email and SMS (title, masked destination, resend timer); Create account steps; reset with "use the email code or the SMS code"; change email/mobile rows in Settings. ADR‑018 said screens would not change; the code steps are the exception. Create account's mobile hint ("SMS verification comes with the server") goes. |
| Config | `Config/Auth.xcconfig` with the Supabase URL and anon key per build configuration (staging for Debug, production for Release) |
| Server | Supabase project: email OTP template (`{{ .Token }}`), OTP length 6 and expiry 600 s; phone provider Twilio Verify; rate limits; `profiles` table with Row Level Security (a user reads and writes only their own row); `role_requests` table for coach invitations; Edge Functions `send-reset-sms` and `delete-account` |
| Logging | `TrapLog.auth`: email, mobile and ids as `privacy: .private`, never codes, passwords or tokens |

## Privacy and App Store

- **App Privacy label** changes from "Data Not Collected" to: Contact Info (name, email, phone number), Identifiers
  (user ID), Other (date of birth, country) — all *linked to the user*, *not used for tracking*, purpose *App
  Functionality*.
- `LIGOWSKY/PrivacyInfo.xcprivacy`: add the matching `NSPrivacyCollectedDataTypes`.
- Privacy policy: what is stored, where (region), the processors (Supabase, the email sender, Twilio), how to delete.
- Review notes (`docs/app-store.md`): a demo account that is already verified (the reviewer cannot receive your SMS
  codes, so say so).
- CLAUDE.md rule 3 and the "Local‑first: no account, no server" line updated in the same PR as ADR‑019.

## Security checklist (add to `docs/security.md`)

- Only the anon key in the app; service‑role key and Twilio credentials only in Edge Function secrets.
- RLS on every table; a test that an anon request cannot read another user's profile or phone.
- OTP: 6 digits, 10‑minute expiry, single use, at most 5 tries per code, resend limited per email, per number and per IP.
- SMS pumping protection: Twilio Verify fraud guard on, allowed country list set to the countries you serve.
- Same password rules as version 1; the server's minimum length set to match.
- Tokens only in the Keychain; wiped on sign‑out, Delete account and a refresh that fails as revoked.
- Generic answers for sign‑in, reset and sign‑up so nobody can probe which emails or numbers have accounts.

## Tasks, in order

1. Owner decisions D1–D8 recorded in this file.
2. Start DLT registration (D3) and the Twilio account first — they take the longest.
3. Domain + email sender (SPF, DKIM, DMARC); Supabase staging and production projects; email and SMS templates.
4. ADR‑019 into `docs/architecture.md`; CLAUDE.md rule 3 updated.
5. `HTTPClient` moved to `TrapPlatform`; `AuthService` protocol extended; `DeviceAuthService` updated to the new shape.
6. `ServerAuthService` with unit tests against a stub `HTTPClient` (every endpoint, every error mapping).
7. `CodeEntryView`, Create account steps, reset flow, offline states; tests for `AuthModel` transitions (email done but
   mobile open, both done, reset by either channel).
8. Edge Functions (`send-reset-sms`, `delete-account`) and RLS policies; a script that checks RLS against staging.
9. Privacy manifest, privacy policy (needs a public URL: a GitHub Pages site or a domain), App Privacy answers,
   review notes.
10. TestFlight with the three external testers (at least one Indian number); first App Store release (version 2).

## Exit gate

On a real iPhone, against production:
- a new account receives the email code and the SMS code within 1 minute each; a wrong or expired code is refused
  with a clear line; the account is not active until both are entered;
- Forgot password sends both codes; a new password set with the email code works, and again with the SMS code;
- the same account signs in on a second device (iPad);
- Delete account removes the user from the Supabase dashboard;
- a device that still has a version‑1 device account opens Sign in on first launch and holds no old Keychain record;
- airplane mode: the app launches and records with a stored session; sign‑in shows the "needs a connection" line;
- no network request at cold launch (checked with the network log);
- App Review accepts the new privacy label.

## Costs to expect (check current prices before deciding)

Supabase Pro monthly fee; Twilio Verify per SMS verification (sign‑up and every reset send one SMS, resends cost
again); DLT registration for India; the email sender (free tiers usually cover a small app); a domain.

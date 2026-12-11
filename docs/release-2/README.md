# Release 2 documents

Everything planned for **version 2, the first App Store release**, lives in this folder, kept apart from `docs/phases/`
(version 1, phases 0–9) until the owner decides to start it.

**Owner's decision, 16 Nov 2026:** version 1 is **not** released. It stays a local build, run on the simulator and the
owner's own devices, and is never uploaded to TestFlight or the App Store. Version 2 is the first build shooters can
install. So:

- **No shooter has version‑1 data.** Every "migrate release‑1 users" step in these plans is dropped: moving device
  accounts to the server, "Upload your N rounds", keeping old Keychain names, and the upgrade tests from 8.0.0. The only
  version‑1 data is the owner's own test data; the backup file (Settings → Back up all rounds) carries it over if wanted.
- **Version number:** both apps ship as **`1.0.0`** (decision V2, 1 Dec 2026, which replaced V1's 9.0.0).
- **Privacy policy URL and website:** needed at the first App Store submission, so they belong to version 2 now.
- Phase 8 of `docs/phases/` (TestFlight and App Store submission) moves to the end of version 2.

| # | Decision | Outcome |
|---|---|---|
| V2 | One version number for both apps | **`1.0.0` for iOS and Android, decided by the owner, 1 Dec 2026 (Mac Session 7); replaces V1.** Neither store has ever had the app, so both start at 1.0.0 (build 1). Android already is 1.0.0+1; the Swift `MARKETING_VERSION` went from 8.0.0 to 1.0.0 on 1 Dec 2026 (mac-notes item 29, done). Before the first upload, check that App Store Connect has no earlier record for `com.yugan.ligowsky`. |
| V1 | Version number of the first App Store release | *Replaced by V2 (1 Dec 2026).* **`9.0.0`, decided by the owner, 16 Nov 2026.** Version 2 is a different app from the local 8.0.0 build (server, accounts, plans), and the number keeps the docs and git history unambiguous. Set `MARKETING_VERSION` to 9.0.0 when version‑2 work starts, not before. |

| File | What it covers |
|---|---|
| `server-accounts-otp.md` | Server accounts; OTP to email and mobile at Create account and Forgot password |
| `server-data-and-plans.md` | Server as the primary store for rounds, times, weather, recordings and settings; Basic, Pro and Premium plans; payments; admin page |
| `squad-mode.md` | Squad mode: a coach records a squad of up to 6 athletes on one phone; one round per athlete, saved to each linked athlete's account |

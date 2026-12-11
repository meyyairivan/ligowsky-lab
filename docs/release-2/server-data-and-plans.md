# Release 2 — Server as the primary store, with Basic, Pro and Premium plans

**Status:** planned for version 2, not started. Goes with `server-accounts-otp.md` (accounts, OTP, Google and Apple
sign-in). Version 2 is the first App Store release; version 1 stays a local build and is never released (owner,
16 Nov 2026, see `README.md`). Version 9.0.0 (decision V1).

## Owner's decision (13 Nov 2026)

In version 2 **the server is primary and mandatory** for everything a shooter records, not only the account:

| Data | Version 1 (local build) | Version 2 |
|---|---|---|
| Account, profile, role, athlete details (category, national shooter ID, ISSF ID), coach details (class, certification, grade, ISSF coach) | on the phone | **server** |
| Arms License details (number, type) and Weapon details (type, model, make, mfg details) | on the phone | **server**, in `firearms` (see below) |
| Profile photo (Profile page, shown on Home) | on the phone (`ProfilePhoto`, 512 px JPEG) | **server** (Storage `avatars/<user>.jpg`) |
| Rounds: range, field, scheme, targets, results, scores | on the phone | **server** |
| Times (call‑to‑shot, per target) | on the phone | **server** |
| Weather and conditions | on the phone | **server** |
| Audio recordings | on the phone | **server** (by plan, see below) |
| Settings (gun, ammunition, chokes, defaults) | on the phone | **server** |

What a shooter can do with that data depends on the plan: **Basic, Pro or Premium**.

This replaces ADR‑001 ("local‑first, the device is the source of truth") for version 2. The local version‑1 build
is unchanged.

## How "server primary" works on a range

Ranges often have weak or no signal, and the timer measures milliseconds on the audio thread. So:

1. **Recording never waits for the network.** The timer, the 25‑target entry and Undo/NO TARGET work exactly as today,
   saved first on the phone.
2. **Every change is queued and uploaded** as soon as there is a connection (an outbox). Each round has its id
   (`SessionID`), so an upload sent twice is stored once.
3. **The server copy is the master.** Rounds list, Analysis, Home and exports read from the server's data (cached on the
   phone for offline viewing). A new phone or iPad shows the whole history after sign-in.
4. **A round counts as saved when the server has it.** The Rounds list marks rounds still waiting to upload
   ("Not uploaded yet"), and the app reminds the shooter if something has waited more than a day.
5. **Recordings upload on Wi‑Fi by default** (about 1 MB per minute, AAC), with a setting to allow mobile data.
6. **Conflicts:** a round is normally edited on one phone. If two devices change the same round, the later change
   wins and the earlier version is kept in the round's history on the server.
7. **Deleting** a round removes it on the server too (kept 30 days in a recoverable bin, then erased).

## Plans (draft — the owner sets the final split)

| | **Basic** | **Pro** | **Premium** |
|---|---|---|---|
| Price | free (proposal) | monthly / yearly | monthly / yearly |
| Shot timer, 25‑target recording, all on the server | ✅ | ✅ | ✅ |
| History you can see | last 90 days or 50 rounds | everything | everything |
| Analysis (trap, station, break distance) | basic summary | full | full |
| Exports (scorecard PDF, CSV, backup) | scorecard only | all | all |
| Recordings kept on the server | — (phone only) | 20 GB | 100 GB |
| Devices | 1 | 3 | 5 |
| Coach sharing (a coach sees your rounds) | — | 1 coach | several coaches, club/team |
| Squad mode (coach records up to 6 athletes, `squad-mode.md`) | — | — | ✅ |
| Priority support | — | — | ✅ |

Rules that stay true on every plan:
- Data is **never deleted because a plan ends**: going from Pro to Basic hides older history and stops new recording
  uploads, but nothing is erased; upgrading again shows it all.
- The shooter can always **export everything** they recorded (App Store and data‑protection rules).

## Coach and athlete links (Map athlete)

The screens exist in version 1 (Debug builds only, sample athletes: `CoachLinks.swift`); version 2 makes them real.

1. **Coach → Profile → Map athlete**: searches athletes by name, national shooter ID or ISSF ID. The server returns
   only a public summary (name, category, IDs, country) and by name only for athletes who allow it (a
   "Let coaches find me" switch; exact ID always works, decision P9). Rate‑limited per coach.
2. **Request**: creates a `coach_links` row (`pending`). The athlete gets a **push notification** and, when they open
   the app, the **Coach request** pop‑up anywhere in the app: coach's name and credentials (class, certification,
   grade, ISSF coach), what the coach will see, **Accept** / **Decline**.
3. **Accept**: the link becomes `accepted`; the coach's **Your athletes** list shows the athlete with their details
   (category, IDs, country) and, with round sync, their rounds, scores and times. **Never** the arms license or
   weapon serial number.
4. **Decline**: `rejected`; the coach sees "Declined" and cannot ask again for 30 days.
5. **Remove**: either side ends the link at any time (athlete: Profile → Coach access; coach: long‑press the athlete).
   Access stops at once; nothing the coach saw is kept on the server for them.
6. Row Level Security: a coach reads an athlete's rows only while an `accepted` link exists; the app never decides
   access on its own.

| Table | Holds |
|---|---|
| `coach_links` | coach id, athlete id, status (pending/accepted/rejected/removed), requested/answered/removed timestamps |
| `squads`, `rounds.squad_id`, `rounds.recorded_by` | squad mode: the coach, date, range and member order; which squad and which coach a round came from (see `squad-mode.md`) |

Plans: Pro allows 1 coach per athlete, Premium several (see the plan table). Under‑18 athletes (from date of birth):
a request also needs a parent's or guardian's confirmation (decision P10).

## Payments

- Digital features on iPhone must be sold through **Apple In‑App Purchase** (guideline 3.1.1): auto‑renewable
  subscriptions with StoreKit 2. Apple keeps 15 % (Small Business Program, under 1 M USD a year) or 30 %.
- The server checks every purchase with Apple (App Store Server API and App Store Server Notifications v2) and stores
  the shooter's plan; the app asks the server what the shooter may do, never trusts the phone alone.
- A plan bought on iPhone works on iPad with the same account. Selling plans on a website as well is possible later.
- App Store needs: subscription group, prices per country, a free trial if wanted, "Restore purchases", and the terms
  and privacy links on the paywall.

## Server data (Supabase, with D1 in the accounts plan)

| Table / store | Holds | Who can read |
|---|---|---|
| `profiles` | name, mobile, country, date of birth, role, plan; athlete details: shooter category (from the list, or a typed name for Other), national shooter ID, ISSF ID; coach details: class (certified / non certified), certification (A/B/C, certified only), grade (national / international), ISSF coach (yes/no) | the shooter; their coaches; admin |
| `rounds` | one row per round: the **document v2 JSON** (same format as today's export, so CSV and the coach's tooling keep working) plus indexed columns (date, range, score, scheme) | the shooter; coaches they shared with; admin |
| `firearms` | arms license number and type; weapon type, model, make, manufacturing details (serial number) — **encrypted column by column** (Supabase Vault / pgsodium), never in logs or exports by default | the shooter; admin only with a logged reason; **not** coaches |
| `round_history` | earlier versions after an edit | the shooter; admin |
| `settings` | gun, ammunition, chokes, defaults | the shooter |
| `subscriptions` | plan, status, renewal date, Apple transaction ids | server only; admin |
| `coach_links` | which coach may see which shooter | both people; admin |
| Storage bucket `recordings/<user>/<round>.m4a` | audio | the shooter; shared coaches (Premium) |
| Storage bucket `avatars/<user>.jpg` | profile photo, redrawn on the phone before upload | the shooter; their coaches; admin |

Row Level Security on every table: a shooter reads and writes only their own rows; a coach reads only what is shared.

## Admin page (owner only)

A small private web page (not in the app), signed in with an admin account:
- users: total, new per week, **by sign‑in method** (email, Apple, Google), by country, by plan, by shooter category;
- look up a shooter by national shooter ID or ISSF ID (unique per user, so the same athlete is not registered twice);
- rounds: per day, per range, average score; storage used by recordings;
- subscriptions: active, trials, cancellations, revenue (from App Store Connect for money);
- coach requests to approve, with the coach's class, certification, grade and ISSF status beside each request; support lookups (a user's rounds, with care and a log of who looked).

The admin page uses the server's admin key on the server side only; that key never ships in the app.

## No migration of version‑1 libraries

Version 1 never reaches shooters, so there is no "Upload your N rounds" step. Every shooter starts on version 2 with an
empty library on the server. The owner's own version‑1 test rounds can come over with the existing backup file:
Settings → Back up all rounds in the local build, then Restore or import a backup in version 2 (the importer reads every
backup format the app has written), which uploads them like any new rounds.

## What changes in the app and the rules

| Area | Change |
|---|---|
| CLAUDE.md rule 3 and ADR‑001 | server is primary in version 2; network needed to sync, never to time or record |
| `TrapData` | `RoundRepository` gets a server implementation; the SwiftData store becomes the offline cache and outbox |
| Rounds list, Analysis, Home | read through the repository as today; "Not uploaded yet" state; plan limits on history |
| Recorder | upload queue for `.m4a` files; Wi‑Fi‑only setting |
| New screens | Plans (paywall), Manage subscription, Restore purchases |
| Account deletion | deletes the account **and** all rounds, settings and recordings on the server (guideline 5.1.1(v)) |
| Notifications | remote push becomes possible (upload stuck, coach comment, plan renewal); still asked only when useful, never at launch |
| Validation | the server checks every uploaded round with the same rules as `Validation.sanitized` (CLAUDE.md rule 12) |

## Privacy and App Store

- App Privacy label: Contact Info (name, email, phone), **User Content** (audio recordings, rounds and scores),
  Identifiers (user ID), **Purchases**, **Location** if the range position is stored for weather, Usage data only if
  analytics are added. All *linked to the user*, *not used for tracking*.
- Privacy policy: what is stored, where (server region), for how long, who can see it (coaches the shooter chose),
  how to export and delete.
- Microphone recordings on a server are sensitive: say so plainly in the app before the first upload, with an off
  switch.
- Arms license and weapon serial numbers are sensitive (theft and misuse risk): the Profile page note changes from
  "Kept on this iPhone only" to say they are stored encrypted on the LIGOWSKY server and seen only by the shooter;
  ask before the first upload; the shooter can keep them on the phone only (owner decision P8).
- Review notes: a demo account with a Pro plan and sample rounds.

## Costs to expect

Supabase Pro plus usage: database size is small (a round is a few KB), **recordings dominate** (about 1 MB per minute;
a 25‑target round is roughly 10–15 MB). Storage and download traffic grow with Pro/Premium users; set the plan quotas
with that in mind. Apple's commission on subscriptions. Email and SMS as in the accounts plan.

## Owner decisions before work starts

| # | Decision | Recommendation |
|---|---|---|
| P1 | Is Basic free? | Yes: the timer and recording stay free, so shooters try it on the range |
| P2 | What each plan includes | Start from the draft table; fix recordings, history and coach sharing first |
| P3 | Prices and trial | One price per plan, monthly and yearly, 14‑day trial of Pro |
| P4 | Recordings on Basic | Kept on the phone only, uploaded when the shooter upgrades |
| P5 | History limit on Basic | Hidden, never deleted |
| P6 | Coach sharing in version 2 or later | Later (9.1) unless a club is waiting for it |
| P7 | Web access for shooters | Later; the admin page first |
| P8 | Arms license and weapon details on the server | Upload only with the shooter's consent; encrypted; admin access logged; coaches never see them |
| P9 | Can coaches find every athlete by search? | Yes by exact ID; by name only for athletes who switch "Let coaches find me" on |
| P10 | Coach requests for athletes under 18 | Need a parent's or guardian's confirmation |

## Tasks, in order (after the accounts plan's tasks 1–5)

1. Owner decisions P1–P10.
2. Server tables, Storage bucket, RLS policies, round validation function; tests that one user cannot read another's
   rounds.
3. Server `RoundRepository` + outbox in `TrapData`; tests for offline recording, duplicate upload, edit conflict,
   delete.
4. Recording upload queue with Wi‑Fi setting.
5. StoreKit 2 subscriptions, server receipt checks and App Store notifications; plan limits in the app.
6. Admin page.
7. Privacy label, policy (public URL), review notes; TestFlight with the three testers on a real range with no signal.

## Exit gate

On a real iPhone at a range:
- a full round recorded in airplane mode is complete on the phone and appears on the server within a minute of
  reconnecting, once, with the same scores and times;
- the same account on an iPad shows the round and its recording (Pro);
- a Basic account sees its last 90 days, upgrades in the sandbox, and then sees all history;
- deleting the account removes its rounds and recordings from the server;
- the admin page shows the user under the right sign‑in method and plan;
- the timer's accuracy is unchanged (detector regression set within 7 ms).

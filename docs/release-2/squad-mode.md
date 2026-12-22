# Release 2 — Squad mode: a coach records a squad of up to 6 athletes

**Status:** planned for version 2, the first App Store release (owner's decision, 13 Nov 2026; version 1 stays a
local build, 16 Nov 2026). Depends on `server-accounts-otp.md` (accounts), `server-data-and-plans.md` (rounds on the
server, coach ↔ athlete links). Not in the local version‑1 build.

## What it does

In a match or training session one coach's phone follows a whole squad (1–6 athletes) shooting together. The coach
enters direction and result for each target as the squad rotates; the app produces **one round per athlete**, saved
to **each athlete's own account**.

## Who can be in a squad

- Athletes the coach is **linked to with access given** (Map athlete). Only their rounds go to their accounts.
- An athlete without the app or without a link can be added **by name** as a guest; that round stays with the coach
  and can be shared as a scorecard or CSV, or claimed later when the athlete links (decision S3).

## Setup (one screen)

1. **New squad round** (Record → New round → Squad).
2. Range, field, scheme, type and weather: entered once, shared by every round in the squad.
3. Add 1–6 athletes **in shooting order** (drag to reorder). Each gets a start station from the order, as ISSF squads
   do; the coach can change it.
4. **Timing per athlete**: External microphone (one athlete, the one wearing the transmitter), phone mic (less accurate at a
   distance), or none.

## Recording

- The entry panel shows **whose turn it is**: avatar, name, station and target number ("Priya · Station 3 · T7").
  Direction and result as today; after the result the panel moves to the next shooter in the rotation.
- Each athlete's round keeps every Olympic Trap rule unchanged (CLAUDE.md rule 5): 25 targets, start station,
  3‑4‑5‑1‑2 order, 2 right / 1 straight / 2 left per station, G/Y/R. **Skip, Re‑time, Undo and NO TARGET** act on the
  athlete whose turn it is (rule 6); Undo can also go back to the previous shooter.
- The shot timer arms only for an athlete whose timing is on; shots fired during result entry are ignored, as today.
- **Squad scoreboard** above the panel: the 6 athletes in order, targets done and score, the current shooter
  highlighted; tap one to jump to their round (to correct an entry).
- Kill‑and‑resume restores the whole squad, as it does a single round.

## Result

- 6 rounds, each a normal round: the athlete's initials end its session id, it counts in their Rounds, Home and
  Analysis like any round they recorded, with "Recorded by <coach>" on it.
- A **squad id** links the rounds (squad scoreboard and squad scorecard). It is stored **beside** the round on the
  server (`rounds.squad_id`), **not inside** the document v2 JSON or the CSV, so the interchange formats and the golden
  tests stay unchanged (CLAUDE.md "Interchange stays compatible").
- Rounds upload through the same outbox as any round (recorded offline first, uploaded on reconnect).

## Access rules (server)

- The coach can write a round to an athlete's account **only while their link is accepted**; Row Level Security checks
  it on every insert.
- Athlete sees the round at once, marked "Recorded by <coach>" (decision S2: or approve each first).
- The athlete can delete a coach‑recorded round from their account; the coach keeps their squad view without it.
- Removing the link stops new rounds; rounds already written stay the athlete's.

## Code changes

| Area | Change |
|---|---|
| TrapCore | `SquadSession`: up to 6 `RoundSession`s, the shooting order, whose turn, station per shooter, squad undo. `RoundSession`, `RoundRules` and the golden fixtures untouched. Unit tests for 1–6 shooters, every start order, undo across shooters. |
| TrapApp | Squad setup screen, "whose turn" entry panel, squad scoreboard, timing choice per athlete; resume of a squad. |
| ShotTimer | No detector change (rule 1). `TimerSession` arms per active shooter only. |
| TrapData / server | `rounds.squad_id`, `rounds.recorded_by`; `squads` table (coach, date, range, member order); RLS for coach writes. |
| TrapReports | Squad scorecard: one page with every athlete's 25 targets and score. |

## Owner decisions

| # | Decision | Recommendation |
|---|---|---|
| S1 | Squad size | **1–6** (decided 13 Nov 2026) |
| S2 | Coach‑recorded rounds: visible at once or approved by the athlete | Visible at once, marked "Recorded by", athlete can delete |
| S3 | Guests (no app or no link) in a squad | Allowed by name; round stays with the coach until the athlete links and claims it |
| S4 | Plan | Squad mode in **Premium** (coach / club feature) |

## Exit gate

On a real range with a squad of 6:
- 6 complete rounds recorded on one phone, station rotation correct for every shooter;
- each linked athlete sees their round on their own phone after sync, with correct score and "Recorded by";
- undo across shooters, NO TARGET and kill‑and‑resume work mid‑squad;
- the external microphone athlete's call‑to‑shot times within 7 ms of reference; others' timing as chosen;
- document v2 JSON and CSV of each round byte‑identical in shape to a single round (golden tests green).

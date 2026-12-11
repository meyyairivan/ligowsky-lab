# Phase 8 — Release engineering and App Store `[CMS · SEF]`

**Moved to version 2 (owner, 16 Nov 2026).** Version 1 is a local build only and is never released, so this phase runs
once, at the end of version 2 (`docs/release-2/`), for the first App Store release. The release is **1.0.0**, the same
as Android (decision V2 in `docs/release-2/README.md`, 1 Dec 2026); TestFlight with the three testers still applies.

Follow `docs/app-store.md`.

- Version 1.0.0, build 1; tag `v1.0.0-b1`.
- `Scripts/archive.sh` or the TestFlight workflow → internal testing → external testing with Yugan, Khalid and Pittu.
- Run the detector regression set on the release build; run every package test; accessibility pass; screenshots light
  and dark on 6.9" and 13".
- App Privacy answers, export compliance, review notes, support and privacy URLs.

**Exit gate:** external beta used on at least three range sessions without a blocking defect; submission accepted;
`v1.0.0` tagged on the accepted commit.

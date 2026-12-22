# LIGOWSKY LAB — App Store release review: India, EU, USA, local-first subscription

*Written 26 November 2026, from the repository as it is today (Swift app 8.0.0, `docs/app-store.md`,
`LIGOWSKY/PrivacyInfo.xcprivacy`, `docs/privacy.md`, ADR‑018, `docs/release-2/`). This is engineering and product
analysis, not legal or tax advice: have a lawyer and a chartered accountant confirm the points marked ⚖.*

---

## 1. Verdict in one paragraph

The app is in good shape for review on privacy: no tracking, no SDKs, a correct privacy manifest, honest usage
strings, account deletion, "Data Not Collected" is a truthful nutrition label. Releasing **local‑first with a
subscription** is possible and legal in all three regions, and it is the cheapest model to run and to keep compliant.
But four things must change before submission, and two of them are business decisions:

1. **Mandatory device‑only sign‑in will very likely be rejected** (guideline 5.1.1). Remove it for a local release.
2. **Open‑Meteo's free API is non‑commercial only.** A paid app needs their commercial plan, another provider, or
   Apple WeatherKit.
3. **A subscription must show "ongoing value"** (guideline 3.1.2(a)). A pure on‑device timer can be rejected; give the
   subscription real recurring value and offer a lifetime purchase beside it.
4. **The Release 2 plan in this folder contradicts the request.** `server-data-and-plans.md` makes a server the
   primary store (Supabase, rounds, recordings, arms licence details). "No customer data on our server" means that plan
   is replaced, not built. Decide which one is the product.

"SaaS" here means *subscription software*, not a hosted service: Apple bills, the app checks the entitlement on the
device with StoreKit 2, and no server of yours is needed.

---

## 2. What the code already gets right

| Area | State | Evidence |
|---|---|---|
| Privacy manifest | ✅ no tracking, no collected types, required‑reason APIs declared (UserDefaults CA92.1, file timestamp C617.1, disk space E174.1) | `LIGOWSKY/PrivacyInfo.xcprivacy` |
| Usage strings | ✅ microphone, location, Face ID, all specific and true | `project.pbxproj` lines 386–388 |
| Network | ✅ one optional call (weather), none at launch, works offline | CLAUDE.md rule 3, `TrapWeather` |
| No third‑party SDKs, no analytics | ✅ MetricKit only | ADR‑016 |
| Account deletion in the app | ✅ Settings → Account → Delete account | ADR‑018 |
| Exports the user owns | ✅ CSV, PDF, PNG, JSON backup | `TrapReports`, `TrapData` |
| Encryption export | ✅ HTTPS only → "exempt" answer | `docs/app-store.md` |
| Accessibility work | 🟡 Dynamic Type AX3 checked, VoiceOver and keyboard still open | `docs/progress.md` |

Still open before any submission (from `docs/progress.md`): device timing with the External microphone, a full round on a
range, backup → reinstall → restore on device, performance gates, VoiceOver, TestFlight, screenshots, the 1024 icon in
the B&W system, a public privacy policy and support URL (the GitHub repository link in `docs/app-store.md` only works
if the repository is public — use a small website instead).

---

## 3. Apple rules that decide this release

### 3.1 Sign‑in (guideline 5.1.1(v) and 5.1.1(i)) — **high rejection risk today**

Apple: if an app has no significant account‑based features, people must be able to use it without logging in. Today
the account lives only on the phone, unlocks nothing that needs an account, and collects name, email, mobile, country
and date of birth for no function. ADR‑018 already records that the owner accepted this risk. For a local‑first
release the risk buys nothing:

- **Recommendation:** remove the mandatory sign‑in (keep `AuthService` behind the protocol for a later server). A
  local "Profile" (name, category, club) for the scorecard header is fine and needs no password.
- Purchases do **not** need your account: StoreKit ties them to the Apple ID, and "Restore purchases" brings them back
  on a new phone or the iPad.
- Asking for date of birth and mobile number without a need also makes data‑minimisation harder to argue under GDPR
  and DPDP if you ever add a server.

### 3.2 Subscriptions (guideline 3.1.1, 3.1.2)

- **3.1.1:** anything unlocked inside the app must be sold through Apple In‑App Purchase (StoreKit). No Razorpay,
  Stripe or UPI inside the app for digital features (exceptions in 3.4 below).
- **3.1.2(a) ongoing value:** auto‑renewing subscriptions are for services with dynamic, ongoing value over time.
  Reviewers do reject offline utilities that simply lock features behind a monthly fee. What counts: consistent
  substantive updates, new content, sync, data services.
  For LIGOWSKY, things that make the subscription defensible without your own server:
  - **iCloud sync between iPhone and iPad** through CloudKit's *private* database (the data sits in the shooter's own
    iCloud; you cannot read it, so it is still "Data Not Collected");
  - weather fill and condition history (a paid data source);
  - the full Analysis report, trends over all history, Analysis PDF;
  - "Time a recording" and round audio;
  - new schemes, finals formats and a stated release cadence in the description.
- **Offer a lifetime (non‑consumable) unlock beside the subscription.** It removes most 3.1.2 doubt, many shooters
  prefer it for a tool, and it costs you nothing to run because there is no server.
- **3.1.2 mandatory paywall content:** title, length and price of each subscription, price per unit, what is included,
  a link to Terms of Use (EULA) and the Privacy Policy *in the app* and in the App Store metadata, "Restore purchases",
  clear trial terms (what is charged and when). Missing links is the most common 3.1.2 rejection.
- Free features must stay usable: the shot timer and a 25‑target round should work on the free tier, or reviewers and
  shooters see a paywall in front of the core function.
- If a subscriber deletes the account (if you keep one), tell them billing continues through Apple until they cancel.

### 3.3 Other guidelines that touch this app

| Guideline | What it means for LIGOWSKY |
|---|---|
| 2.1 completeness | Review notes and a way to test the timer without a range (already written in `docs/app-store.md`; update when sign‑in goes). No placeholder screens. |
| 2.3 metadata | Screenshots of the real app; do not promise millisecond accuracy you have not verified on device. |
| 2.5.4 background | No background audio mode — correct, keep it (ADR‑010). |
| 4.2 minimum functionality | Fine; this is a real tool. |
| 5.1.1(iii) data minimisation | Ask for location only when the shooter taps Weather — already so. |
| 5.1.2 data use | Nothing shared — keep it that way. |
| 1.x / age rating | The 2025 questionnaire (4+, 9+, 13+, 16+, 18+) asks about weapons content. A shot timer with no depiction of violence is normally the lowest rating; answer honestly. **Do not** collect firearm licence or weapon details (Release 2 plan P8) in a local‑first release; it adds risk and no feature needs it. |
| 3.1.3 / 3.1.1 links | Do not mention cheaper web prices inside the app except where the region allows it (3.4). |

### 3.4 Selling outside Apple (optional, region by region) ⚖

- **USA:** since the April 2025 Epic v. Apple injunction, US storefront apps may include buttons/links to buy on your
  website with no Apple commission. You would need a web checkout and a way to unlock the app — which means a server
  and an account, contradicting "no server". Not worth it at launch.
- **EU:** under the Digital Markets Act there are alternative business terms (link‑outs, alternative payment
  processors, other app marketplaces) with their own Apple fees. Stay on the **standard terms** at launch; revisit if
  EU revenue becomes material.
- **India:** standard terms; the CCI case against Apple is not a basis to plan on.

### 3.5 Apple's commission and money flow

- Join the **App Store Small Business Program** before launch: 15 % commission instead of 30 % while proceeds are
  under USD 1 M per calendar year. Subscriptions after one year of paid service are 15 % anyway.
- Apple is the **merchant of record** in India, the EU and the USA: Apple collects and remits GST/VAT/US sales tax on
  customer purchases. You receive net proceeds monthly in your bank account.
- Prices are set per storefront from Apple's price points; EU prices include VAT. Suggested starting points (check
  against local willingness to pay):

| Storefront | Monthly | Yearly | Lifetime |
|---|---|---|---|
| India | ₹199 | ₹1,499 | ₹3,999 |
| USA | $4.99 | $34.99 | $79.99 |
| Euro countries | €4.99 | €34.99 | €79.99 |

  Add a 14‑day free trial on the yearly plan (Apple introductory offer). Apple's pricing tool can auto‑equalise other
  storefronts from a base country.

---

## 4. Regional law

Key point for all three: **the law follows the data.** If personal data never reaches you (no server, no analytics,
no email collection), most privacy obligations have little to attach to. What still applies is consumer, tax,
platform and accessibility law. ⚖ throughout.

### 4.1 India

| Topic | What applies |
|---|---|
| **DPDP Act 2023 and DPDP Rules 2025** | Rules notified November 2025; consent‑manager rule from 13 Nov 2026, main obligations (notice, consent, security, breach reporting, children's data) from about 13 May 2027. You are a "data fiduciary" only for data you determine the purpose of *and process*. Data that stays on the shooter's phone, never sent to you, is outside practical scope. Weather coordinates go to Open‑Meteo, not stored, not linked — state this in the privacy policy. If you later add a server, DPDP applies in full (verifiable parental consent for under‑18 is stricter than GDPR's). |
| **IT Act 2000 / IT Rules 2021** | Publish a privacy policy and a grievance contact (name, email) — put a grievance officer line in the privacy policy and support page. |
| **Consumer Protection (E‑Commerce) Rules 2020** | Price and terms shown clearly; a grievance contact. Apple's paywall rules cover most of it. |
| **Tax** | Apple collects GST from Indian buyers. Your proceeds from Apple (a foreign entity) are income; GST registration and an LUT for export of services may be needed above the threshold; TDS/foreign remittance paperwork (Form 15CA/CB is on the payer side; Apple handles its own). **Ask a CA before the first payout.** |
| **Arms Act** | Not triggered by a timing and scoring app; it would become relevant only if you stored licence or weapon data (Release 2 P8) — another reason to drop it. |

### 4.2 European Union (plus EEA; treat UK the same — UK GDPR)

| Topic | What applies |
|---|---|
| **GDPR** | Applies to *your processing* of personal data. Local‑only data processed by the shooter on their device is not processed by you. The weather request sends coordinates to Open‑Meteo (an Austrian/EU service) with the shooter's IP address — that is a transfer you cause: name it in the privacy policy with its purpose (user‑requested weather) and legal basis (performance of the service the user asked for). Support emails and diagnostics bundles the shooter chooses to send are personal data you then hold: say how long you keep them. |
| **ePrivacy (Art. 5(3))** | Storing data on the device that is strictly necessary for the function the user requested needs no consent banner. No cookies, no tracking → no banner. |
| **Digital Services Act — trader status** | Mandatory in App Store Connect. A paid app is a trader. Your address, phone and email are **shown publicly on every EU product page**; for an individual account that is a home address. Apps without verified trader status were removed from the EU store in February 2025. **Use an Organization developer account (D‑U‑N‑S number) with a business address.** |
| **Consumer law (Consumer Rights Directive, Digital Content Directive)** | 14‑day withdrawal right and conformity of digital content: Apple runs refunds; you must keep the app working as described. Clear auto‑renewal terms (already required by Apple). |
| **European Accessibility Act (from 28 June 2025)** | Covers e‑commerce services; micro‑enterprises (fewer than 10 staff and turnover/balance ≤ €2 M) are exempt for services. Even if exempt, finishing VoiceOver and Dynamic Type work (`docs/app-store.md` gates) is the right target. |
| **VAT** | Apple collects and remits; nothing for you to file for App Store sales. |
| **Languages** | Not legally required for the App Store; English listing is accepted EU‑wide. Localisation is a sales decision. |

### 4.3 USA

| Topic | What applies |
|---|---|
| **Federal privacy** | No general federal law. FTC Act §5: your privacy policy and label must be **true** — "Data Not Collected" and "audio stays on this iPhone" must stay accurate in every release. |
| **COPPA** | Applies if you collect personal information from under‑13s. You collect nothing → fine. Do not add a date‑of‑birth field just to have it. |
| **State privacy laws (CCPA/CPRA etc.)** | Thresholds (e.g. USD 25 M+ revenue or large data volumes) and "collection" both unmet. |
| **State auto‑renewal laws (e.g. California ARL)** | Clear and conspicuous renewal terms, consent before charging, easy cancellation — Apple's subscription sheet and Settings → Subscriptions satisfy the mechanics; your paywall text must state the terms plainly. |
| **Sales tax** | Apple collects and remits. |
| **Export (EAR)** | HTTPS only → the encryption exemption; answer "No non‑exempt encryption". |

---

## 5. Third‑party terms that matter for a paid app

| Item | Issue | Action |
|---|---|---|
| **Open‑Meteo** | The free API is **for non‑commercial use**; commercial use needs an API subscription. Data is CC BY 4.0 (attribution required). | Before charging money: buy Open‑Meteo's commercial plan (fixed monthly price, sized by calls), **or** switch to **Apple WeatherKit** (500,000 calls/month included in the Developer Program membership, attribution "Apple Weather" required, no extra privacy disclosure for Apple). WeatherKit fits "no third parties" best. Either way, show the attribution in the app. |
| **External microphone** | Naming external microphone in the listing is factual compatibility; do not use external microphone logos or imply endorsement. | Write "works with external receivers such as the External microphone". |
| **ISSF / "Olympic"** | "Olympic" is a protected term in many countries (IOC; in the US the Ted Stevens Act). "Olympic Trap" as the discipline's descriptive name is widely used, but app name and branding must not suggest IOC/ISSF affiliation. | Keep the subtitle descriptive; no Olympic rings; consider "Trap shooting" in the subtitle and keep "Olympic Trap" in the description and keywords. |
| **Name LIGOWSKY** | Check a trademark search in India (IP India), EUIPO and USPTO, class 9 (software) and 41 (sports). | ⚖ search before the listing goes live. |

---

## 6. Documents and accounts needed

1. **Apple Developer Program, as an Organization** (D‑U‑N‑S number, legal entity, website). The seller name shown on
   the App Store becomes the company, and the DSA address is the business address.
2. **Paid Applications Agreement**, banking and tax forms in App Store Connect (India bank account; W‑8BEN‑E for the US
   tax treaty rate on US sales — the India–US treaty reduces withholding).
3. **Small Business Program** enrolment.
4. **Website** (one page is enough) with: privacy policy, terms of use (or Apple's standard EULA linked), support
   contact, grievance contact for India.
5. **Privacy policy rewrite** (`docs/privacy.md`): remove the account paragraph if sign‑in goes, add the weather
   provider and attribution, add support‑email retention, add an India grievance line, add "purchases are processed by
   Apple; we receive no payment details", add an effective date.
6. **App Privacy answers:** "Data Not Collected" stays correct with StoreKit (Apple processes purchases) and CloudKit
   private database (not accessible to you).
7. **Age rating questionnaire, export compliance, DSA trader status, content rights** in App Store Connect.

---

## 7. Recommended product shape

| | Free | LIGOWSKY Pro (monthly / yearly / lifetime) |
|---|---|---|
| Shot timer with External microphone, 25‑target round, station rule | ✅ | ✅ |
| Rounds list and single‑round scorecard (PNG) | last 20 rounds | unlimited |
| Analysis report, trends, trap/station tables, Analysis PDF | summary tiles | full |
| CSV and JSON backup | ✅ (never lock a shooter's own data) | ✅ |
| Weather fill | — | ✅ |
| Round audio and "Time a recording" | — | ✅ |
| iCloud sync iPhone ↔ iPad | — | ✅ |

Rules worth keeping: never delete or hide data the shooter already recorded when a subscription lapses (read‑only
access stays); the backup export is always free (it is also the best answer to "I lost my phone" in a local‑first app).

---

## 8. Engineering changes, in order

1. Remove mandatory sign‑in; keep a local profile; delete the stored account fields and Keychain item on upgrade from
   test builds. Update ADR‑018 and `docs/app-store.md` review notes.
2. Replace Open‑Meteo free usage (WeatherKit or the commercial plan) with attribution on screen. Update the location
   string if the provider changes.
3. StoreKit 2: one subscription group (monthly, yearly, intro trial) and one non‑consumable lifetime; entitlement from
   `Transaction.currentEntitlements` verified on device (signed JWS — no server); paywall with all 3.1.2 items;
   Restore purchases in Settings; StoreKit configuration file and tests; a "Pro" flag in `AppModel` that views read.
4. CloudKit private‑database sync for rounds (optional for 9.0, strong for 3.1.2).
5. Finish the device, VoiceOver and range checks in `docs/progress.md`; then TestFlight internal → external.
6. Listing: name, subtitle, keywords, description stating local‑first and the subscription terms, screenshots 6.9" and
   13" iPad, review notes with how to test the timer and how to reach the paywall (Apple tests IAP in sandbox).
7. Same model on Android later (Google Play Billing, Play's Data safety form says "no data collected"); Google Play has
   its own 15 % first‑USD‑1 M tier.

---

## 9. Risks, ranked

| # | Risk | Likelihood | Mitigation |
|---|---|---|---|
| 1 | Rejection for forced sign‑in without account features (5.1.1(v)) | High | Remove sign‑in |
| 2 | Rejection: subscription without ongoing value (3.1.2(a)) | Medium | Sync, weather, update cadence, lifetime option |
| 3 | Commercial use of Open‑Meteo free tier | Certain if unchanged | WeatherKit or paid plan |
| 4 | Missing EULA/privacy links on paywall or metadata | Medium | Checklist in step 3 |
| 5 | Home address published in the EU | Certain on an individual account | Organization account |
| 6 | Timing claims not verified on device | Medium | external microphone device checks before marketing "milliseconds" |
| 7 | Shooter loses phone and data (local‑first) | Medium | Backup reminders, iCloud sync |
| 8 | "Olympic" / name conflicts | Low–medium | Descriptive use, trademark search |

## Sources

- Apple, App Review Guidelines and 5.1.1(v) reference: https://developer.apple.com/app-store/review/guidelines/ ,
  https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion
- Apple, offering account deletion: https://developer.apple.com/support/offering-account-deletion-in-your-app
- 3.1.2 ongoing‑value rejections reported by developers: https://developer.apple.com/forums/thread/768364 ,
  https://community.revenuecat.com/general-questions-7/app-review-rejection-guideline-3-1-2-ongoing-value-6617
- Apple, EU DSA trader requirements: https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements ;
  removals Feb 2025: https://techcrunch.com/2025/02/18/apple-purges-apps-without-contact-info-from-eu-app-store-as-dsa-deadline-hits
- Open‑Meteo terms and pricing: https://open-meteo.com/en/terms , https://open-meteo.com/en/pricing
- DPDP Rules 2025 phased dates: https://www.azbpartners.com/bank/indias-digital-personal-data-protection-act-phased-rollout-and-key-compliance-milestones/ ,
  https://yourstory.com/2025/11/digital-personal-data-protection-dpdp-rules-2025-rollout-over-18-months

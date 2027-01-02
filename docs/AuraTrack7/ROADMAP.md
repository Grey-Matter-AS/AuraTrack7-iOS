# AuraTrack7 roadmap (iOS first: iPhone, iPad, Apple Watch; Android later)

**Name (decided 2026-11-03):** the native apps are called **AuraTrack7** on every platform (home-screen name, store listings, watch app). All roadmap files live in `docs/AuraTrack7/`.

## Context
AuraTrack7 is a privacy-first seizure diary and timer for people with epilepsy and their caregivers. It began as a PWA (M0–M7, version 7.0.8); families asked for **native apps**. The apps are **fully native**, **open source**, **free forever with no ads** and **as secure as possible**. The PWA is deprecated (D-24) and is **a reference, not a limit** (2026-12-28): it is read for clinical rules and what the data means; the app is built as the best app the platform allows.

This is the **permanent roadmap**: the base document every session works from. No milestone starts until you approve its own `N<n>.md`. Current state: `STATUS.md`. Screen terms: `glossary.md`.

## Current direction (D-21, D-24, D-26, D-30, D-32)
- **iOS first:** iPhone, iPad and Apple Watch until the first App Store release (N24). The first release is for iPhone, iPad and Apple Watch Care Circles. A Care Circle member on Android has no app until Phase A; people without the app get the SMS that the iPhone prepares.
- **Android, Wear OS and F-Droid are deferred, not cancelled.** Their settled design is kept whole in **Phase A** at the end of Part C; no milestone above it carries Android work.
- **The specification and test vectors are owned here** (`docs/spec/`, `Packages/AuraVectors`, D-25), so Android can catch up later without guessing.
- **No home hub (D-26):** devices sync when they meet on the same Wi-Fi or by QR code or file; alerts go through each device's own alarms and the sealed relay.
- **A person's data stays on their own devices unless they, or whoever decides for them, send it (D-32):** a caregiver's device sees only what the person's keeper allows, per category; alerts go through the relay, data only between devices near each other (`docs/spec/sharing.md`).
- **Automatic Recording (D-30):** the Watch's movement feature, opt-in, off by default, never called detection on screen.
- **The acceptance list for iOS** is `ios-requirements.md`.

---

# Part A: The settled decisions (binding)

## A1. Platforms and tools (Apple; Android's in Phase A)
| | |
|---|---|
| Devices | iPhone, iPad, Apple Watch |
| Minimum OS | iOS/iPadOS 26, watchOS 26 (D-22) |
| Build with | Newest stable Xcode (27.x), Swift 6 language mode, strict concurrency, warnings as errors |
| UI | SwiftUI, Observation (`@Observable`), SF Symbols, the Human Interface Guidelines; only system components plus `AuraKit` |
| Architecture | Feature code in local Swift packages, value types, `async/await`, actors |
| Storage | SwiftData (file protection `.complete`), our per-record AES-GCM sealing on top |
| Keys | Secure Enclave and Keychain (`ThisDeviceOnly`), LocalAuthentication (Face ID, Touch ID, device passcode; no separate PIN, K1) |
| Crypto | CryptoKit (AES-GCM, P-256 ECDH, HKDF, SHA-256), CommonCrypto PBKDF2 (backups) |
| Background, alerts | UserNotifications (time-sensitive, Critical Alerts), AlarmKit, ActivityKit, BackgroundTasks |
| Tests | Swift Testing, XCTest/XCUITest (incl. `performAccessibilityAudit`), the layout audit |
| Lint/format | swift-format |
| Shipped third-party code | **None** |

**Promise (binding):** the app uses the platform's standard components, navigation and idioms, so it feels made for it. The PWA's look is not copied.

## A2. Repositories
- **`AuraTrack7-iOS`** (this one, D-23): the Xcode project, the local Swift packages, the specification and vectors (`docs/spec/`, D-25), and the plan (`docs/AuraTrack7/`). Copies from the web repository (`AuraTrack7-Shared/` translations and tokens, `docs/plan/`, `docs/brand/`) are never edited here (`scripts/sync-shared.sh`).
- **`AuraTrack7`** (the web repository): the deprecated PWA, its server and its TypeScript packages, kept as a reference.
- **`AuraTrack7-Relay`** (public, D-24): the push relay, built in N17.

## A3. Privacy and security (binding)
- **No data collection by us or by anyone we let in.** Medical data and user ids stay on the Care Circle's devices. No analytics, no crash SDKs, no ads, no tracking, ever.
- **The hosted-server rule:** "No records on any hosted server. The only hosted part is the push relay: opt-in at Care Circle setup, it passes on sealed alerts it cannot read and keeps nothing."
- iCloud Backup and iCloud Drive only ever hold unreadable data (keys are `ThisDeviceOnly`; backup files are encrypted). Moving to a new phone goes through the Care Circle or our backup file.
- **HealthKit: read only, never write**, except the workout session on the Apple Watch (D-28).
- No Siri, Spotlight or suggestion donations with content; lock-screen surfaces show neutral text, no names by default. Anything more on the Lock Screen (the first-aid card, N12.13) is opt-in and shows exactly what will appear.
- Third-party keyboards refused; app-switcher snapshot covered.
- Record content may be logged in debug builds only, with fake data; release builds log none (D-24). Bonjour service names are random or generic.
- Every release has an SBOM and a threat-model check.

## A4. Data
- **Our own formats only (D-25):** the app reads and writes its own encrypted backup (`.atbak`, PBKDF2-SHA256 600,000 rounds + AES-GCM) and its own CSV. It does not read PWA backups or the PWA's CSV.
- CSV import and export in our format, for spreadsheets and doctors (lossy by nature); a value the import can't read is listed as a problem, never dropped.
- **Only the current format is read** (7.0.8 onwards): no legacy paths, aliases or guesses (D-18). Data from before 7.0.8 is refused with a clear message before anything is written; the app never deletes records on load (D-24).
- Stored data uses codes, not text; labels come from the shared i18n copy in 9 languages.

## A5. Care Circle and alerts (D-26)
- One Care Circle of iPhones, iPads and Apple Watches.
- **Sync:** devices meet on the same Wi-Fi (Network.framework, Bonjour + TLS with the Care Circle keys; service names random or generic, D-24), or exchange an update by QR code or file. **No hub.** Two devices apart sync when they meet again.
- **Alert routes, layered:**
  1. the recording phone or Watch: its own alarms (notifications and AlarmKit, scheduled at Start)
  2. anywhere: the **sealed relay** (one shared relay for all Care Circles, opt-in at Care Circle setup), with the location sealed in the alert when the Care Circle has turned that on (N17)
  3. people without the app: an SMS the iPhone prepares and the user sends (never on the recording screen)
- **Who sees what (D-32):** every record belongs to one person; the person's keeper (the person, a parent, a representative) grants each caregiver's device categories (Alerts, Record, Seizures, Videos …), never pre-ticked; sync sends each device only what it may hold; a watch sends only to its own iPhone, as the keeper chose, and measures only its wearer; no Bluetooth of our own; nothing about a person through a server.
- **Relay design:** sealed addresses (push token sealed to the relay's key, plus a per-recipient Care Circle secret, so only Care Circle members can send to a phone); alerts signed by a Care Circle member and sealed to the receiving device; constant size; no database, no logs; least-privilege keys; GitHub Actions deploy with OIDC; budget alert; max instances. Hosted on **Google Cloud Run, `europe-north1`** (the relay's only Google part). **Code written (D-31):** `AuraTrack7-Relay`, TypeScript on Node with no packages; deploying it is yours.

## A6. Watch, health data, Automatic Recording
- **The Apple Watch is in the first release.** A standalone recording on the Watch comes right after N12 (N9 part 1); Watch depth after Care Circle sync (N9, the rest).
- **No general health data (D-35, 2027-01-02):** N18 is dropped (no heart rate read from Health afterwards, no night-before data, no live measuring, no statistics, no medications from Health). Kept: heart rate during recordings on the person's own watch (D-28) and State of Mind and Cycle Tracking in the check-in (N12d), on the person's own devices only.
- **Automatic Recording (D-30, replaces "detection, hidden"):** monitoring whenever the wearer chooses; strong, rhythmic movement noticed starts a 20-second countdown with I'm OK on the wrist; if not stopped, **a recording starts automatically, counting from the estimated onset** (marked approximate). In every build, **opt-in, off by default**, with a "not a medical device; does not replace supervision" notice; never called detection on screen. Your regulatory adviser confirms the wording before the App Store release (D-8).
- **Only the owner (D-35, replaces D-32's wearer):** a watch belongs to whoever owns the iPhone it is paired with (or is a Family Setup watch of its own); heart rate and Automatic Recording only on a person's own watch, for that person. Caregiver devices never measure or read Health. Apple Health is read live only on a person's own device, never copied.

## A7. Licence, regulation, distribution, CI
- **GPL-3.0-or-later with an app-store exception** (GPLv3 §7 additional permission) plus a **name policy** for AuraTrack, AuraTrack7 and the logo (forks must rename): names used with ™, a §7(e) term declining rights to the names, `TRADEMARKS.md`. Registration optional and later.
- **Regulation: the class is pending a classification check (D-26, decision 15).** Timing a seizure and alerting at the emergency threshold may make the app a medical device under EU MDR Rule 11 (Norway through the EEA), possibly above Class I (D-8 assumed Class I, self-declared). The check comes before beta (N22, N23); the class decides what the screens and listings may say.
- Distribution: the App Store (Grey-Matter AS).
- **CI: GitHub Actions only**, on pull requests and by hand, every action pinned by full commit hash (D-24). Apple signing via an App Store Connect API key in a GitHub environment limited to release tags, with you as required approver.

## A8. Way of working (binding)
- Milestone by milestone; you approve each milestone's `N<n>.md` before it starts; **you commit**.
- **The PWA is a reference, not a limit** (2026-12-28): read it for clinical rules and what the data means; build what the platform does best. Anything decided here that changes stored data or rules goes into the spec (`docs/spec/`) with `proposed` cases, never only into Swift.
- Medical data integrity first; codes, not text, in stored data; 9 languages; careful, neutral wording; one term per meaning (`glossary.md`).
- A feature isn't done until its unit, UI and audit tests pass and the vectors pass. UI tests and audits run with your permission, after fixes are batched.
- While building, the layout audit runs on iPhone 18 Pro and iPhone 17e; the full matrix (`scripts/audit-matrix.sh --all`) when a major component is finished and before a release.

## A9. Compatibility and platform-only features (binding; D-18, D-19, D-20)
- **No compatibility with versions before 7.0.8** (D-18). ILAE 2025 is the only classification; no 6.1 importer; every record has one shape; medication forms are codes.
- **Forward compatibility always:** every record carries `dataVersion` (2). A record of an unknown type or with a value this version does not know is kept, synced, backed up and counted on Home ("Records this device cannot show yet"), never dropped or edited away. From 7.0.8 on, a model change converts the records it changes.
- **The cluster rule counts inside one window** (default 3 seizures within 8 minutes, first to last) (D-19).
- **Every platform-only extra states what it needs and what happens without it** (`extras.md`); safety never depends on an extra; missing permissions the alert relies on are shown in Set-up and in the recording settings (D-20).
- **Data from a platform-only feature gets a code in the spec before it is built**, so other versions and Android later can show or count it.
- **Audits run on the oldest and the newest supported OS**, not only every screen size.

---

# Part B: What we need (yours)

## B1. Accounts and requests
1. **Apple Developer Program**, organisation (done). App Store Connect: app record (done), bundle ids `eu.greymatter.auratrack7` and `…watchkitapp` (done), the App Group `group.eu.greymatter.auratrack7`, the extension ids when their targets exist, an **App Store Connect API key** for CI.
2. **Apple requests:** Critical Alerts (sent 2026-12-26, waiting); the workout-session question for monitoring (sent 2026-12-26, waiting); HealthKit needs the capability only (the Watch's workout session and the check-in). Local Push Connectivity is **not needed** (no hub, D-26).
3. **Regulatory adviser**, for the classification check before beta (N22) (your track).
4. **A clinician** (epilepsy nurse or neurologist) for the review before beta (N23), and a few families for testing.
5. **Trademark registration: not now.**
6. *(Phase A)* Google Play, Firebase, F-Droid.

## B2. Hardware
- Mac with Apple silicon; test devices: a small iPhone, a large iPhone, an iPad, an Apple Watch (ideally cellular). *(Phase A: Android phone, tablet, Wear OS watch.)*

## B3. Software
- Xcode 27.x, Git, **Claude Code**. Simulator runtimes: iOS 26 + latest, watchOS 26 + latest. Node 24 or later for the relay only (`AuraTrack7-Relay`, D-31; installed on the Mac).

## B4. Preparation decisions (settled)
- Bundle ids `eu.greymatter.auratrack7` and its extensions; display name **AuraTrack7**; version **7.0.x**, three parts always (D-22). Security reports contact in `SECURITY.md`.

---

# Part C: Milestones

Sizes: S (days), M (1–2 weeks), L (2–4 weeks), XL (more). Each milestone gets its own `N<n>.md` with slices, approved before it starts, and a sign-off file mapping every item to its tests. Numbers are kept, so references elsewhere stay valid.

## The iOS order
State on 2026-12-31: everything up to N17 is built and committed (device checks and some UI test runs open, see `STATUS.md`); the relay's code is written, not deployed.

| Order | Milestone | What you have afterwards | State |
|---|---|---|---|
| 1 | **N0** | Project on devices, CI, accounts, requests | in progress (Apple's answers, CI) |
| 2 | **N1** | Licence, security and rules files; threat model v1 | built |
| 3 | **N2**, **N3** | Specification and vectors; packages, design system, audits | built |
| 4 | **N4**, **N5** | Rules passing the vectors; encrypted store, app lock, backup format | built |
| 5 | **N6**, **N7** | Recording with alerts; start from the Lock Screen | built |
| 6 | **N8**, **N10** | Seizure editor; History and charts | built |
| 7 | **N11**, **N12**, **N12d** | Medications; people, Settings, set-up wizard, wellbeing check-in, EEG diary, help | built |
| 7b | **N8c** | The 3D body map, where it started and how it spread, the body heat map in History and R-1 | built (your look at the running app open) |
| 8 | **N12.13**, **N12.14** | The emergency plan's content and the opt-in first-aid card; the travel card | built |
| 9 | **N11b** | Medication supply and scanning a box | built |
| 10 | **N9 part 1** | Recording on the Apple Watch, hands-free phases by voice | built |
| 11 | **N13**, **N14**, **N15** | Video; reports with questions for the doctor; restore and automatic backup. **Checkpoint: you use it daily with your own data** | built |
| 11b | **N12.15** | Trips on the travel card | built |
| 12 | **N16**, **N17** | Care Circle sync without a hub; alerts through the relay. **Checkpoint: the Care Circle works** | built (app side); relay code written (D-31), not deployed |
| 13 | **N9**, the rest | Watch depth; Automatic Recording, opt-in (D-30) | built |
| 13b | **Part 0** | The watch's wearer; heart rate and Automatic Recording only for the wearer; the explicit send to iPhone (D-32) | built |
| 13c | **N16b** | Who sees what: keepers, grants, filtered sync, videos home, a person on every record (D-32) | built; its keepers and grants replaced by N16c |
| 13d | **N16c** | The Care Circle: people, roles, links, who decides, Recording Mode Simple or Advanced (D-33); first-launch review; English text review (`text-style.md`) | built |
| 14 | **N19** | The full iPad experience (`N19.md`) | built |
| 14a | **N16d** | One Care Circle page; every device belongs to someone; the Family Setup watch (D-35, `N16d.md`) | **in progress** (approved 2027-01-02) |
| 14b | **N19b** | The full test round: every test and audit on iPhone, iPad and Watch; stability and usability fixes | started (iPhone 17e run); the rest after N16d |
| 14c | **Family Setup watch** | A watch with no iPhone of its own: alerts through the relay, records by export (D-32) | moved into N16d (D-35) |
| 14d | **N20** | Accessibility (Assistive Access refined) and languages | not started |
| — | **N18** | Health data (with medications from Health) | **dropped** (D-35, 2027-01-02) |
| 15 | **N21**–**N24** | Security review, classification and regulatory file, clinical review, TestFlight beta, **App Store release** | not started |

## Built (details in each `N<n>.md` and `N<n>-signoff.md`)
| # | What was built |
|---|---|
| N0 | The web repository moved into six folders; the Xcode project on devices; requests sent. Open: Apple's answers, CI on macOS. |
| N1 | `LICENSE` exception, `TRADEMARKS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, threat model v1. |
| N2 | `docs/spec/` (data model, codes, rules, recording, crypto, merge, CSV, later editor, history, medications, settings, wellbeing, EEG) and the vectors in `Packages/AuraVectors` (D-25). |
| N3 | Packages `AuraModel`, `AuraRules`, `AuraCrypto`, `AuraStore`, `AuraKit`, `AuraReports`; design tokens; the layout and accessibility audit with its self-test; placeholder widget. |
| N4 | Model, catalogue, clinical rules and the recording engine in Swift, passing the vectors, with fixed-seed property tests. |
| N5 | Sealing, recovery kit, backup file, drop box; hybrid clock and field-level merge; sealed store with change log and tombstones; app lock (device passcode or biometrics, K1); app-switcher cover; keyboard refusal. |
| N6 | Home, the recording screen with alerts and the 12-minute stop, the emergency screen, Log a Past Seizure, Set-up. |
| N7 | Locked-start drop box, App Intent, Control Centre control, Lock Screen widget, Live Activity with buttons, Siri, AlarmKit alarms, Home Screen widget. |
| N8 | Seizure editor (Classification, Timeline, Notes, body map), detail, Profiles, Saved Symptom Sets, Between Seizures. |
| N10 | History with filters, trend chart and timeline, detail with danger flags, iPad side by side, last-entry widget. |
| N11 | Medications (add, change, stop, restart, delete for a mistake), doses on Home, dose history, assumed and missed doses, reminders and alarms. |
| N12 | Dose check, people, Settings, set-up wizard, Wellbeing, EEG diary, Help, backup and its reminder, the brand wordmark, the terminology pass; Assistive Access marked as optimised (D-26). |
| N12.13, N12.14 | The emergency plan per person, the opt-in first-aid card, the travel card (`N12b.md`, `N12b-signoff.md`). |
| N11b | Medication supply and scanning a box (`N11b-signoff.md`). |
| N9 part 1 | Recording on the Apple Watch, hands-free phases by voice (`N9-part1-signoff.md`). |
| N13, N14, N15 | Video; reports R-1 to R-4 in 9 languages and questions for the doctor; restore, automatic backup, CSV import (`N13-N15-signoff.md`). |
| N12.15 | Trips on the travel card (`N12c.md`, `N12c-signoff.md`). |
| N12d | The wellbeing check-in and the EEG diary rebuilt; Apple Health read for State of Mind and cycle (`N12d.md`, `N12d-signoff.md`). |
| N8c | The 3D body map, start and spread, the heat map and R-1's body page (`N8c.md`, `N8c-signoff.md`). |
| N16, N17, N9 (the rest) | Care Circle sync (same Wi-Fi, QR, file); sealed alerts and the Notification Service Extension (relay off until deployed); complications, Double Tap, heart rate, `AuraDetect` and Automatic Recording (`N16-N17-N9b.md`, `N16-N17-N9b-signoff.md`; D-30 since). |
| Part 0 | The watch's wearer; heart rate and Automatic Recording only for the wearer; the explicit send to iPhone (`Part0-signoff.md`). |
| N16b | Filtered sync (protocol 2), tidying, videos home, export and backup limits, signing (`N16b-signoff.md`); its keepers and grants replaced by N16c. |
| N16c | The Care Circle (D-33): people with roles, links, who decides, requests, the care log, Who Uses This Device, emergency phones, Recording Mode; the first-launch review; the English text review (`N16c-signoff.md`, `text-style.md`, `text-review.md`). |

## Milestone details
The sections for built milestones are kept for reference; their sign-offs say what was built. **Next: N16d (one Care Circle page, the Family Setup watch, `N16d.md`), then the rest of N19b (the full test round). N18 is dropped (D-35).**

### N12.13 · The emergency plan's content (S–M; planned with you first)
- Per person, the doctor's written instructions: rescue medication and when to give it, when to call an ambulance, the emergency number, and contacts; on the emergency screen and in the set-up wizard. The clinical rules (alert at 5 min from Start, cluster 3 in 8 min, 12-minute auto-stop) do not change.
- **First aid on the Lock Screen (D-26):** the plan on the Live Activity, the emergency screen and the Watch during a recording, so a bystander or a new caregiver can help without unlocking. **Off by default;** turning it on shows exactly what will appear.
- Spec and cases in `docs/spec/`, `proposed`.

### N12.14 · Emergency card when travelling (S)
- First aid and the person's plan in the local language (Translation framework, on the device, marked as machine translation; the 9 app languages reviewed by people) and the local emergency number for the country the phone is in.

### N11b · Medication supply and scanning a box (M)
- **Supply:** the amount left (tablets, ml), counted down by doses marked taken (not by assumed doses), "About N days left" on the medication, a reminder before it runs out; a new box adds to it. New fields and rules in the spec with `proposed` cases.
- **Scan:** the camera reads the name and strength from a box or a prescription label (VisionKit, on the device) to fill in the form, and the amount in a new box; the person checks and saves; the dose check still applies.

### N9 part 1 · Recording on the Apple Watch (L)
- A standalone recording on the Watch: Start, the phase buttons, the timer, the warning and alert haptics and the 12-minute auto-stop, by the same rules as the phone; the finished recording is sent to the phone with WatchConnectivity and saved there; a recording started on one is seen on the other.
- **Hands-free phases by voice (D-26):** Siri phrases End Aura, End Seizure, Back to Usual Self (App Intents) on the phone and the Watch; no buttons added.
- **Done when:** a Watch recording reaches the phone intact in every order of events (Watch first, phone first, out of range), with tests.

### N13 · Video (M)
- Recording during a seizure (AVFoundation), front or back, overlay with start time and elapsed; linked to the seizure; stays on the recording device (from N16b also the person's own devices and caregivers with the Videos grant, D-32); file protection; never in a backup.
- **A Video button on the recording screen (D-27)**, the one exception to "no extra buttons"; the phase buttons stay on the camera screen.
- **Done when:** F-209 passes; storage and deletion tested.

### N14 · Reports and export (XL)
- Report for the doctor, event log, monthly diary, EEG diary (PDFKit / `ImageRenderer`), following `docs/plan/report-inventory.md`; CSV export in our format; preview; share sheet.
- **Questions for the doctor (D-26):** a list kept between visits (from Home, a seizure's detail, or Siri), printed at the top of the report, ticked off after the visit.
- Assumed doses always shown apart from doses marked taken, never merged into a taken percentage. Prolonged in reports = the person's plan alert minutes, stated in every report (D-27). Reports in 9 languages (D-27).
- **Report-number vectors:** the same data always gives the same numbers.
- **Done when:** F-701–F-707, F-584 and F-408 pass; you've reviewed the PDFs.

### N15 · Restore, automatic backup and CSV import (M)
- Restore from our own backup file (Files, share sheet, "Open in AuraTrack7"), with a comparison report; nothing older than 7.0.8 taken in.
- **Automatic encrypted backup (D-26):** the `.atbak` file on a schedule (BackgroundTasks) to a folder you choose (iCloud Drive or Files); the cloud only ever holds an unreadable file; the reminder counts it. The passphrase is kept in this device's Keychain only (D-27).
- CSV import in our format: problems listed, nothing written until confirmed, duplicates skipped.
- **Done when:** F-801, F-802, F-805 pass; a backup made on one device restores on another with a matching comparison report.

### N12.15 · Trips on the travel card (M; approved 2026-12-28, `N12c.md`)
- Per person, **several trips** (country, first and last day, language; overlapping or back to back), in Settings → Emergency Plan → Trips. Each trip is a record (backed up, restored, synced later).
- **Prepared before leaving:** saving a trip downloads the language and translates the plan on the device; the translation is kept with the trip so the card opens without a signal; a plan changed later shows "Translate Again".
- **One reminder 3 days before** ("ready", or "needs the internet once"); no medical detail in it.
- **During the trip:** a small card on Home with the local emergency number and the travel card; the emergency screen calls the local number and opens the travel card in the trip's language. The location, when allowed, wins over a planned trip.
- **Local emergency numbers for every country** (the medical number where it differs, 112 where mobile phones take it), `proposed` until checked against an official source. No printable card.

### N16 · Care Circle sync (XL)
- Create and join by QR code (camera) and PIN; device names; follow people; remove a device (keys replaced); sync by meeting on the same Wi-Fi (Bonjour + TLS); update by QR code or file; "Care Circle up to date?"; conflict notes. **No hub (D-26).** The sync protocol is written in `docs/spec/` first, with vectors.
- Multi-device tests: simulators meeting in different orders; deletions; removal; devices on different versions (records the older one can't show are kept and counted).
- **Done when:** F-803, F-804, F-1101–F-1106 pass in a Care Circle of iPhones, an iPad and a Watch. (F-1201, F-1202 and F-1204 were the hub's: dropped, D-26; the daily backup comes from N15's automatic backup.)

### N17 · Alerts through the relay (L; app side built; relay code written, D-31; deploying is yours)
- `AuraTrack7-Relay` built (D-31) and deployed (A5, yours); APNs sender; the Notification Service Extension opens the sealed alert; Critical Alerts where granted.
- The opt-in question during Care Circle setup; per-device and per-person alert choices; plain statement of what passes through Apple and the relay.
- **Alert-only token** kept so a recording started from the Lock Screen alerts at once.
- **Where it happened (D-26):** opt-in, off by default: the location sealed in the alert so a caregiver knows where to go, and saved on the seizure for the diary. A new code in the spec, a clear permission text.
- SMS: a message the iPhone prepares from the emergency screen.
- **Done when:** F-1203 passes for every sender and receiver (iPhone, iPad, Watch); relay compromise tests (forged, replayed and unsigned alerts are shown nowhere).

### N9, the rest · Watch depth and Automatic Recording (XL; built; D-30)
- Complications and Smart Stack; Double Tap and the Action Button on Ultra; standalone recording on a cellular Watch; the Watch in Care Circle sync; heart rate at a high rate during a recording.
- **Automatic Recording (`AuraDetect`; D-30: opt-in in every build, off by default, a notice first; was "hidden behind a release flag"):** monitoring sessions the wearer starts and stops (workout session if App Review agrees); rule-based detector for generalised tonic-clonic seizures (rhythmic movement + heart-rate rise) on the Watch; a countdown on the wrist (15–30 s) to cancel; then a recording starts automatically from the **estimated onset**, marked "detected" and "approximate"; caregivers alerted; cancelled detections kept and counted as false alarms; a **replay bench** in CI with recorded sensor traces.
- **Done when:** the detector passes the replay bench on synthetic traces (done); since D-30 the opt-in and notice are tested instead of the release flag.

### Part 0 · The watch's wearer and the explicit send (S; next, D-32)
- **Who Wears This Watch?** on first launch and in the watch's settings (a person, or a caregiver); "Still Worn by [name]?" after the watch is taken off and put on again.
- Heart rate kept, and Automatic Recording offered, only when the recording's person is the wearer.
- **Send recordings to [iPhone]?** Send Automatically or Only When I Choose, nothing pre-selected; Send to iPhone on each recording; "Not Sent Yet" list. Alerts always go. (`sharing.md` rules 13–15.)
- **Done when:** unit tests for the wearer and send rules, a Watch UI test, the Watch build; your device check.

### N16b · Who sees what (XL; plan `N16b.md` for your approval first, D-32)
- A person on every record (`personId` or circle-wide), the keeper on the person, co-keepers, handover.
- Grants per device and category, signed by a keeper device; Who Can See What; the question when a device joins; the app lock for changes.
- Sync filtered per device (grants first, then digests over what the other may hold); flow home; deletion on withdrawal, expiry and removal.
- Videos: a caregiver's film goes home over the same Wi-Fi (sealed, resumable, confirmed); the Videos grant.
- Exports and backups limited to what the device may hold; the `export` grant.
- **Done when:** the 19 scenarios of `sharing.md` pass as rules tests and stories; `sharing.json` vectors; a property test that no device receives a category it lacks.

### Family Setup watch (L; built inside N16d, D-35)
- An independent Watch app: joins by a join file and the PIN, sends its own alerts through the relay, exports its records by hand (sealed); reminders when not exported. Whether HealthKit, the workout session and Automatic Recording work on such a watch is checked on a device first.

### N18 · Health data and correlations · **dropped** (D-35, 2027-01-02)
- Dropped at your answer in the N18 discussion ("this section is useless"): no heart rate read from Health
  after a seizure, no night-before data, no live measuring through the relay, no statistics or
  correlation views, no medications from Health. Kept as built: heart rate during recordings on the
  person's own watch (D-28), Automatic Recording (D-30), State of Mind and Cycle Tracking in the check-in
  (N12d), on own devices only.

### N16d · One Care Circle page; every device belongs to someone; the Family Setup watch (XL; plan `N16d.md` for your approval, D-35)
- Always a Care Circle, even for one person; one page for people, roles, devices (Belongs To), what each
  device measures and where its data goes, and the circle's settings; set in one place only.
- A watch belongs to its iPhone's owner; Caregiver devices never read Health; Start for [name] on a
  Caregiver's watch; Recorded Twice and Combine; overlapping records count once in the cluster rule;
  emergency plan contacts picked from the Care Circle; the Family Setup watch, after device tests.
- **Done when:** the stories in `N16d.md` pass; the `proposed` vectors pass; no setting outside the page
  changes who a device belongs to; a Caregiver device cannot read Health or send heart rate (tests).

### N19 · The full iPad experience (L; plan `N19.md` for your approval)
- The sidebar with More's pages; split views for every list and detail; Home in two columns; the
  recording screen readable at arm's length; the editor beside History; readable form widths.
- Multiple windows with one recording across all of them; Stage Manager and Split View at every size;
  the menu bar, keyboard shortcuts and keyboard order; pointer; drag and drop of reports, CSV and videos;
  Pencil on the body map.
- **Done when:** the audit passes on every iPad and window size and the iPad UI tests pass (both run in
  N19b); you've used it on your iPad.

### N19b · The full test round (M; after N19)
- **Why:** much was built quickly and checked mostly by unit tests; the problems you found by eye
  (first set-up, wording, a page that looked unfinished) got past them.
- Warnings are errors in every package too (today only the app targets stop on them; a real bug slipped
  through as a package warning).
- Every package test, vector, app unit test, UI test and layout audit, on iPhone (small and large),
  iPad (three sizes, both orientations, window sizes) and the Watch; a watchOS UI test target; every
  failure fixed, not skipped. Tests use a fixed clock and wait on work, never on time.
- Real-life stories walked end to end in the simulator with screenshots for you: first launch alone;
  a parent setting up for a child; a seizure from the Lock Screen; a long seizure and a cluster; a
  missed dose; a backup and restore; two devices in a Care Circle; the watch; the iPad stories of
  `N19.md`. Anything confusing is reported in plain words before it is fixed.
- A review of crash and data-loss risks: silent save failures, a recording or form left half-way when
  the app is closed, conflicts between devices.
- A short device checklist for you (what a simulator cannot show: the Lock Screen, alarms, the watch,
  two real devices), gathering the device checks still open from N4 to N17.
- **Done when:** the whole suite passes twice in a row on the full matrix; zero audit issues; your
  device checklist is done; no open (D) items.

### N20 · Accessibility and language pass (M)
- VoiceOver, Voice Control, Switch Control on every screen; Reduce Motion, Bold Text, Increase Contrast, colour-blind check; the Watch app too.
- **Assistive Access (D-26):** marked as optimised in N12; here recording, Home and the emergency screen are refined for it and tested on a device.
- The screen strings in the 9 languages from `glossary.md`, reviewed by native speakers (at least Norwegian); English (US) as its own localisation of the en-GB base; store-listing texts in all 9.
- **Done when:** manual pass on real devices with each assistive technology; zero audit issues.

## Release

### N21 · Security hardening and review (M)
- Threat model rechecked against the code; SBOM review; key handling review (Secure Enclave, relay); an independent review if possible.
- **Done when:** findings fixed or accepted by you in writing.

### N22 · Classification and the regulatory file (M, alongside every milestone, finished here)
- **First, before beta (decision 15):** the classification check with a regulatory adviser or Statens legemiddelverk. The class, this milestone's file and what the screens and listings may say follow from the answer.
- Then the file for that class: intended-use statement (one text, used in listings, About and the declaration); risk management (ISO 14971); software lifecycle records (IEC 62304: requirements = this roadmap and the parity list, verification = sign-off files and CI); usability evidence (IEC 62366); post-market surveillance plan; declaration of conformity; UDI; EUDAMED; labelling. Change control for releases and toolchain updates.
- **Done when:** your adviser signs off.

### N23 · Beta (M)
- **Before the first external tester:** the classification answered (N22); a clinical review of the wording, phases, default plan and reports by an epilepsy nurse or neurologist; then testing with real caregivers.
- TestFlight (internal, then external with a few families); feedback and fixes.
- **Done when:** a few families have used it for at least two weeks with no data loss.

### N24 · First App Store release (S)
- Store listings in 9 languages (records and times seizures, reminds of the emergency plan, shares within the Care Circle; never "detects", "predicts", "prevents", "life-saving"; not a replacement for emergency services); privacy labels ("Data not collected", checked word for word against Apple's rules on end-to-end encrypted data); medical device status as the classification says; screenshots per device family and language; phased release.
- **Done when:** AuraTrack7 is live on the App Store; tagged.

## After the first release (ordered, each a milestone when its time comes)
| # | Milestone | Content |
|---|---|---|
| N25 | Automatic Recording validated | Clinical traces in the replay bench and results stated; any claim only after your regulatory confirmation; onboarding and limits text reviewed |
| N26 | Watch depth | Watch-only Care Circles, more complications, Smart Stack relevance |
| N28 | Mac | Native macOS app (SwiftUI) for reports and desktop use |
| N29 | Structured export | FHIR export of reports (prepared by the coded model), for a possible Helsenorge route later |
| N30+ | Feature requests | From families and doctors, each through the normal milestone process |

(N27, "the PWA's new role", was removed: the PWA is deprecated, D-26.)

## Permanent yearly cycle
| When | Milestone "Platform year YYYY" |
|---|---|
| June (WWDC) | Read what's new; list new APIs that fit AuraTrack7 (with a privacy check); plan |
| July–August | Build against the betas in a branch; fix deprecations; new extras behind availability checks |
| September | Release with the new SDKs; raise the minimum OS by the rule below; regulatory change record |
| Yearly | Rotate relay keys, review the threat model, licence and trademark, renew the Apple membership |

**Minimum-OS rule:** keep supporting an OS while Apple still ships security updates for it and it is above a few percent of our users' devices (as seen in App Store Connect's anonymous figures). Raised at most once a year, announced in the app one version ahead.

## Phase A: Android (deferred; starts after N24, or earlier only if you say so)
Planned in detail when it starts, from the specification, the vectors, `parity.md` and `extras.md`. The settled Android design, kept here so nothing is lost:

| Slice | Content |
|---|---|
| A0 | Google Play (organisation account) and Firebase (Messaging only, Analytics never; €1 budget alert, `europe-north1`) accounts; Android Studio and the WSL toolchain (JDK 21, SDK); the Android project and its CI |
| A1 | Foundations: design system, model and rules, secure store and lock |
| A2 | Core features: recording to import |
| A3 | Care Circle (sync with iPhones on the same Wi-Fi), alerts (FCM, UnifiedPush for F-Droid, automatic SMS), Wear OS |
| A4 | Tablets and foldables, accessibility, security review, Play and F-Droid release |

- **Platform:** phone, tablet, foldable, Wear OS watch; Android 12 (API 31), Wear OS 4 (API 33); newest stable Android Studio, AGP, Kotlin 2.x (K2), compile/target SDK latest; Jetpack Compose, Material 3, Compose for Wear OS; one-way data flow, ViewModel, Hilt, coroutines and Flow, version catalogs; Room and DataStore with our per-record AES-GCM sealing; Android Keystore (StrongBox where available), BiometricPrompt; `javax.crypto` (AES-GCM, ECDH P-256, PBKDF2WithHmacSHA256), HKDF over HmacSHA256; foreground service (`health`/`specialUse`), notification channels, exact alarms, WorkManager; JUnit, Compose UI tests, Robolectric, Accessibility Test Framework, screenshot tests; Android Lint, warnings as errors. **Shipped code: AndroidX/Jetpack only; Firebase Messaging only in the Play build.**
- **Project:** `:app`, `:wear`, `:core:model`, `:core:rules`, `:core:crypto`, `:core:store`, `:core:sync`, `:core:designsystem`, `:feature:*`, `:detect`; flavours `play` and `fdroid`.
- **Privacy:** cloud backup and device transfer switched off (`dataExtractionRules`); `IME_FLAG_NO_PERSONALIZED_LEARNING` on all text; screenshot blocking (`FLAG_SECURE`) as a setting; Firebase automatic collection off (FCM's installation id documented, no medical data); reproducible F-Droid builds.
- **Recording and lock screen:** foreground service with an ongoing timer notification (Live Updates on Android 16); Quick Settings tile; lock-screen shortcut; activity shown over the lock screen; Glance widgets; alarm channel that may bypass Do Not Disturb; full-screen alerts; `keepScreenOn`.
- **Wear OS:** Start, phases, Stop, timers, haptics, quick notes, Tiles and complications, heart rate during a recording, detection hidden (foreground health service); Play build only (the Wearable Data Layer needs Play Services).
- **Care Circle and alerts:** NsdManager + TLS on the same Wi-Fi; QR by CameraX (the F-Droid build's decoder decided then); FCM, UnifiedPush (ntfy) for F-Droid; automatic SMS to chosen contacts at Start and/or 5 min (Play SMS declaration; F-Droid without restriction).
- **Tablets and foldables:** window size classes, list-detail and supporting-pane scaffolds, foldable postures, keyboard and mouse, drag and drop, multi-window.
- **Accessibility:** TalkBack, Voice Access, Switch Access; font scale 0.85 to 2.0 and display size.
- **Release:** Play health apps declaration, staged rollout, F-Droid metadata.

---

# Part D: Parity map (summary; the full table is `parity.md`)

| PWA features | Milestone | Apple way |
|---|---|---|
| F-101–F-102, F-201–F-208, F-210–F-213, F-215 recording | N6 (built) | SwiftUI, local notifications, AlarmKit, `isIdleTimerDisabled`, Core Haptics |
| F-1003 start from the Lock Screen | N7 (built) | Live Activity, Control Centre, Lock Screen widget, App Intents |
| F-1005 crash-proof recording | N6 (built) | A write per tap, `recover()` |
| F-209 video | N13 (built) | AVFoundation |
| F-214, F-581–F-585 EEG diary | N12 (built) | |
| F-301–F-315 editor, timeline, body map | N8 (built) | SwiftUI, Canvas, Pencil |
| F-103, F-401–F-404, F-409, F-315 history | N10 (built) | Swift Charts |
| F-104, F-105, F-405, F-501–F-509 medications | N11 (built) | UserNotifications with actions, AlarmKit |
| F-106, F-406, F-551–F-554 wellbeing | N12 (built) | |
| F-108 install banner, F-109 update bar | dropped | The App Store handles installs and updates |
| F-110 backup reminder | N12 (built); automatic backup N15 | Local notification, BackgroundTasks |
| F-801–F-802, F-805 restore and CSV import | N15 (built) | Files app, share sheet, document types |
| F-111, F-601–F-607 people and settings | N12 (built) | System text size and theme first |
| F-701–F-707, F-408 reports and CSV | N14 (built) | PDFKit, `ImageRenderer` |
| F-803–F-804, F-1101–F-1106 Care Circle | N16 (built); N16b (D-32) | Network.framework, Bonjour, QR scan; no hub |
| F-806 persistent storage | not needed | Native storage is persistent |
| F-901–F-906 help, about, languages, offline, a11y, toasts | N12 (built), N20 | Native alerts and banners in place of toasts |
| F-1001–F-1002 encryption, app lock | N5 (built) | Secure Enclave, Keychain, LocalAuthentication |
| F-1004 merge and audit trail | N5 (built) | Vectors |
| F-1006 6.1 importer | removed (D-18) | |
| F-1203 push alerts | N17 (app side built; relay to deploy) | APNs through the relay, Notification Service Extension |
| F-1201, F-1202, F-1204 hub, sync and backups through the hub | dropped (D-26) | Same-Wi-Fi sync (N16), automatic backup (N15) |

# Part E: Extras (summary; the full list is `extras.md`)
Each extra states what it needs and what happens without it (D-20; `extras.md`).
- **iPhone:** X-101 Live Activity and Dynamic Island · X-102 Control Centre control · X-103 Lock Screen widget · X-104 Action Button · X-105 Siri and Shortcuts · X-106 Critical Alerts · X-107 Home Screen widgets · X-108 alerts through Focus · X-109 AlarmKit alarms · X-110 rolling notification schedule · X-111 set-up wizard · X-112 first aid on the Lock Screen (opt-in) · X-113 travel card · X-114 scanning a medication box · X-115 automatic encrypted backup · X-116 hands-free phases by voice · X-117 Assistive Access · X-118 where it happened (opt-in).
- **iPad:** X-201 split view everywhere · X-202 multiple windows and Stage Manager · X-203 keyboard shortcuts and menus · X-204 Pencil on the body map · X-205 drag and drop of reports.
- **Apple Watch:** X-301 recording on the wrist · X-302 complications and Smart Stack · X-303 Double Tap · X-304 Action Button (Ultra) · X-305 cellular standalone · X-306 heart rate during a recording · X-307 Automatic Recording (opt-in, D-30).
- **Health:** X-701 health data views and statistics · X-702 dose reminders with "Taken" from the notification · X-703 real background alerts · X-704 medications read from Health.
- **Android and Wear OS (Phase A):** X-401–X-408, X-501–X-503, X-601–X-604.

# Decisions recorded (one note each in `decisions/`)
D-1 native apps named AuraTrack7, PWA paused · D-2 tools and minimum OS · D-3 monorepo in six folders and spec-with-vectors · D-4 privacy rules (A3) · D-5 hosted-server rule wording and the sealed relay (Cloud Run, europe-north1) · D-6 generic hub (**superseded by D-26**) · D-7 GPL-3.0 + app-store exception + name policy · D-8 Class I self-declared (**pending the classification check, D-26**) · D-9 Play + F-Droid builds (Phase A) · D-10 v7 backup main import (superseded by D-25) · D-11 native ↔ PWA through the hub or file (**superseded by D-26**) · D-12 watches with the phones; detection early, hidden; auto-start from estimated onset · D-13 health data read-only, views + simple statistics · D-14 GitHub Actions only · D-15 parallel platforms (replaced by D-21) · D-16 type fills in ILAE answers (replaced) · D-17 ILAE 2025 and seizure profiles · D-18 break with the past, keep the future · D-19 cluster rule inside one window · D-20 platform-only features state their needs and fallbacks · D-21 iOS first, Android deferred · D-22 first iOS release: Care Circle and Watch in, minimum OS 26, version 7.0.x · D-23 Apple app in its own repository with copied shared files · D-24 answers to the threat-model questions · D-25 native-only specification owned here, no PWA import · D-26 no home hub; the roadmap cleaned of its history; ten native additions · D-27 a Video button on the recording screen; prolonged = the plan's alert minutes; automatic backup passphrase in the Keychain; reports in 9 languages · D-28 the Watch's workout session, the one exception to never writing to Health · D-29 Care Circle sync now, relay on Cloud Run after TestFlight (timing replaced by D-31) · D-30 Automatic Recording on in every build, opt-in · D-31 the relay built now, TypeScript on Node with no packages · D-32 whose data it is, where it lives and who may see it.

# How sessions carry on (multi-session, two machines)
- Every native session starts by reading `docs/AuraTrack7/STATUS.md`, then the current `N<n>.md`.
- STATUS.md says per slice what is done and **which machine** the next step needs. While iOS is first (D-21), the Mac session does the Apple and the shared work; WSL is optional. Each session starts with `git pull` and ends by updating STATUS.md; you commit and push so the other machine sees it.
- Sign-off file per milestone (`N<n>-signoff.md`) maps each item to its tests (Apple now; Android in Phase A).
- The roadmap itself changes only with your approval; changes are logged at the bottom of `ROADMAP.md` with the date.

# Changes to this roadmap
The roadmap changes only with your approval. Each change is logged here with its date.

| Date | Change |
|---|---|
| 2026-11-03 | First version, approved |
| 2026-11-04 | D-17: ILAE 2025 replaces 2017 and seizure profiles replace the type row (N2, N4, N8); built first in the PWA as M8 |
| 2026-11-03 | The move to six folders moved from N1 to N0 (Part A, first), at your request: the PWA runs from the new layout on Vercel before accounts and money are spent |
| 2026-11-06 | D-18 point 4: records from before 7.0.8 (no `dataVersion`) are deleted at load with a notice; every record carries `dataVersion`; profiles over the limit after a sync are all kept and shown, with a note |
| 2026-11-06 | D-18 extended at your request: everything superseded removed in the PWA and the plan (ILAE 2017, the plain-language type, `recoveryMinutes`, the 6.1 importer, legacy optional fields, unused messages); catalogue version 2 edited by hand; medicine forms as codes; bundle id `eu.greymatter.auratrack7` approved |
| 2026-11-06 | Review against the PWA, at your request: A4 and new A9 (D-18 no compatibility before 7.0.8 and forward compatibility; D-19 cluster rule; D-20 platform needs and fallbacks); N2, N3, N5, N6, N8, N10, N11 updated to the PWA after M8 (four phases, seizure length, one-timeline editor, profiles up to 12, seconds, per-time units, History chart); missing F-IDs added to the done-when lists (F-103, F-214, F-584, F-803, F-804, F-1001, F-1002, F-1004, F-1007, F-1204); F-110 in N12; bundle id `eu.greymatter.auratrack7`; new extras X-109, X-110, X-408 |
| 2026-12-15 | N0 slice 6a (throwaway Apple hello app) dropped at your request: `AuraTrack7-Apple` starts as the real project with the N3 structure growing from it |
| 2026-12-24 | **iOS first (D-21), at your request:** Android, Wear OS, F-Droid and the Google accounts deferred to a new Phase A after N24; milestones close on Apple alone (replaces D-15); new build order (N9 Watch after N16–N17; N2 and N3 side by side); N0, N23, N24 done-when lines are Apple-only; `ios-requirements.md` named as the iOS acceptance list (draft); Xcode 27.x |
| 2026-12-26 | **D-25, at your answers to the N2 questions:** the specification and vectors are written and owned in this repository (`docs/spec/`, JSON vectors read by the Swift tests), no TypeScript reference and no Node until the relay; no PWA backup or CSV import (own formats; own CSV import and export stay); sync and hub protocol move from N2 to N16; N2's "done when" no longer includes the TypeScript reference; N5 and N15 lines about PWA backups are superseded (A4 marked) |
| 2026-12-26 | **D-24, at your answers to the threat-model questions:** PWA deprecated, Android skipped for now (the first release is for iPhone, iPad and Watch Care Circles; no route for an Android parent); hub sees sealed data only; the native app refuses data older than 7.0.8 and never deletes on load; the relay is its own public repository `AuraTrack7-Relay`; record content may be logged in debug builds only; Bonjour names never contain names; actions pinned by commit hash; locked-card default unchanged |
| 2026-12-24 | D-22, at your answers: minimum iOS/iPadOS/watchOS 26 (was 18/11); version 7.0.x; Care Circle sync and Watch in the first release; alert fallbacks accepted. D-23: Apple app to move to `AuraTrack7-iOS` with copied shared files |
| 2026-12-26 | **At your request:** no accent colours (F-602 keeps theme, text size and language); while building, the layout audit runs on iPhone 18 Pro and iPhone 17e only (`scripts/audit-matrix.sh --all` for the full matrix, run when a major component is finished and before a release) |
| 2026-12-26 | **At your request:** the design follows Apple's own controls: system glass button styles, one `AccentColor` (slate blue, light #4A6A8A, dark #55799D), no hand-made colours; the contrast audit skips the one Save-label issue the glass triggers. **N4 built:** model, codes, rules and recording engine in Swift against the approved vectors; "replay the TS seeds" and "Kotlin" in N4 dropped (D-25, D-24), replaced by fixed-seed property tests |
| 2026-12-26 | **N5 built, at your request ("go for n5 + execute"):** sealing, recovery kit, backup file and drop box (CryptoKit, all crypto vectors pass), hybrid clock and field-level merge (merge vectors pass), the sealed record store with change log and tombstones, the encrypted backup service, the app lock (device passcode or biometrics, no separate PIN, K1), app-switcher cover and keyboard refusal. N5's lines about a PIN and PWA-compatible backups stay superseded (K1, D-25) |
| 2026-12-28 | **At your request ("add it as a slice for n12"):** N12 starts with the dose check: the medicine form asks before saving a dose above a broad limit per unit, or more than 3 times or under a third of the previous dose at that time. A question, never a block; no per-medicine maximums (that would be dosing advice). Follow-up from N11's known risk |
| 2026-12-28 | **At your request:** the dose check's wording, approved: "Check the Dose at 08:00", what was entered and what it was until now, and buttons that name their action ("Correct the Dose", the default; "Save 6000 mg") |
| 2026-12-28 | **At your request:** the dose check's save button is "Save as Entered", never the dose itself ("Save 6000 mg" would read as the app suggesting that dose) |
| 2026-12-28 | **At your answers to the N12 review questions:** (1) a dose log stores its day (`scheduledDay`); a tick more than 12 hours from the slot asks first; a dose taken that early gets the new status `early` ("Taken Early"); spec and cases in `docs/spec/` (D-25), `proposed`. (2) The caregiver's name, phone and "also the emergency contact" move to the person's page in People, one caregiver per person; Settings → Caregiver goes. (3) **New slice 12.9, the set-up wizard** (an iOS extra): on first launch, and again from Settings → Set Up Again ("Change [name]'s set-up" overwrites only details and settings, never a record; "Add a new person"); steps: welcome, person, who records and caregiver, emergency plan, what to use, alerts, backup reminder, app lock. (4) History's From and To filter by date and time, spec change `proposed`. (5) The system compact date picker is not counted for the 44-point rule. (6) **The screen strings are translated into the 9 languages as their own step before beta**, reusing the shared i18n texts, marked for review by a native speaker. (7) UI tests and audits run only with your permission, after fixes are batched |
| 2026-12-28 | **At your answers to the terminology review (17 decisions, `glossary.md`):** one term per meaning on screen (Back to Usual Self; Cancel This Recording / Cancelled; Entered Later and Log a Past Seizure; Medication(s); Type Not Set and Needs Details; Unknown; Care Team and your doctor; Add Between-Seizure Note; The Person; Haptics; Restart Medication; Caregiver), stored codes unchanged; British English the base, US English later as its own localisation; a unit test keeps retired terms off the screen. **New slice N12.13:** the emergency plan's content (rescue medication and when, when to call an ambulance, emergency number, contacts) on the emergency screen, planned with you first. **N9 part 1** (standalone Watch recording sent to the phone) moved to right after N12; the rest of N9 stays after N16–N17. **Before beta:** a regulatory classification check (MDR Rule 11) in N22, a clinical review and caregiver testing in N23. Settings keeps its icon tiles |
| 2026-12-28 | **D-26, at your answers after the milestone review:** (1) **no home hub**: sync when devices meet on the same Wi-Fi or by QR code or file, alerts through each device's alarms and the sealed relay (D-6, D-11 superseded; F-1201, F-1202, F-1204 and Local Push Connectivity dropped). (2) **The roadmap cleaned of its history**: built milestones point to their sign-offs; PWA leftovers out (N15's PWA restore and guide, N27, the PWA track, A8's parity rule); TypeScript, old spec paths, Kotlin, PIN and three-platform lines corrected; all Android, Wear OS and F-Droid text moved into Phase A whole; Class I pending the classification check. (3) **Ten native additions**: automatic encrypted backup (N15), opt-in first aid on the Lock Screen (N12.13), hands-free phases by voice (N9 part 1), Assistive Access (key now, N20), medications from Health (N18), scanning a box (N11b), the travel card (N12.14), questions for the doctor (N14), medication supply (N11b), where it happened, opt-in, in the alert and on the seizure (N17). New order: N12.13–N12.14, N11b, N9 part 1, then N13 |
| 2026-12-28 | **D-27, at your answers when approving N13–N15 as one run:** (1) a Video button on the recording screen, the one exception to "no extra buttons" (CLAUDE.md's clinical rules line updated); (2) prolonged in reports = the person's plan alert minutes, stated in every report; (3) the automatic backup passphrase in this iPhone's Keychain only, never synced; (4) reports in 9 languages now, from the shared i18n package |
| 2026-12-28 | **N12.15 approved, at your answers ("go + execute"):** trips on the travel card before N16: several trips per person with country, dates and language; the translation made and kept before leaving; one reminder 3 days before; a Home card and the local number on the emergency screen during a trip; emergency numbers for every country, `proposed` until checked; no printable card. Long UI test runs not part of this run |
| 2026-12-29 | **At your answers when N16, N17 and the rest of N9 started as one run:** the relay stays on Cloud Run (Domeneshop's plan cannot run it); its code and deployment come **after a TestFlight test with users**, the app side of N17 is built now and stays off without a relay address (D-29); **D-28:** a workout session on the Watch during recordings and monitoring, the one exception to "never write to Health" (no workout saved; watchOS saves energy samples) |
| 2026-12-30 | **At your approval after the design pass:** (1) **Stories first**: every milestone plan gets a "Stories" section (5 to 10 everyday and awkward real-life cases, written before code, each one a UI test; clinical content flagged for the adviser; compared with hospital forms or good apps, not only the PWA). (2) **N12d** (`N12d.md`): the wellbeing check-in and the EEG diary rebuilt (decisions D1 to D11 open, adviser review of D2, D3, D7). (3) **A full stories review of the whole app** (`stories-review.md`), scheduled after N12d and before TestFlight. |
| 2026-12-30 | **At your answers to N12d D1–D11:** (1) **until the public release, earlier records are not considered and breaking changes are approved** (D-18's compatibility rules apply from the public release); (2) feelings, factors (with PMS; Recreational Drugs an extra) and the EEG list as in `N12d.md`; (3) "Track Menstrual Cycle?" asked per person in the set-up wizard, never sex or gender; (4) HealthKit read (State of Mind, Cycle Tracking) brought forward from N18 into N12d; (5) quick EEG entries on the Watch in N12d. |

| 2026-12-30 | **At your answers (N8c, "go"):** 3D body map from MakeHuman (CC0), two figures picked as pictures, finer parts with the side from the tap, the symptom deciding what is asked, where it started and how it spread (symptom per step optional), the usual pattern on profiles, heat map in History and a body page in R-1; the flat drawing removed; model pipeline in Swift and Model I/O (no Blender); X-120; N8c next |
| 2026-12-31 | **D-30, at your request:** the Watch's movement feature is switched on in every build as **Automatic Recording**, opt-in and off by default, with a "not a medical device" notice; never called detection on screen. A6's "hidden in released apps until regulatory approval" is replaced; your regulatory adviser to confirm the wording before the App Store release. |
| 2026-12-31 | **D-31, at your request:** the relay's code is written now (D-29 had it after TestFlight), in TypeScript on Node with no packages, in `../AuraTrack7-Relay`; deploying it stays with you. |
| 2026-12-31 | **D-32, at your answers in the data-sharing review:** every record belongs to one person with one keeper; carer devices see only what the keeper grants, per category, nothing pre-ticked (`docs/spec/sharing.md`); alerts through the relay, data only between devices near each other (same Wi-Fi, QR, file), no Bluetooth of our own; a watch sends only to its own iPhone, as the keeper chose, and measures only its wearer; a Family Setup watch exports by hand; videos go to the person's home devices and to carers with a separate Videos grant. **New order after N17:** part 0 (the watch's wearer and send choice, N9) → **N16b** (grants, filtered sync, video transfer, a person on every record) → the Family Setup watch → N18. |
| 2026-12-31 | **At your request ("fix all roadmap status and docs"):** the order table, the built list and the milestone sections brought to the built state (everything up to N17 built; relay code written, not deployed); A5, A6, B1, B3, Part D, Part E, N25 and the decisions list updated for D-28 to D-32; Part 0, N16b and the Family Setup watch added before N18. Also `extras.md`, `parity.md`, `ios-requirements.md`, the threat model and `STATUS.md`. |
| 2026-12-31 | **D-33, at your approval after the Care Circle discussion ("approve it for build"):** a Care Circle of devices and people; everyone has seizures, is a caregiver, or both; only a link gives access and it gives everything; "Can [name] consent?" decides who decides (the patient, or every linked caregiver); switching an adult counts at once with Undo; Simple and Advanced recording per device (`docs/spec/care-circle.md`). **New milestone N16c** after N16b, replacing N16b's keepers, grants and categories (`N16c.md`). |
| 2027-01-01 | **At your request after the stability concerns:** the full iPad experience next (**N19**, plan `N19.md`), then a full test round (**N19b**: every test and audit on iPhone, iPad and Watch, stories walked with screenshots, warnings as errors in the packages, a crash and data-loss review, your device checklist); **N18 health data deferred**; the Family Setup watch after N19b; the order table brought to the built state (Part 0, N16b, N16c built). |
| 2027-01-02 | **D-35, at your answers in the N18 discussion:** always a Care Circle, even for one person; **one Care Circle page** for all admin data, set in one place only (the People screen, Who Uses This Device?, "Myself / Someone I care for", Who Wears This Watch? and the Health switch in Settings removed); every device belongs to a person with seizures (own device) or to Caregivers; a watch belongs to its iPhone's owner; Caregiver devices never read Health but linked Caregivers see heart rate kept by the patient's own watch; Start for [name] on a Caregiver's watch; Recorded Twice with Combine offered, never automatic; overlapping records of one person count once in the cluster rule (D-19 clarified); plan contacts picked from the Care Circle; **N18 dropped**. **New milestone N16d** (`N16d.md`) now, with the Family Setup watch inside it; then the rest of N19b on the final screens. |
| 2027-01-02 | **N16d approved for build** ("approved for full onehot build. go"), all stages in one run; plan contacts stay open to anyone (chosen from Contacts), with Choose From Care Circle added and a "No app: no automatic alerts" note for people without the app. |

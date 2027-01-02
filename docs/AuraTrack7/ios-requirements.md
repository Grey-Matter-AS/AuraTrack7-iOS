# AuraTrack7 for iPhone, iPad and Apple Watch: features and requirements

**Status: decisions taken 2026-12-24 (D-22, D-23); the list itself is for your review.** Written from the roadmap (`ROADMAP.md`), the parity list (`parity.md`), the extras (`extras.md`), decisions D-1 to D-23, the PWA's feature checklist (`docs/plan/feature-checklist.md`), its report inventory, the locked-start design and the PWA's data model and settings (`AuraTrack7-Shared/packages/model`). Nothing here changes a settled rule.

**What this is.** The complete list of what the iOS app (iPhone, iPad, with the Apple Watch app) must do and must be. It is the acceptance list for the Apple side: a requirement is done when its test passes (ROADMAP A8). The Android app has its own list; both follow `parity.md`.

**Where it lives.** With the plan; it moves to `AuraTrack7-iOS` with the app (D-23, proposed).

## How to read it

**Priority**
| Tag | Meaning |
|---|---|
| **P0 (MVP)** | Feature parity with the web app (the PWA at 7.0.8) plus the safety and security minimums the app cannot ship without. The MVP is done when every P0 row passes. |
| **P1** | Additions that are already in the roadmap and planned before the first store release (watch app, lock-screen entry points, widgets, real background alerts, Care Circle alerts through the relay, and so on). |
| **P2** | After the first release, or opt-in and still to be clinically validated (Automatic Recording, D-30), or optional depth (health data, iPad depth, FHIR). |

**Columns:** ID · requirement · priority · milestone (`N<n>`, from `ROADMAP.md` Part C) · how it is verified. IDs `F-…` and `X-…` are the PWA's and the extras' IDs; `IOS-…` IDs are new in this file. "Vectors" means the shared test vectors from N2 must pass byte for byte.

**MVP and first release.** **MVP = every P0 row in sections 1 to 20:** every PWA feature that is not dropped, Care Circle sync included (D-22). **The first App Store release = P0 + P1 (the Watch app included) + the release rows of section 21.**

**Out of scope here:** the Android extras X-401 to X-408, X-501 to X-503 and the Wear OS extras X-601 to X-604 belong to the Android list. Every other F- and X- ID in `parity.md` and `extras.md` is covered below.

**Not carried over** (so nobody builds them): install banner F-108 and update bar F-109 (the App Store does both), persistent-storage request F-806 (native storage is persistent), the 6.1 importer F-1006 and every 6.x data shape (D-18), ILAE 2017 and the plain-language seizure type (D-17, D-18), a phone or tablet acting as the Care Circle hub, HelsaMi and Helsenorge integration.

---

## 1. Product and platform

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| IOS-P-01 | One app, **AuraTrack7**, for iPhone and iPad (universal); display name AuraTrack7 everywhere. An Apple Watch app ships in the first release (P1, section 16). | P0 | N3 | Build settings, listing |
| IOS-P-02 | Bundle ids: app `eu.greymatter.auratrack7`; Watch `…auratrack7.watchkitapp`; widgets, Live Activities and controls `…auratrack7.widgets`; notification service `…auratrack7.notificationservice`; push provider `…auratrack7.pushprovider`; app group `group.eu.greymatter.auratrack7`. Never changed after the first upload. | P0 | N3 | Project settings check |
| IOS-P-03 | Minimum OS: iOS, iPadOS and watchOS **26** (D-22). iPhone 15 and newer must be supported and are tested first; older devices that run iOS 26 can also install. Newer features switch on with availability checks. | P0 | N3 | Build; audits on iOS 26 and current (needs the iOS 26 runtime or a device) |
| IOS-P-04 | Built with the newest stable Xcode, Swift 6 language mode, strict concurrency complete, warnings as errors. | P0 | N0 | Done in the skeleton |
| IOS-P-05 | SwiftUI, Observation (`@Observable`), SF Symbols, Human Interface Guidelines; Apple's recommended patterns (feature modules as local Swift packages, value types, `async/await`, actors). Features are copied from the PWA; its look is not. | P0 | N3 | Review, lint rule: screens use platform components and `AuraKit` only |
| IOS-P-06 | Local Swift packages: `AuraModel`, `AuraRules`, `AuraCrypto`, `AuraStore`, `AuraSync`, `AuraKit` (UI), `AuraReports`, `AuraDetect`. | P0 | N3+ | Package tests |
| IOS-P-07 | **No third-party code** in the shipped app. Only Apple frameworks. | P0 | all | Dependency check in CI; SBOM per release (N21) |
| IOS-P-08 | Licence GPL-3.0-or-later with the app-store exception and the name policy (D-7). | P0 | N1 | Files present |
| IOS-P-09 | Runs fully **offline**. Nothing needs a network except optional Care Circle sync and the relay (F-904). | P0 | all | UI test in airplane mode |
| IOS-P-10 | Version **7.0.x**, continuing the PWA's numbering (D-22); three parts, always. Build number counts up automatically. | P0 | N0 | Project settings |

## 2. Clinical rules (settled; never change without asking)

| ID | Rule | Pri | N | Verified by |
|---|---|---|---|---|
| IOS-C-01 | **Emergency alert** after 5 minutes (a setting), counted from Start, aura included (D-18/7.0.8). | P0 | N4, N6 | Rule vectors; recording test |
| IOS-C-02 | **Warning one minute before** the alert (4:00 at the default). | P0 | N6 | Test with a fake clock |
| IOS-C-03 | **12-minute auto-stop.** Everything stops; no recovery timer afterwards. The seizure end is stored as **unknown**, never 12:00; the record says it was stopped by the timer. Shown as "12:00+" everywhere. Neutral wording ("the timer stopped itself"). | P0 | N6 | Vectors; UI test |
| IOS-C-04 | **Cluster:** at least 3 seizures (a setting) inside one 8-minute window (a setting), counted by start time, edges included; the count is the largest such window holding the seizure (D-19). Used on Home, History, detail, reports and the warning at Start. | P0 | N4 | Vectors from the TS reference |
| IOS-C-05 | **No extra buttons on the recording screen.** Extra ways to *start* a recording are allowed. | P0 | N6 | UI test counts the controls |
| IOS-C-06 | **Seizure length** = start (aura included) to the end of the seizure; recovery never counts. Alert, "long" badge, History, cards, EEG links and every report use it. | P0 | N4 | Vectors |
| IOS-C-07 | **Four phases** for times and symptoms: `prodrome` (warning signs, not part of the seizure), `aura`, `seizure`, `recovery`. Nothing else is read. | P0 | N4 | Vectors |
| IOS-C-08 | **Times:** every seizure time to the second (HH:MM:SS); medicines and the rest to the minute. Durations typed as one HH:MM:SS box filled from the right. Stored as UTC instants plus the time zone at recording; calendar days always use local-date helpers. | P0 | N4 | Vectors; DST and travel tests |
| IOS-C-09 | **Doses:** one dose and one unit per scheduled time; "when needed" has a single dose; a daily total per medicine. | P0 | N11 | Vectors |
| IOS-C-10 | **Classification:** ILAE 2025 only, with the person's seizure profiles (D-17). | P0 | N8 | Vectors |
| IOS-C-11 | **Safety never depends on an extra** (D-20): the alert, the warning and the 12-minute stop work on the minimum OS with no entitlement and no special permission. When a permission the alert relies on is missing (notifications, Time Sensitive, Critical Alerts, Live Activities), the app says so plainly in Set-up and on the recording settings screen, with a way to fix it. | P0 | N6 | UI tests with each permission denied |
| IOS-C-12 | **Automatic Recording** (opt-in, off by default, D-30; stored start source `detected`): a recording starts counted from the **estimated onset**, marked "detected" and "approximate". | P2 | N9, N25 | Replay bench |
| IOS-C-13 | **Wording** is careful and neutral. Never "detects", "predicts", "prevents" or "life-saving" in listings or the app. | P0 | all | Wording check in review; i18n lint |

## 3. Data, storage and security

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| IOS-D-01 | **Records:** Care Circle, device, patient, seizure, interictal ("between seizures") event, symptom set, seizure profile, medication, medication change, dose log, wellbeing entry, EEG session, EEG activity, setting, custom code, change-log entry, tombstone. Every record has `id`, `careCircleId`, `patientId`, `deviceId`, `dataVersion` (2). | P0 | N2, N4 | Vectors; schema tests |
| IOS-D-02 | **One shape per record**: every field present (null or empty when not given). | P0 | N4 | Schema tests |
| IOS-D-03 | **Codes, not English text** in stored data; labels from the shared i18n (en, nb, nn, da, sv, fi, de, fr, es). Medicine forms are codes. Catalogue version 2 (symptoms by group, body regions with sub-regions and parts, triggers, after-seizure findings by group, moods, wellbeing factors, EEG activities, medicine forms). The person's own items are codes in a per-care-circle custom catalogue. | P0 | N2, N4 | Catalogue vectors |
| IOS-D-04 | **Forward compatibility** (F-1007, D-18): a record of an unknown type, or with a value this version does not know, is kept, synced, backed up and counted on Home ("Records this device cannot show yet"); never dropped. | P0 | N5 | Vectors; UI test |
| IOS-D-05 | **No compatibility before 7.0.8:** data without `dataVersion` (before 7.0.8) is refused with a clear message before anything is written; the native app never deletes records on load (D-24). Nothing is hidden without a notice. | P0 | N5 | Vectors |
| IOS-D-06 | **Storage:** SwiftData with file protection `.complete`; only non-sensitive fields indexed (timestamps, record type). | P0 | N5 | Storage test; file-protection check |
| IOS-D-07 | **Encryption at rest (F-1001):** every record sealed with AES-GCM (CryptoKit) with associated data, under a device key held in the Secure Enclave / Keychain (`ThisDeviceOnly`). | P0 | N5 | Crypto vectors |
| IOS-D-08 | **Field-level merge and audit trail (F-1004):** hybrid logical clock per field; append-only change log (who, when, which fields); tombstones for deletions; merge rule per record type (dose logs: taken beats assumed beats missed; medication changes and audit trail only added; seizure details newest-edit-wins per field). | P0 | N5 | Merge vectors; property tests with the TS seeds |
| IOS-D-09 | **Decrypted working set in memory;** crypto, sync, PDF and report building and import run off the main thread (actors / background tasks). The interface never stalls. | P0 | N5 | Performance test |
| IOS-D-10 | **Crash-proof recording (F-1005, F-212):** the seizure is written the moment Start is tapped, status `in_progress`; every tap is one write; Start reacts in under 100 ms; a failed write keeps recording in memory with a visible warning and retries. | P0 | N6 | Kill-and-relaunch UI test; timing test |
| IOS-D-11 | **One recording at a time per device.** | P0 | N6 | Test |
| IOS-D-12 | **Medical data integrity first:** never lose or silently change a record. Deleting a seizure needs confirmation and writes a tombstone. | P0 | all | Review; tests |

### App lock and privacy (ROADMAP A3, D-4)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| IOS-S-01 | **App lock (F-1002):** PIN, plus Face ID / Touch ID (LocalAuthentication). Lock after a set time away (default 60 s, 0 locks at once), never during a recording. Biometric failure falls back to the PIN; the OS limits attempts. | P0 | N5 | UI tests |
| IOS-S-02 | **App-switcher snapshot covered**; third-party keyboards refused; secure text fields where needed. | P0 | N5 | UI test; review |
| IOS-S-03 | **Keys `ThisDeviceOnly`**; backups of the app's storage hold only unreadable data; moving to a new phone goes through the Care Circle or the backup file. | P0 | N5 | Review |
| IOS-S-04 | **No analytics, crash SDKs, ads, tracking or third-party scripts.** Privacy manifest (`PrivacyInfo.xcprivacy`) declares nothing collected; App Privacy label "Data Not Collected" (checked word for word against Apple's rules on end-to-end encrypted data). | P0 | N24 | Manifest check |
| IOS-S-05 | **No Siri, Spotlight or suggestion donations with content.** Lock-screen and watch-face surfaces show neutral text; no names by default. | P0 | N7 | Review |
| IOS-S-06 | **No records on any hosted server.** The only hosted part is the sealed push relay, opt-in at Care Circle setup. | P0 | N16, N17 | Design review |
| IOS-S-07 | **Health data read only** (HealthKit); never written. | P1 | N18 | Test that writes are impossible |
| IOS-S-08 | **Privacy of text input:** free-text notes use the standard text editor; no personalised learning data leaves the device. | P0 | N8 | Review |
| IOS-S-09 | Threat model checked before release; SBOM; independent review if possible (N21). | P0 | N21 | Written sign-off |

## 4. Home (F-100)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-101 | Three round buttons on one line: **Start timer**, **Log past seizure**, **Log symptoms between seizures**; labels never split; the seizure is written at Start. | P0 | N6 | UI test; layout audit |
| F-102 | **Log past seizure:** when (to the second), warning signs before (HH:MM:SS), aura, seizure length (required), recovery (all HH:MM:SS); shown as a sheet; saved as "entered later". | P0 | N6 | UI test |
| F-103 | **Recent seizures:** the last 5 with name (profile or ILAE 2025 type), date, time, length, badges (edited, manual, video, EEG, untagged, danger flags, recorded while locked, cancelled), View/Edit, Delete (swipe actions). | P0 | N10 | UI test |
| F-104 | **Dose panel:** today's scheduled doses by time slot; tap to mark taken, then Save; status taken, late, missed or assumed. | P0 | N11 | UI test |
| F-105 | **Extra dose** (unscheduled or rescue). | P0 | N11 | UI test |
| F-106 | **Wellbeing check-in card** with today's status, only while the wellbeing module is on. | P0 | N12 | UI test |
| F-107 | **EEG controls:** start or end a session, start or stop an activity, elapsed time, a link to the diary, only while the EEG diary is on. | P0 | N12 | UI test |
| F-110 | **Backup reminder** after the chosen interval: back up now, snooze, turn off; also a local notification. | P0 | N12 | UI test |
| F-111 | **Patient switcher and colour** when there is more than one patient. | P0 | N12 | UI test |
| IOS-H-01 | **Cards that must appear:** "Records this device cannot show yet" (count); "Add details" for a recording made while locked; "Delete it, or keep it?" for a cancelled locked recording; the notice for records deleted at load (D-18); the lost-recording question (below). | P0 | N6, N12 | UI tests |
| IOS-H-02 | **Set-up status** card listing every permission the alert relies on and what is missing. | P0 | N6 | UI tests |
| IOS-H-03 | **Cluster warning at Start:** if the last 3 seizures fall inside the window, the recording screen warns at once (setting, on by default). | P0 | N6 | Vectors; UI test |
| IOS-H-04 | **"Recording for: <patient>"** shown when there is more than one patient (F-213). | P0 | N6 | UI test |

## 5. Recording (F-200)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-201 | Large total elapsed timer in the chosen duration format, monospaced digits; computed from timestamps (`now − start`), never from counting ticks; correct after backgrounding. | P0 | N6 | Fake-clock test |
| F-202 | **Carer mode:** phase tiles End aura, End seizure; recovery runs on; phase timers at the top; Back to normal. | P0 | N6 | Reducer vectors; UI test |
| F-203 | End seizure before End aura records aura = 0; a repeated End aura does nothing; an event id already applied is ignored. | P0 | N6 | Vectors |
| F-204 | **Self mode:** a simpler screen with one Stop button and no phase tiles. | P0 | N6 | UI test |
| F-205 | **Emergency alert:** full-screen red view at the alert time, counted from Start, aura included; wording differs for carer and self; shows rescue medication, neurologist and emergency contact; dismissable. What it shows while locked is a setting (`lockedAlertContent`: nothing / rescue / rescue and contacts; default rescue and contacts). | P0 | N6, N7 | UI test; alert tests per permission state |
| F-206 | **Warning** one minute before the alert (banner + scheduled notification). | P0 | N6 | Test |
| F-207 | **12-minute auto-stop**, scheduled at Start so it happens even if the app was closed; the app handles a recording found later with more than 12 minutes since Start the same way. | P0 | N6 | Relaunch test |
| F-208 | **Quick notes:** up to 8 labels (24 characters each, the person's own words), timestamped ("[T+35s] FELL"); kept after auto-stop. | P0 | N6 | UI test |
| F-209 | **Video:** optional, front or back camera, overlay with start time and elapsed time, linked to the seizure, stays on the recording device (the record notes which device), file protection, never in backups or iCloud. Also during a locked recording only if `lockedVideo` is on (default off). | P0 | N13 | Storage and deletion tests |
| F-210 | **Screen stays on** while recording (`isIdleTimerDisabled`), setting `wakeLock` (default on). | P0 | N6 | Test |
| F-211 | **Haptics** on taps (setting `recordingHaptics`, default on). | P0 | N6 | Test |
| F-212 | **Crash recovery:** start time, phase taps, notes and patient restored after a close or crash. A recording lost because the app closed asks "Is it still happening, or did it end?"; if it ended, "when?" (default: the last tap, marked "entered later"). | P0 | N6 | Kill test |
| F-214 | Starting a seizure **stops a running EEG activity**; the seizure is referenced in the EEG diary. | P0 | N12 | Store rule test |
| F-215 | **Optional symptom strip** (setting, off by default): the usual symptoms for this patient and profile, one tap adds a symptom timed into the running phase. No other new buttons. | P0 | N6 | UI test |
| IOS-R-01 | After a 12-minute stop, opening the record asks **when the seizure ended**: a time, "I don't know", or "It was still going when emergency services arrived". | P0 | N6, N8 | UI test |
| IOS-R-02 | **Alert sound** optional (`alertSound`, default off), with a note that the silent switch can mute it. | P0 | N6 | Test |
| IOS-R-03 | **Cancel** keeps the recording and flags it; the person is asked later to delete or keep. Nothing is lost silently. | P0 | N6 | Test |
| IOS-R-04 | Auto-lock is suspended while a recording runs. | P0 | N6 | Test |
| IOS-R-05 | **Local notifications scheduled at Start** for the warning, the alert and the 12-minute stop (time-sensitive; Critical when granted), cancelled when the recording stops; they fire with the app closed. The 64-pending-notification limit is respected: recording alerts always take priority, the rest are a rolling schedule refilled on opening and in background refresh (X-110). | P0 | N6 | Test with 64+ pending items |
| IOS-R-06 | Recording engine is a pure reducer (`reduce(state, event)`, `derive(state, now)`) matching the TS reference; replaying the log equals the live result; times never go backwards. | P0 | N4, N6 | Recording vectors; property tests |

### Start from the lock screen (F-1003)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| IOS-L-01 | **The app's own lock screen has a Start button** (`lockedStart`, default on; off removes it). Recording never waits for the lock. | P0 | N5, N6 | UI test |
| IOS-L-02 | While locked, events are **appended only** (write-only buffer sealed to a public key; one-time key per entry); the locked app can read, edit or delete nothing; the recording id, times, note text and patient id are inside the ciphertext. | P0 | N5 | Dropbox vectors |
| IOS-L-03 | A plaintext **recovery marker** (recording id and phase timestamps), the alert card, the last patient's random id and the seizure start times (for the cluster warning) are the only clear items; the name is hidden by default (`lockedShowName`). | P0 | N5 | Review; test |
| IOS-L-04 | **Merge at every unlock:** read in order, decrypt, check against a strict schema (unknown kinds quarantined, not dropped), replay with the same engine, create the seizure flagged "recorded while locked"; delete entries only after the store confirms; a crash mid-way is safe; a bad entry is kept with the reason and counted once; a seizure the user deleted is not brought back. | P0 | N5 | Dropbox vectors incl. tamper and replay |
| IOS-L-05 | After a locked recording ends, the lock screen shows times only; details appear after unlock. | P0 | N6 | UI test |

## 6. Seizure editor and logging (F-300)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-312 | **Three tabs:** Classification, Timeline, Notes; a Review before saving; Save from any tab. | P0 | N8 | UI test |
| F-301 | **Seizure profiles** (up to 12 per patient; the first 3 in a row, the rest under "More"; more than 12 only after a sync: all kept and shown with a note); **"Something different"** opens the questions; **"Keep these answers as a profile"** after saving; a **Profiles** screen to add, rename, reorder, remove. A seizure keeps a **snapshot** of the profile (id and name as they were); editing a profile never changes past seizures. | P0 | N8 | Vectors; UI test |
| IOS-E-01 | **ILAE 2025 questions** (basic version): where it started (focal, generalized, not known); for focal or not known: recall, responsiveness, became bilateral tonic-clonic, observable signs (each yes / no / not sure); for generalized: which kind (absence and its types, tonic-clonic and its types, myoclonic, clonic, negative myoclonus, epileptic spasms, tonic, atonic, myoclonic-atonic). Consciousness rules and naming per D-17; nothing answered shows "not classified". | P0 | N4, N8 | Vectors (`ilae2025`) |
| IOS-E-02 | A seizure that is focal, preserved, with no observable manifestations is shown like the old "aura only": no seizure-phase section. | P0 | N8 | Vectors |
| F-302 | **Symptoms:** "+ Add symptom" in each phase band opens a sheet (usual, search in any language, browse by group, own symptoms, add your own); symptom cards with up/down and a "⋯" sheet (place on the body in labelled steps, move to phase, remove). | P0 | N8 | UI test |
| F-303 | **Own symptoms and details**, remembered ("added by you"). | P0 | N8 | Test |
| F-304 | **Saved symptom sets:** "Fill the timeline from a saved set" above, "Save these symptoms as a set" below; managed in Settings. | P0 | N8 | Test |
| F-305 | **Order and delays:** delay cards between symptoms (not known, same time, a few seconds, ~10 s, ~30 s, ~1 min, other time HH:MM:SS saved as approximate; live-tapped gaps exact); precision stored as exact, approximate or unknown. | P0 | N8 | Vectors |
| F-306 | **Times** in their phase sections, HH:MM:SS, with their source (timed, edited, entered later); after a 12-minute stop "when did it end?". | P0 | N8 | UI test |
| F-307 | **After-seizure findings** in groups, with body areas for movement and sensation findings, custom findings, "back to normal after", "not back yet". | P0 | N8 | UI test |
| F-308 | **Triggers**, linked to wellbeing factors only while that module is on. | P0 | N8 | Test |
| F-309 | **Clinical notes** (free text). | P0 | N8 | Test |
| F-310 | **Save, Save timing only** (details later), **Cancel & discard** for a new seizure, Cancel changes for an edit; "leave without saving?"; only changed fields are saved. | P0 | N8 | UI test |
| F-311 | **Edit history:** which fields changed and when; an edit returns to where it started. | P0 | N8 | Test |
| F-313 | **Between-seizures log:** quick entry from Home (symptom, time, body area, note); shown on the History timeline and in reports. | P0 | N8 | UI test |
| F-314 | **Vertical seizure timeline:** phase-coloured line with a node and connector per band and card; warning signs drawn above Start and never the first sign; ★ on the first symptom of the seizure; moments holding several symptoms share one leader line; "~" for approximate; layout by space (line left on phone; boxes alternate sides on iPad and in the PDF); a list view for VoiceOver. One component used in the editor, review, detail and PDF. | P0 | N8 | Layout audit at the largest text size |
| IOS-E-03 | **Body map:** tappable front, back, head close-up, left/right marked; several areas at once; "whole body", "both sides", "started one side then spread" one tap each; Apple Pencil on iPad is X-204 (P1). Accessible alternative (list) for VoiceOver. | P0 | N8 | UI test; audit |
| IOS-E-04 | Same editor for logging a past seizure and for edits; every edit lands in the audit trail. | P0 | N8 | Test |
| IOS-E-05 | Discard flagged recordings: a cancelled or lost recording is shown, never silently removed. | P0 | N8 | Test |

## 7. History (F-400)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-401 | **Seizure list**, paginated (page size setting 5 to 100, default 20), filters by profile or ILAE 2025 type, date range and "needs details", Clear; the filters are kept when coming back. | P0 | N10 | UI test |
| F-402 | **Trend chart** (Swift Charts): a bar per day, week or month with its count; long seizures marked; average line and upper limit (average + 3√average); medicine-change markers; tap a bar for its numbers; **table view** for accessibility; − + ◀ ▶ Today and a From–To period. | P0 | N10 | Chart data vectors; UI test |
| F-403 | **Event detail:** named by profile or ILAE 2025 type; times to the second; phases and symptoms with the timeline; findings with areas and recovery time; triggers; notes; video; EEG badge; rescue medicine as time since start; danger flags (long seizure, cluster per D-19); edit history; Edit. | P0 | N10 | UI test |
| F-404 | **Delete with confirmation** (tombstone; also removes the linked EEG note). | P0 | N10 | UI test |
| F-405 | **Dose history grid** by day and slot, editable (taken, missed, time) with an audit marker. | P0 | N11 | UI test |
| F-406 | **Wellbeing tab:** entries, filters, correlation overview with seizures; only while the module is on. | P0 | N12 | UI test |
| F-407 | **EEG diary tab:** sessions, activities, seizure references, edit and delete. | P0 | N12 | UI test |
| F-408 | **Export tab:** report actions and a link to Backup. | P0 | N14 | UI test |
| F-409 | Tabs hidden when a feature is off and has no data. | P0 | N10 | Test |
| F-315 | **History timeline** over days and weeks: seizures (sized by duration), between-seizures entries, medicine changes and missed doses; same-day seizures share one circle with the count; neighbours step down a lane; tap anything to open it. | P0 | N10 | UI test |
| X-201 | iPad: list and detail side by side (`NavigationSplitView`). | P0 | N10 | Audit on iPad sizes |

## 8. Medications (F-500)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-501 | **Add medication:** name; active ingredient picker (about 30 built in plus your own, capitalised); form (code); frequency OD, BD, TDS, QDS, PRN; times; weekdays; **one dose and unit per scheduled time**; "when needed" a single dose; a **daily total table**; rescue flag; show on the emergency screen; reminders. | P0 | N11 | Vectors; UI test |
| F-502 | **Change confirm sheet:** effective date and dose time, optional note; types started, changed, stopped, correction. | P0 | N11 | UI test |
| F-503 | **Name locked** after confirmation; renaming asks why (typo, brand, different medicine → replace). | P0 | N11 | UI test |
| F-504 | **Stop instead of delete;** delete only for mistakes (tombstone). | P0 | N11 | UI test |
| F-505 | **Change history** view; changes also in reports and exports. | P0 | N11, N14 | UI test |
| F-506 | **Tracking start date.** | P0 | N11 | Test |
| F-507 | **Assume doses taken:** unlogged doses become "assumed" after 90 minutes, backfilled up to 31 days since it was turned on. | P0 | N11 | Vectors |
| F-508 | **Missed doses** recorded automatically. | P0 | N11 | Vectors |
| F-509 | **Dose reminders** for every patient as **scheduled local notifications** (with the app closed), with actions **Taken** and **Snooze** (opening the app only when needed); permission status shown; rolling schedule within the 64-notification limit (X-110, X-702). | P0 | N11 | Notification tests |
| IOS-M-01 | Reminder text is neutral (no medicine name on the lock screen unless the person chooses). | P0 | N11 | Review |

## 9. Wellbeing and EEG diary (optional modules)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-551 | **Check-in:** mood (12 options), intensity, factors, notes, time. | P0 | N12 | UI test |
| F-552 | **Factor definitions:** editable (yes/no, scale of four, or number with unit; help text), add, remove, reset; default ten factors. | P0 | N12 | UI test |
| F-553 | **Daily reminder** at a chosen time (default 20:00), skipped once today's entry exists; a local notification. | P0 | N12 | Test |
| F-554 | Module **on or off** (off by default); tab hidden if off and empty. | P0 | N12 | Test |
| F-581 | **EEG sessions:** start, planned duration (preset or custom), title, notes, end. | P0 | N12 | UI test |
| F-582 | **Activities:** label from a list or custom, mood, notes, start and stop, edit. | P0 | N12 | UI test |
| F-583 | **Seizure references** added automatically. | P0 | N12 | Test |
| F-585 | EEG diary **on or off** (off by default). | P0 | N12 | Test |

## 10. Patients, settings, help

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-601 | **Identity:** mode (carer or self), patient name, carer name and phone, carer is the emergency contact, date of birth, emergency contact; patients on this device (add, rename, colour, remove, switcher). | P0 | N12 | UI test |
| F-602 | **Appearance:** theme (dark, light, system), accent colour (blue, red, green, purple, amber), text size (the platform's Dynamic Type first), **language** (system per-app language, with the in-app choice of the 9). Tokens from `AuraTrack7-Shared/packages/ui/src/tokens.css` mapped onto the platform type scale; the darkened action colour for 4.5:1. | P0 | N3, N12 | Audits |
| F-603 | **Display:** history page size, date format (dmy, mdy, ymd), duration format (clock or words), time format (24 h or 12 h). | P0 | N12 | Test |
| F-604 | **Recording settings and emergency plan:** alert time, cluster rule (count and window), reset; saved sets and own symptoms; haptics; quick-note labels; symptom strip; locked-alert content; locked start; show name when locked; locked video; alert sound; wake lock; EEG on/off; wellbeing on/off; carer or self. | P0 | N6, N12 | UI test |
| F-605 | **Medications settings:** assume doses taken, dose reminders. | P0 | N11 | Test |
| F-606 | **Clinician and reports:** neurologist name, institution, contact; include date of birth; report notes (up to 2000 characters). | P0 | N12 | Test |
| F-607 | **Data and backup:** last backup, reminder on/off and interval (default 30 days), create backup (one patient or all), restore, clear all data (one transaction), reset settings (keeps saved sets); About. | P0 | N12, N15 | UI test |
| F-901 | **Help:** expandable sections (what's new, recording, tagging, past seizures, medications, wellbeing, EEG, history, reports, backup and sync, settings). | P0 | N12 | Test |
| F-902 | **About:** version, credits, disclaimer ("not a replacement for emergency services"), links; CE and UDI later (N22). | P0 | N12, N22 | Test |
| F-903 | **9 languages** everywhere; String Catalogs generated from `packages/i18n`; placeholders and plurals checked; no empty strings; clinical wording kept; a long pseudo-language in audits. Native-speaker review (at least Norwegian) before release. | P0 | all, N20 | Generation check in CI |
| F-906 | **Native banners and alerts** replace toasts for results and errors. | P0 | N12 | Test |
| IOS-G-01 | **What's new** note per version (`whatsNewSeen`). | P0 | N12 | Test |
| IOS-G-02 | **Per-app language** works from iOS Settings and from inside the app. | P0 | N12 | Test |

## 11. Reports and export (F-700)

Layouts follow `docs/plan/report-inventory.md` (the 6.1 baseline) plus the PWA's M5 additions; the same data gives the **same numbers** on every platform (report-number vectors). Text is in the chosen language; file names carry the local date. PDFs are vector (PDFKit / `ImageRenderer`), built in the background.

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-701 | **Neurologist report** for a date range, in order: header (brand, title, generated date, period, patient with date of birth if enabled, reporter, neurologist, institution, contact); meta cards; four stat cards; current medications; medication changes in the period; recent seizures; medication context (adherence: taken, late, assumed, missed); clinical context (awareness, recovery and findings, rescue medication use, triggers); wellbeing context; clinical flags (seizures at or over the alert time, top 5 triggers, the emergency-plan rule used); trend charts (frequency, duration with the alert reference line, wellbeing correlation, profile or type breakdown, phase breakdown); condensed event details (the latest 3 plus all long or edited ones); ictal symptom log; data quality and confidence. | P0 | N14 | Report-number vectors; side-by-side review against the PWA PDF |
| IOS-X-01 | **Optional additions**, each switched on by itself (as the PWA's `Additions`): summary page first; seizure timelines; true-scale timelines; period timeline; between-seizures symptoms; body-map figures; ILAE classification; recovery times; time of day and day/night; clusters and long seizures against the person's rule; medicine changes and adherence beside seizure frequency. | P0 | N14 | Vectors; review |
| F-702 | **Event log PDF** for a date range (date, time, profile or type, length, notes; then the medication changes table). | P0 | N14 | Review |
| F-703 | **Monthly seizure diary PDF:** calendar grid with seizures per day, legend, medications and changes that month. | P0 | N14 | Review |
| F-704, F-584 | **EEG diary PDF** per session. | P0 | N14 | Review |
| F-705 | **CSV export** in the current format only: seizures (`lengthSeconds`, `recoverySeconds`, four phases, ILAE 2025 columns), medications (`slotDoses`, `slotUnits`, `formCode`), dose logs, medication changes, wellbeing with factors, EEG sessions and activities. | P0 | N14 | CSV vectors |
| F-706 | **Print preview** in the app (`PDFView` / Quick Look). | P0 | N14 | UI test |
| F-707 | **Save and Share:** share sheet, Files; also AirPrint. | P0 | N14 | UI test |
| IOS-X-02 | Reports generated on a background actor; the app stays responsive; a progress state and cancel. | P0 | N14 | Performance test |
| IOS-X-03 | **FHIR export** prepared by the coded model (structured export for a possible Helsenorge route). Nothing sent anywhere. | P2 | N29 | Later |

## 12. Backup, restore, import (F-800)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-801 | **Encrypted backup file** in the v7 format, compatible with the PWA both ways: passphrase of at least 8 characters, PBKDF2-SHA256 with 600,000 rounds plus AES-GCM (CommonCrypto / CryptoKit); every table and field; verified on restore. No Argon2id natively (D-10). | P0 | N5, N15 | Backup vectors; PWA-made backup restores natively and the reverse |
| IOS-B-01 | **Recovery kit:** a printable sheet with a QR code holding the Care Circle keys, to keep safe; shown at setup. | P0 | N15 | UI test |
| F-802 | **Restore** from a v7 backup (Files app, share sheet, "Open in AuraTrack7" document type), with counts, skipped records explained, and a **comparison report** against the source; "copy everything" for a new phone; all-patients backups; restore by change-log replay. | P0 | N15 | Vectors; real-data check by you |
| IOS-B-02 | **CSV import** in the v7 format with the same checks as the PWA: problems listed, nothing written until confirmed, duplicates skipped, a value it cannot read listed as a problem (never dropped), the original row kept as `importedFrom`. | P0 | N15 | CSV vectors |
| F-805 | **Clear all data** in one transaction, with confirmation. | P0 | N15 | Test |
| IOS-B-03 | **Backup reminder** (F-110) uses a local notification and a Home card. | P0 | N12 | Test |
| IOS-B-04 | In the PWA (separate small change): a "Moving to the app" guide that makes the backup and explains the steps. | P0 | N15 | Your move test |

## 13. Care Circle (F-1100; the hub F-1200 dropped, D-26)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-803 | **Device sync** of the PWA is replaced by the Care Circle (F-1101 to F-1106 below); nothing is built under this ID. | P0 | N16 | See below |
| F-1101 | **Create and join** a Care Circle: the first device creates it; others join by **QR code scan** (AVFoundation) and **PIN**; device names. | P0 | N16 | Multi-device tests |
| F-1102 | **Follow patients** per device; **remove a device** (its key replaced for future data). | P0 | N16 | Test |
| F-1103 | **Sync by meeting** on the same Wi-Fi: Bonjour discovery plus TLS with the Care Circle keys (Network.framework); devices pass on what they got from others; field-level merge; a search for about a minute on opening; the recording device stays reachable a little after a seizure is saved. | P0 | N16 | Multi-device tests (simulators meeting in different orders) |
| F-1104 | **"Care Circle up to date?"** screen: each device's last sync and what it has not received. | P0 | N16 | UI test |
| F-1105 | **Update by QR code or file** as a last resort (sealed). | P0 | N16 | Test |
| F-1106 | **Background sync** (BackgroundTasks) where iOS allows it; the honest limit is explained in Settings: a closed app cannot be woken except by the relay's alerts; devices catch up when they meet (no hub, D-26). | P0 | N16 | Test |
| F-1201 | ~~AuraTrack Hub client~~ **Dropped (D-26):** no home hub. | – | – | – |
| F-1202 | ~~Background sync through the hub~~ **Dropped (D-26).** | – | – | – |
| F-1204 | ~~Daily encrypted backups on the hub~~ **Dropped (D-26);** replaced by the automatic encrypted backup to iCloud Drive or Files (N15). | P0 | N15 | Test |
| IOS-HH-01 | **Devices on different versions** in one Care Circle (records an older version cannot show are kept and counted). Native ↔ PWA (D-11) dropped (D-26). | P0 | N16 | Multi-version test |
| IOS-HH-02 | **Conflict handling (F-804):** per-record merge rules and a quiet note of what changed. | P0 | N16 | Vectors |
| IOS-HH-03 | **Local Network permission** explained before Bonjour is used; the app works without it (manual join by file/QR). | P0 | N16 | Test with permission denied |
| IOS-LPC-01 | ~~Local Push Connectivity~~ **Dropped (D-26):** it needed the hub. | – | – | – |

## 14. Alerts everywhere (F-1203)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-1203 | **Push alerts sealed end to end** (seizure started, past the alert time, recorded) to other Care Circle devices: APNs through the **sealed relay**, with a **Notification Service Extension** that opens the sealed alert on device. | P0 | N17 | Every sender/receiver pair |
| IOS-A-01 | **Relay opt-in** is asked during Care Circle setup, with a plain statement of what passes through Apple, Google and the relay. The relay keeps nothing, reads nothing and cannot forge alerts; forged, replayed and unsigned alerts are shown nowhere. | P0 | N17 | Relay compromise tests |
| IOS-A-02 | **Per-device and per-patient choices:** alerts on/off; which events (started, alert, recorded); for whom (none chosen means everyone). | P0 | N17 | Test |
| IOS-A-03 | **Alert-only token** kept in the clear so a recording started from the lock screen alerts at once. | P0 | N17 | Test |
| IOS-A-04 | **SMS:** iPhone prepares a message to chosen contacts; the user taps Send; never on the recording screen. | P1 | N17 | UI test |
| X-106 | **Critical Alerts** where Apple grants the entitlement and the user allows them ⚠; otherwise time-sensitive notifications plus the full-screen in-app alert. | P1 | N6, N17 | Entitlement result |
| X-108 | **Alerts through Focus** (time-sensitive); if the user turned it off for a Focus, the setup states what happens. | P1 | N17 | Test |
| X-109 | **AlarmKit alarms** for alert, warning and stop, with the user's permission; otherwise time-sensitive notifications or Critical Alerts (X-106). The release does not wait for any entitlement (D-22). | P1 | N6, N17 | Permission-denied test |
| X-703 | **Real background alerts** (closed app) on every supported path; in-app alert only when the app is open if no path is available (stated). | P1 | N6, N17 | Tests per path |

## 15. System entry points (extras, N7)

Each row states what it needs and what the user gets otherwise (D-20). None adds a button to the recording screen.

| ID | Requirement | Pri | N | Needs / otherwise |
|---|---|---|---|---|
| X-101 | **Live Activity and Dynamic Island** (timer, phase). | P1 | N7 | Dynamic Island on every iPhone 15 and newer; on others the Lock Screen. With Live Activities off the scheduled notifications still fire. Neutral text unless `lockedShowName`. |
| X-102 | **Control Center control** "Start recording". | P1 | N7 | The user adds it. Otherwise Lock Screen widget, Siri, the app. |
| X-103 | **Lock Screen widget and control.** | P1 | N7 | The user adds it. Otherwise Control Center. Neutral text. |
| X-104 | **Action Button** starts a recording. | P1 | N7 | iPhone 15 Pro or later. Otherwise Control Center, Lock Screen control, Back Tap through Shortcuts. |
| X-105 | **Siri and Shortcuts (App Intents):** "Start seizure recording" only, no content donated. | P1 | N7 | Otherwise the app. |
| IOS-N-01 | All entry points start a recording **without unlocking**, through the locked-start dropbox (IOS-L-02), merged at unlock with nothing lost. | P1 | N7 | Vectors; test from every entry point (F-1003) |
| X-107 | **Home Screen widgets:** last seizure, today's doses; read-only; neutral text; hidden when locked if set. | P1 | N10, N11 | The user adds it. |

## 16. Apple Watch (N9)

| ID | Requirement | Pri | N | Needs / otherwise |
|---|---|---|---|---|
| X-301 | **Recording on the wrist:** Start, carer phases, Stop; timers; haptics at the warning, the alert and 12 minutes; quick notes. | P1 | N9 | watchOS 26 (Series 6 or later). Otherwise the phone. |
| X-302 | **Complications and Smart Stack**; neutral text. | P1 | N9 | The user adds it. Otherwise open the app. |
| X-303 | **Double Tap** to advance a phase. | P1 | N9 | Series 9, Ultra 2 or later. Otherwise tap. |
| X-304 | **Action Button (Ultra)** ⚠ depends on the App Review answer on workout sessions. | P1 | N9 | Ultra. Otherwise complication or app. |
| X-305 | **Standalone recording on a cellular watch**; without a connection the recording is saved on the watch and synced later (its alerts to others wait; stated in the app). | P1 | N9 | Cellular watch with a plan or known Wi-Fi. |
| X-306 | **Heart rate during a recording** (HealthKit read; a high rate needs a workout session). Read only, stays on the device. | P1 | N9 | Otherwise none shown. |
| IOS-W-01 | **Sync with the phone** (WatchConnectivity): recordings, notes and settings the watch needs; conflict-free with the phone's store; the watch store is encrypted too. | P1 | N9 | Multi-device tests |
| IOS-W-02 | Watch UI audited at 41, 46 and 49 mm; large targets; works one-handed. | P1 | N9 | Audit |
| X-307 | **Automatic Recording** (D-30; never called detection on screen): opt-in, off by default, with a "not a medical device" notice; the wearer turns monitoring on and off; rule-based (strong, rhythmic movement + heart-rate rise) on the watch; a 20 s countdown with I'm OK; then a recording starts from the **estimated onset**, stored as `detected` and approximate; caregivers alerted through every route; cancelled ones kept and counted; a replay bench in CI. Only on the patient's own watch, for its owner (D-35). Clinical validation before any claim (N25). | P2 | N9, N25 | Workout session (App Review ⚠); regulatory confirmation of the wording (D-8) |
| IOS-W-03 | Start source `detected` and an approximate onset have a shared code in the spec first (D-20), so every device and the PWA can show or count such a seizure. | P2 | N2 | Spec vectors |

## 17. Health data (N18)

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| X-701 | **HealthKit read permissions per type:** heart rate and HRV, sleep, activity, SpO2, breathing rate, wrist temperature, menstrual cycle (opt-in only). Views shown together with seizures, simple statistics, the amount of data shown, neutral wording ("shown together"); each missing type left out with a note, never a guess. | P2 | N18 | Permission-denied and partial-data tests |
| IOS-HK-01 | **Never writes** to HealthKit (a test proves it). Data stays on the device that read it. | P2 | N18 | Test |
| IOS-HK-02 | A report section for health data, subject to your regulatory adviser. | P2 | N18, N14 | Adviser sign-off |

## 18. iPad depth (N19)

| ID | Requirement | Pri | N | Needs / otherwise |
|---|---|---|---|---|
| IOS-IPAD-01 | Split view beyond History (X-201; its P0 row is in section 7). | P1 | N19 | Regular width; otherwise one column |
| X-202 | Multiple windows and Stage Manager; app-switcher cover per window. | P2 | N19 | Supported iPads |
| X-203 | Keyboard shortcuts and menu commands. | P2 | N19 | Hardware keyboard |
| X-204 | Apple Pencil on the body map. | P1 | N8, N19 | An Apple Pencil; otherwise finger |
| X-205 | Drag and drop of reports. | P2 | N19 | Otherwise the share sheet |

## 19. Accessibility, layout and localisation

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| F-905 | **VoiceOver** labels, traits and order on every screen; **Dynamic Type** from xSmall to AX5 with nothing clipped; Reduce Motion, Bold Text, Increase Contrast; colour-blind-safe phase colours; Voice Control and Switch Control; the watch too. | P0 | N3, N20 | `performAccessibilityAudit`; manual pass on a device with VoiceOver |
| IOS-A11Y-01 | Contrast 4.5:1 for text; hit areas 44 pt. (The skeleton's audit already caught a grey subtitle failing contrast.) | P0 | N3 | Audit |
| IOS-A11Y-02 | **Layout audit** (XCUITest): every screen and sheet opened across the device matrix, checking element frames (no overlap, nothing off screen, nothing clipped). Matrix: iPhone SE-size, 6.1", 6.9", landscape, iPad mini, 11", 13", Split View; Watch 41, 46, 49 mm. Text sizes xSmall to AX5; dark and light; 9 languages plus a long pseudo-language; oldest and newest OS. A self-test with deliberately broken screens the audit must catch. | P0 | N3 | CI |
| IOS-A11Y-03 | The seizure timeline, charts and body map have text alternatives (list view, table view). | P0 | N8, N10 | Audit |
| IOS-A11Y-04 | Haptics and sound are never the only signal of an alert. | P0 | N6 | Review |
| IOS-L10N-01 | Dates, times, numbers and units follow the chosen language and the settings; right-to-left is not required (none of the 9 languages needs it). | P0 | N12 | Test |

## 20. Performance and quality

| ID | Requirement | Pri | N | Verified by |
|---|---|---|---|---|
| IOS-Q-01 | **Start reacts in under 100 ms**; app launch to Home fast on a small iPhone; no stalls on the main thread (reports, import, sync, crypto off-main). | P0 | N6 | Performance tests |
| IOS-Q-02 | Memory and battery: a 12-minute recording with the screen on does not drain unusually; background work is minimal. | P0 | N6 | Instruments check |
| IOS-Q-03 | **Tests:** every feature has unit tests (Swift Testing), UI tests (XCUITest) with the accessibility audit, and, once N2 exists, the shared vectors. Coverage close to 100% of branches for rules, merge, crypto and import. Property tests replay the TS seeds. | P0 | all | CI |
| IOS-Q-04 | **Mutation-style check** of rules: deliberately broken rules fail the tests (target as for the TS reference). | P1 | N4 | CI |
| IOS-Q-05 | **CI (GitHub Actions only):** macOS job builds, runs unit and UI tests on an iPhone simulator, builds the Watch app, runs `swift-format lint --strict`; no signing and no secrets until release; signing through an App Store Connect API key in a protected environment limited to release tags with you as approver. | P0 | N0, N1 | `apple.yml` green |
| IOS-Q-06 | `swift-format` configuration checked in and enforced. | P0 | N0 | Done |

## 21. Release and compliance

| ID | Requirement | Pri | N |
|---|---|---|---|
| IOS-REL-01 | **Apple accounts and entitlements:** organisation enrolment (Grey-Matter AS), bundle ids and app group registered, App Store Connect app record and API key; requests for **Critical Alerts** and **Local Push Connectivity** sent, and a written question to App Review on workout sessions for seizure monitoring. Drafts in `apple-requests.md`. | P0/P1 | N0 |
| IOS-REL-02 | **Capabilities/entitlements to declare:** App Groups, Push Notifications, Time Sensitive Notifications, Critical Alerts (if granted), HealthKit (read), Background Modes as needed, Local Network (Bonjour service types), Camera, Microphone (video), Face ID usage text. Every permission text is neutral and says why. | P0 | N3+ |
| IOS-REL-03 | **MDR Class I, self-declared** (D-8): intended-use statement, ISO 14971 risk file, IEC 62304 lifecycle records, IEC 62366 usability, post-market plan, declaration of conformity, UDI, EUDAMED; CE mark and UDI in About. Change control for releases and toolchain updates. | P0 | N22 |
| IOS-REL-04 | **Store listings** in 9 languages with careful wording; screenshots per device family and language; App Store phased release; privacy label. | P0 | N24 |
| IOS-REL-05 | **TestFlight** internal, then external with a few families for at least two weeks with no data loss. | P0 | N23 |
| IOS-REL-06 | **Security review:** threat model rechecked against the code; dependency and SBOM review; key-handling review; findings fixed or accepted by you in writing. | P0 | N21 |
| IOS-REL-07 | **Yearly cycle** (WWDC review, betas in a branch, minimum-OS rule: keep an OS while Apple ships security updates and it is above a few percent of users, raised at most once a year and announced one version ahead). | P1 | yearly |

---

## 22. Suggested build order (Apple side)

The roadmap's milestone order, with what you can try on your iPhone at each step.

| Step | Milestone | What exists afterwards |
|---|---|---|
| 1 | N0 (now) | Skeleton app and Watch app building and tested; accounts, ids and entitlement requests started; CI job |
| 2 | N1–N2 (Mac or WSL, shared) | Rules text; the specification and test vectors the Swift code must pass |
| 3 | N3 | All local packages, design system, kitchen-sink screen, layout and accessibility audit |
| 4 | N4–N5 | Model, codes and rules passing the vectors; encrypted store and app lock; backup format |
| 5 | N6–N7 | **First usable build:** Home, recording with alerts, crash recovery, lock-screen start |
| 6 | N8, N10 | Full editor, History and charts |
| 7 | N11–N12 | Medications and reminders, people, settings, set-up wizard, wellbeing, EEG, help |
| 8 | N12.13–N12.14, N11b | The emergency plan's content and the opt-in first-aid card, the travel card; medication supply and scanning a box (D-26) |
| 9 | N9 part 1 | Recording on the Apple Watch; hands-free phases by voice |
| 10 | N13–N15 | Video, reports with questions for the doctor, restore and automatic backup (**the "use it daily" checkpoint**) |
| 11 | N16–N17 | Care Circle sync (no hub), alerts through the relay (**MVP reached**) |
| 11b | N9, the rest | Watch depth (Automatic Recording, opt-in, D-30) |
| 11c | Part 0, N16b | Whose data and who may see it (D-32, `docs/spec/sharing.md`) |
| 11c | N19, N19b | The full iPad experience; the full test round on iPhone, iPad and Watch |
| 11d | N20 | Accessibility and languages |
| — | N18 | Health data (with medications from Health): **deferred** (2026-12-31) |
| 12 | N21–N24 | Security review, regulatory file, beta, store release |

**MVP gate:** all P0 rows of sections 1 to 20 pass, on iPhone and iPad, with a backup restored on another device and the comparison report matching (no PWA import, D-25); reached at the end of N17. The end of N15 is the "use it daily" checkpoint, without Care Circle sync. Section 21 rows apply at release.

## 23. Decisions (answered 2026-12-24)

| # | Question | Your answer |
|---|---|---|
| 1 | Care Circle sync in the first release? | Yes |
| 2 | Apple Watch app in the first release? | Yes |
| 3 | Oldest OS | iPhone 15 and newer must be supported; minimum iOS 26 |
| 4 | First release version | 7.0.x |
| 5 | Fallbacks if Apple refuses entitlements | Accepted |
| 6 | Shared files for a separate iOS repository | Separate repository, copied files, split now (D-23) |
| 7 | Additions | Nothing |

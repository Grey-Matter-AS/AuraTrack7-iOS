# AuraTrack7 native: status

**Read this first in every native session.** Then read `ROADMAP.md` (Part A is binding) and the current milestone's `N<n>.md`, and continue with "Next step".

- **Repository:** `AuraTrack7-iOS` (this one), split from the web repository on 2026-12-24 (D-23). This copy of the plan is the live one. `AuraTrack7-Apple/` in these documents means the root here.
- **Direction: iOS first (D-21, 2026-12-24).** Android deferred to Phase A.
- **N8 built 2026-12-26/27 (`N8.md`, `N8-signoff.md`):** the seizure editor (Classification, Timeline, Notes; symptom picker in any language; drawn body map; timeline; Review), seizure detail, Profiles and Saved Symptom Sets (from Set-up), between seizures, and the ways in ("Add Details" after a recording, on Home, after Log Past Seizure). `docs/spec/editor.md` and 38 editor cases (`proposed`). All package tests, UI tests and audits pass (iPhone 18 Pro, 17e; editor also on iPad mini); lint clean. A replay no longer overwrites a completed seizure; the duration-field fix also reaches N6's Log Past Seizure. Screen strings still English (departs from 8.5). **Needs you: read the 38 cases, the device check (body map with Pencil, VoiceOver), check the audit exemptions by eye, commit.** Next: N9, needs your approval.
- **N7 built 2026-12-26 (`N7.md`, `N7-signoff.md`):** locked-start drop box (sealed entries, merge at launch, quarantine, tests), one App Intent, Control Center/Lock Screen control, Lock Screen widget, Live Activity, Siri phrase, app group. **Done in N7 since:** Live Activity buttons (End Aura, End Seizure, Back to Normal), opt-in sound alarms (AlarmKit, Set-up switch), a medium Home Screen widget with the four buttons; decisions 1 to 3 settled, decision 4 (locked Start on by default, setting in N12) open. **Needs you: the device check (Lock Screen, Control Center, Live Activity, alarms, Home Screen widget; the first run on a device also needs the app group signed).** Next: N8 (seizure editor and logging; also the open question whether to add a small "Add details" step after a timed seizure first). **Label style decided: Title Case for short labels, sentences stay sentences.**
- **N6 built 2026-12-26 (`N6.md`, `N6-signoff.md`):** Home, the recording screen with alerts and auto-stop, the emergency screen, Log past seizure and Set-up, on the sealed store; all package tests, the audit on iPhone 18 Pro and 17e, and the iPhone and Watch builds pass. **Needs your device check (notifications, haptics, lock, kill-and-recover) and three decisions (see `N6.md`).** Next: N7 (lock-screen start), needs your approval.
- **N5 built 2026-12-26 (`N5.md`, `N5-signoff.md`):** `AuraCrypto` (sealing, recovery kit, backup file, drop box), `AuraStore` (hybrid clock, merge, sealed record store, change log, backup service, app lock) and the lock screen and privacy cover in `AuraKit`; all crypto and merge vectors pass. **Needs your device check of the lock screen (Face ID/passcode); the simulator has none.** Next: N6 (recording engine screens, the first usable build), needs your approval.
- **N4 built 2026-12-26 (`N4.md`, `N4-signoff.md`):** the model types, the catalogue, the clinical rules and the recording engine in Swift (`AuraModel`, `AuraRules`); all rule, recording and code vectors pass (`swift test` in each package), plus property tests. **Next: N5 (secure store and app lock), then N6 (first usable build). Needs your approval of the N5 plan.**
- **Current milestone:** N0, Apple part of Part B (waiting on Apple's answers, your device run and the CI decision). **N1 built 2026-12-26 (`N1.md`, `N1-signoff.md`), waiting for your read-through, commit and the first CI run.** **N3 built 2026-12-26 (`N3.md`, `N3-signoff.md`): five package skeletons, design tokens with unit-tested contrast, four components, a kitchen-sink screen, the layout and accessibility audit (5 text sizes x light/dark, landscape, 7 screen sizes all passing, with a self-test that the audit catches broken screens) and a placeholder widget extension. Not built: Notification Service, push provider, App Intents, app group (they come with N6, N17, N10).** **N2 written 2026-12-26 (`N2.md`, `N2-signoff.md`, D-25): every slice done except the screen-message strings (proposed to come screen by screen from N4). 277 vector cases in 19 files; all 277 cases `approved` 2026-12-26 at your request (the 180 non-clinical ones before reading); the spec is in `docs/spec/` (`codes`, `data-model`, `rules`, `recording`, `crypto`, `merge`, `csv`).** The crypto vectors rest on NIST/RFC test vectors and OpenSSL/Python cross-checks; the rest are worked out by hand. The lint passes; no Swift implementation has run against them yet (N4 onwards). `Labels.xcstrings` (325 labels x 9 languages) is in AuraKit; 248 per language are model-drafted and need a native check. **Decided 2026-12-26:** K1 (no separate app PIN), message strings screen by screen from N4, native label checks before beta. **Waiting for you:** read the cases when you can and name any change (see `N2-signoff.md`); check the clinical definitions with your adviser. Decided 2026-12-26 as recommended: R1 (length is null with no seizure end), R2 (stored length rounds to nearest second), R3 (cluster window edges inclusive). To run the package tests in Xcode, add `Packages/AuraVectors` as a local package and its test target to the test plan; until then `swift test --package-path Packages/AuraVectors` and CI. The Apple project is built, tested and on `main`.
- **Roadmap:** approved 2026-11-03 (`ROADMAP.md`); changed to iOS first on 2026-12-24.
- **PWA:** paused 2026-11-03. Its open checks are listed in `docs/plan/STATUS.md`.
- **Last updated:** 2026-12-27 (Mac). PWA version 7.0.8.

## Next step
Done on 2026-12-24 (Mac): iOS/watchOS 27.3 simulator runtimes installed; team set in Xcode; Developer Mode on the iPhone (iPhone 17e, iOS 27.2.1, is the run destination); app icons added (draft, see below). Build, tests (iPhone 17, iOS 27.3) and `swift-format lint --strict` pass.

1. **You: review and commit** (GitHub Desktop, new branch from `main`). The change set is the roadmap change, the new documents, the two `AppIcon.appiconset` folders (iPhone app, Watch app), and the edits Xcode made to `project.pbxproj` and the `AuraTrack7` scheme when you set the team (`DEVELOPMENT_TEAM`, `CLANG_ENABLE_OBJC_WEAK`, version-check bump, `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`). Look at the diff first: the team id is in it. Never commit `xcuserdata/`, `*.xcuserstate` or `.DS_Store`.
2. **You: run it on the iPhone and the Watch.** Pick the iPhone in Xcode's run destinations and Run; then the `AuraTrack7Watch` scheme with the paired Watch (Developer Mode must also be on, on the Watch). Expected: the title screen with the AuraTrack7 name and the hornbill icon. Not tried yet; first signing may ask you to trust the developer certificate on the phone (Settings, General, VPN & Device Management).
3. **Partly done (2026-12-26, reported by you):** bundle ids registered and the App Store Connect record created (primary language English (UK); SKU suggested `AURATRACK7-IOS`). Not yet confirmed: the App Group `group.eu.greymatter.auratrack7` and the App Store Connect API key. **You: register the identifiers** in the Apple Developer account (Certificates, Identifiers & Profiles; names from memory, check the page). Needed: App IDs `eu.greymatter.auratrack7` and `eu.greymatter.auratrack7.watchkitapp`; an App Group `group.eu.greymatter.auratrack7` (N3 uses it); then the app record in App Store Connect (name AuraTrack7, bundle id above) and an App Store Connect API key for CI. The extension ids (`…widgets`, `…notificationservice`, `…pushprovider`) wait until those targets exist. Xcode's automatic signing may already have created the first two when you set the team: check the Identifiers list before adding them.
4. **Critical Alerts request sent 2026-12-26** (Apple confirmed receipt; the request id is kept by you, not in this public repository). Waiting for Apple's answer; the form's four fields differ from `apple-requests.md`, which still holds the older single text. **Workout-session question sent 2026-12-26** to Developer Support (Development and Technical, Other Development or Technical Questions; technical question only; the case id is kept by you, not in this repository); waiting for the email reply, then write a decision note and update N9 and X-304/X-306/X-307. The medical-device claims and wording question is left for your regulatory adviser (N22). Local Push Connectivity is not sent: nothing uses it before N17, decide with the hub question at N16. **You: send the three Apple texts** from the Account Holder's Apple Account, contact `post@grey-matter.eu`. Read `apple-requests.md` first; it marks what to check on Apple's current forms. Order of urgency: (a) Critical Alerts (approval is by hand and can take weeks; N6 and N7 use it, with a documented fallback if refused); (b) Local Push Connectivity (nothing uses it before N17; refusal does no harm); (c) the App Review question on workout sessions (decides how N9 builds monitoring; keep the answer as a decision note). HealthKit needs no request, only the capability, added in N18.
5. **You: publish the repository.** Create the empty `AuraTrack7-iOS` repository on GitHub (no README or licence, so nothing conflicts) and publish with GitHub Desktop.
6. **Mac session, after 5:** with your go-ahead, remove the moved folders from the web repository; install Node 24 and pnpm and run the TypeScript tests there; write `apple.yml` (macOS CI: build, the tests, lint); check every ⚠ row in `extras.md` against Apple's current pages (D-20). That closes N0, then I draft `N1.md` for your approval.
7. **Still open on the PWA side (yours):** the phone check of production.

**Icon is a draft:** `docs/brand/logo-mark.png` (transparent) flattened onto white, bird at about 82%, one 1024 px PNG per target. Your call on the background colour. A layered Icon Composer icon (Liquid Glass) can replace it later.

## N0 A2–A4: the move (2026-11-03, WSL)
- `git mv`: `apps/web` → `AuraTrack7-PWA`, `apps/server` → `AuraTrack7-Server/hub`, `apps/tray` → `AuraTrack7-Server/tray`, `packages/*` → `AuraTrack7-Shared/packages/*`. Package names unchanged.
- Paths updated in: `pnpm-workspace.yaml`, `tsconfig.json` and every package's `extends`, `vitest.config.ts`, `playwright.config.ts`, `stryker.config.json`, `eslint.config.js`, `lint-rules.test.ts`, the e2e support files and `dev.spec.ts`, `package.json` (`pnpm hub`), `scripts/*.mjs`, the hub's `package.mjs`, `Dockerfile` and `README.md`, `hub-release.yml`, `vercel.json` (`outputDirectory: AuraTrack7-PWA/dist`), `CLAUDE.md` (with a layout note). `ci.yml` and `mutation.yml` needed nothing. History in `docs/plan/` and `docs/decisions/` keeps the old paths; `docs/plan/STATUS.md` says so.
- Lockfile: only the workspace links changed, no dependency version. `--frozen-lockfile` passes.
- Found and fixed on the way: `Backup.tsx` had the same flaky pattern as `ImportCsv` (busy cleared one step after the test ended; seen in `cards.test.tsx`). Its five handlers are now one `async` function each with `try/finally`; restore and the 6.x import refresh the lists before showing the result.
- After the move (same as A1): format, typecheck, lint pass; 92 files, 1215 tests; coverage statements 97.42%, branches 90.55%, functions 98.01%, lines 98.7%; build passes; size 75.7 KB; e2e Chromium (app, recording, shell, m4, household, date-fields, passkey, dev; no audit) 28 passed; Stryker dry run: the same 15 files and 2343 mutants; hub + tray package builds with the app inside.
- Then, at your request, more out of the root: `playwright.config.ts`, `vercel.json` (`outputDirectory: dist`), `check-size.mjs`, `build-icons.mjs` into `AuraTrack7-PWA` (scripts in `AuraTrack7-PWA/scripts`); `build-catalogue.mjs`, `gen-6x-reference.mjs` into `AuraTrack7-Shared/scripts`; `e2e-trial/` removed. Root commands unchanged (`pnpm e2e`, `audit`, `visual` pass `-c AuraTrack7-PWA`). Checked again: static checks, 1215 tests, size 75.7 KB, e2e 28 passed, and a Vercel-style install and build inside `AuraTrack7-PWA`.
- 2026-11-04: pushed straight to `main` (no preview branch); Vercel production built fine. CI failed on one test, `session.peer.test.ts` "refuses a list with far too many ids": it gave the session 400 ms while sealing 200,001 ids itself, too short on GitHub's runner. Its limit is now 15 s (test only). The scheduled mutation failure of 2026-11-03 was the old `reports` ignore in Stryker, already fixed in A1.
- Not checked here: the Docker image (no Docker on WSL); the hub single executable (`sea`, built by `hub-release.yml`).

## N0 A1: checks before the move (2026-11-03, WSL)
First run: branch coverage 88.98%, below the 90% threshold. Fixed before moving anything:
- new tests: `packages/model/src/rules/csvFormat.test.ts`, more cases in `packages/store/src/importCsv.test.ts`
- `stryker.config.json`: ignore `/reports` (the root folder) instead of `reports`, which also left the `packages/reports` package out
- `apps/web/src/screens/ImportCsv.tsx`: Import now refreshes before it shows the result. A flaky unhandled error came from `backup.test.tsx` ending while the refresh still ran; a refresh failure was also shown as "import failed" although the rows were added.

Baseline (all green):
| Check | Result |
|---|---|
| format, typecheck, lint | pass |
| unit and component tests | 92 files, 1215 tests |
| coverage | statements 97.42%, branches 90.53%, functions 98.01%, lines 98.7% |
| build | pass |
| size | 75.7 KB initial JS gzipped (budget 180 KB) |
| e2e, Chromium (app, recording, shell, m4, audit-m4, household, date-fields, passkey) | 56 passed |
| mutation (model, store) | 88.61% (break 80) |

## Milestones
| # | Milestone | State |
|---|---|---|
| N0 | Six-folder move (A); accounts, machines, decisions (B) | A done (your phone check left); B in progress, Apple only |
| N1 | Governance and rules | not started |
| N2 | Specification and test vectors | written 2026-12-26, waiting for your approval of the cases (`N2-signoff.md`) |
| N3 | Project skeletons and design system | built and committed; native glass styles and slate-blue accent added 2026-12-26 (`N3-signoff.md`) |
| N4 | Model, codes, rules | built 2026-12-26, vectors pass (`N4.md`, `N4-signoff.md`) |
| N5 | Secure store and app lock | built 2026-12-26, vectors pass; lock needs your device check (`N5.md`, `N5-signoff.md`) |
| N6 | Recording engine, Home and recording screens | built 2026-12-26; needs device check (`N6.md`, `N6-signoff.md`) |
| N7 | Lock screen and system entry points | built 2026-12-26; needs device check (`N7.md`, `N7-signoff.md`) |
| N8 | Seizure editor and logging | built 2026-12-27; needs your vector reading and device check (`N8.md`, `N8-signoff.md`) |
| N9 | Watch apps and the detection engine (detection hidden) | not started |
| N10 | History and graphical timelines | not started |
| N11 | Medications and doses | not started |
| N12 | Patients, settings, wellbeing, EEG diary, help | not started |
| N13 | Video | not started |
| N14 | Reports and export | not started |
| N15 | Import, backup and the move from the PWA | not started |
| N16 | Household sync, native | not started |
| N17 | Alerts everywhere: relay, push, SMS | not started |
| N18 | Health data and correlations | not started |
| N19 | iPad, tablets and foldables | not started |
| N20 | Accessibility and language pass | not started |
| N21 | Security hardening and review | not started |
| N22 | Regulatory track: Class I file (runs alongside, finished here) | not started |
| N23 | Beta | not started |
| N24 | First store release | not started |
| N25+ | After the first release (ROADMAP Phase 5) and the yearly cycle (Phase 6) | later |

## Decided
- Bundle and package ids: `eu.greymatter.auratrack7` on both platforms (approved 2026-11-06).
- Security contact (N0 slice 2.6): `post@grey-matter.eu` (decided 2026-12-15, Mac; replaces the proposed `security@grey-matter.eu`). Goes into `SECURITY.md` in N1; GitHub private vulnerability reporting is still to be switched on.

## Your accounts and requests (ROADMAP Part B1)
| Item | State |
|---|---|
| D-U-N-S number | done (needed for the organisation enrolment) |
| Apple Developer Program (organisation) | enrolled (reported 2026-12-14); bundle ids, app record, API key not yet |
| Entitlement requests: Critical Alerts, Local Push Connectivity; App Review question on workout sessions | not started |
| Google Play Console (organisation) | not started |
| Firebase + Google Cloud project, budget alert, `europe-north1` | not started |
| Regulatory adviser | yours, in progress per you |

## Open questions
- **After D-24 (2026-12-26):** PWA deprecated and Android skipped for now, so a family with an Android parent has no route to household alerts in the first release (SMS from the iPhone only). Still to decide: whether the hub is still needed (N16); what N15, N16 and N27 become without the PWA; whether `parity.md`, `extras.md` and `ios-requirements.md` should drop their PWA and Android lines. The roadmap lines about mixed households are marked on hold, not rewritten. The relay's new repository `AuraTrack7-Relay` is not created yet (needed in N17).
- **Testing on iOS 26 (decided for now, 2026-12-24):** minimum OS stays 26 (D-22), but only the 27.3 simulator runtimes are installed and tests run on 27 only. This departs from ROADMAP A9/N3 (audits on the oldest and newest OS); the roadmap is not changed. Needs your decision before N3: add the 26.0 runtime (or an iPhone on 26), or approve a change to A9. Alerts and lock-screen start (N6, N7) should be run on 26 before any beta.
- D-17 (ILAE 2025, seizure profiles): built in the PWA as M8 (on `main`) (sign-off `docs/plan/M8-signoff.md`); the native apps take it in N2, N4 and N8.
- Translation review: the M8 messages (`classify.`, `prof.`, `field.ilae2025`, `field.profile`; 8 languages), `home.hidden`, `help.newText`, `after.backAfter` (all drafted by Claude).
- The ⚠ rows in `extras.md` (Critical Alerts, Android full-screen alerts and exact alarms, `SEND_SMS` on Play, the Android lock-screen shortcut, Health Connect history): checked in N0 Part B.
- Which QR decoder the F-Droid build uses: N16.

## Review and fixes of 2026-11-06 (WSL): nothing committed
Your instruction: fix every logical error that harms the app or its data; breaking changes are fine, in the PWA too; nothing is sacred unless it is correct. Decisions D-18, D-19, D-20.

**Code (PWA and shared packages):**
- **Cluster rule (D-19):** `clusterCounts` counted up to 8 min before *and* after each seizure (0, 7, 14 min read as "3 in 8 min"); now the seizures must fall inside one window. The 6.1 import comparison still compares 6.1's rule on both sides, with v7's count in its note.
- **CSV lost each time's unit:** `slotUnits` column added (medicines and their changes), exported and imported; round-trip test covers "150 mg + 1 tablet".
- **CSV duration columns** now mean what the app means: `lengthSeconds` (start to end of the seizure, aura included) and `recoverySeconds` (after the end of the seizure) replace `seizureSeconds`/`totalSeconds`. A recovery without an end of seizure is a listed problem. `seizureSeconds()` is renamed `seizurePhaseSeconds()` (only the neurologist report's breakdown and the 6.1 comparison use it).
- **Records were hidden without a word:** the store now keeps records of unknown types (from a newer version or another platform) instead of refusing them; they load after a restart, sync on and are in backups. Home shows "Records this device cannot show yet: n …" (new Home card `HiddenRecordsCard`, built from the kit's `Card`, message `home.hidden` in 9 languages, drafted by Claude).
- **No compatibility before 7.0.8 (D-18):** the `before/during/after` phase alias is gone (schema and CSV); a CSV `#phase` it doesn't know is now a listed problem (it used to be dropped). Records on your devices that still hold old phase names will be counted by the new Home card.
- **The M3 prototype (`#/prototype`) is removed** (it showed the old editor and phases); its button left the options page; `prototype.spec.ts` deleted (staged with `git rm`).
- **Wording:** `after.backAfter` says "Back to usual self" in 9 languages; the unused `det.recovery` is deleted.
- **CI was red** (Prettier on two e2e files since `277e6fe`): formatted.
- Checks: format, typecheck, lint clean; unit and component 1,301 of 1,301 (95 files); build passes, 77.8 KB initial JS; e2e Chromium `shell`, `app`, `recording`: 16 of 16. Not run: Firefox, the layout audits (Home has a new card that shows only when records are hidden).

**Second round, same day (your instruction: "remove all legacy items that are superseded"; ILAE 2025 only):** ILAE 2017, the plain-language type (`typeCode`, `seizureTypeCode`), `recoveryMinutes`, the 6.1 importer and its scripts, and 92 unused messages (828 entries in 9 languages) are removed; catalogue version 2 is now edited by hand (`model/src/codes/catalogue.ts`); fields that were optional only for old records are required; medicine forms are stored as codes and reports label them in the report's language; EEG seizure references are named from the linked seizure; the CSV import now writes every field and reads `recordedWhileLocked`; CSV-imported records keep their row as `importedFrom`. Details in D-18 point 3. Checks: format, typecheck, lint clean; unit and component 1,251 of 1,251 (94 files); build passes, 77.8 KB; e2e Chromium (shell, app, recording, dev, m4, date-fields, passkey) 57 of 57. Not run: Firefox, household, video, the layout audits.

**Third round, same day (your approval):** no record is hidden without notice any more. Every record carries `dataVersion` (2); at each load, records without it (from before 7.0.8, also from an old backup or an old device) are deleted as tombstones and Home says "Records from a version before 7.0.8 removed: n"; records from a newer version are kept and counted (D-18 point 4). Also: the last "back to normal" wording in 8 languages (`help.recordingText`, `det.recoveryOngoing`, `reports.extra.recoveryTimesHelp`); more than 12 profiles after a sync are all kept and shown with a note (`prof.over`); the M8 sign-off says the work is on `main`. Checks: format, typecheck, lint clean; 1,254 of 1,254 unit and component tests; build 77.8 KB; e2e Chromium (shell, app, recording, dev, m4, date-fields, passkey, household) 59 of 59. Not run: Firefox, video, the layout audits.

**On your phones:** the first time you open the new version, everything saved by the version now in production is deleted (it has no data version), and Home says how many records went. Make a CSV export or backup first if you want a copy; it will also be deleted if you restore it into the new version.

**Docs:** `ROADMAP.md` (A4, new A9, N0, N2, N3, N5, N6, N8, N10, N11, N12, N14, N15, N16, Part D/E, decisions, change log), `parity.md` (definitions section; F-101, F-102, F-110, F-205, F-301–F-306, F-312, F-314, F-315, F-402, F-403, F-501, F-705, F-1006; new F-1007), `extras.md` (what each extra needs and what happens otherwise; new X-109 AlarmKit, X-110 iOS 64-notification limit, X-408 Android timing), decisions D-18, D-19, D-20, `docs/plan/feature-checklist.md` (7.0.8 notes, F-1007), `docs/plan/STATUS.md`, `CLAUDE.md`.

## Session log
| Date | Machine | What |
|---|---|---|
| 2026-12-27 | Mac | N8 newer-version rule (your choice): an edit that would change or remove a value a newer version wrote details about is refused ("This was recorded by a newer version of the app. Update the app to edit it."), nothing written; the editor says when a seizure holds such values (`editor.md` Patch 10). 69 store and 16 unit tests, lint and Watch build pass. UI tests and audits not rerun |
| 2026-12-27 | Mac | N8 second code review (high): 10 findings fixed (gaps through warning signs, aura-only and unknown ends, stale extras in the merge, unreadable events/signs kept, edits refused when the seizure changed meanwhile, own findings keep areas, 168 h wheel limit, double taps); 44 proposed cases; 67 store and 15 unit tests pass. UI tests and audits not rerun |
| 2026-12-27 | Mac | N8 code review (high): 7 important and 3 minor findings fixed (replay keeps the person's changes, edits keep a newer version's data, gaps stay true after remove/move/swap, 168 h warning signs, Save Timing Only asks, detail reloads, ILAE names in 9 languages); 5 new proposed gap cases (43); editor unit tests. Kitchen sink removed at your request, its audits moved to Home. Full two-iPhone run and iPad not rerun |
| 2026-12-27 | Mac | N8 after your review: Title Case on Home; HH:MM:SS wheels for every time, Date and Time rows for the start; Aura plus Seizure After the Aura with the total (stored data unchanged); editor opens on Classification; Log Past Seizure in the audit. iPhone tests and audits pass; iPad and Watch build not rerun |
| 2026-12-27 | Mac | N8 built (8.0 to 8.6): editor spec and 38 proposed cases, model and store, editor screens, ways in; tests, audits (with narrow exemptions, see `N8-signoff.md`) and lint pass; not committed |
| 2026-12-26 | Mac | N8 plan drafted (`N8.md`): slices 8.0 to 8.6, four decisions; nothing built |
| 2026-12-26 | Mac | Threat-model questions answered one by one (D-24): locked card default kept, sealed-only hub, native app refuses pre-7.0.8 data, relay in its own repository, debug-only content logging, random Bonjour names, actions pinned by hash, PWA deprecated, Android skipped. Roadmap (current direction, A2, A5, A9, decisions list, changes table), threat model v1.1, CLAUDE.md, CONTRIBUTING.md, `apple.yml` updated |
| 2026-12-26 | Mac | N1 plan approved and built: `COPYING-EXCEPTION`, SPDX headers on the 7 Swift files, `TRADEMARKS.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `threat-model.md` v1, `README.md`, `.github/workflows/apple.yml`, `N1-signoff.md`. Build and both tests pass; lint after the header change and the workflow were not run. Also: bundle ids and App Store Connect record done, Critical Alerts request sent, workout-session question sent to Developer Support, Local Push Connectivity deferred to N16 |
| 2026-12-24 | Mac | Checked the whole project: deployment targets are iOS/watchOS 26 (the "iOS 18 / watchOS 11" in the 2026-12-15 row is history, superseded by D-22); 27.3 simulator runtimes installed (26.0 cancelled, see Open questions); app icons added (draft); build, tests on iPhone 17 (iOS 27.3), Watch build and lint all pass; next steps rewritten in detail |
| 2026-12-24 | Mac | `AuraTrack7-iOS` created locally (D-23): Apple project with its history, the plan documents, copies of translations and reference files with `scripts/sync-shared.sh`, Xcode user state untracked. Not on GitHub yet; nothing removed from the web repository |
| 2026-12-24 | Mac | Your seven answers recorded (D-22, D-23): household and Watch in the first release, minimum iOS/watchOS 26 (project and `AuraKit` updated), version 7.0.x, fallbacks accepted, iOS to get its own repository with copied shared files (not split yet) |
| 2026-12-24 | Mac | Roadmap moved to iOS first at your request (D-21, replaces D-15): Android deferred to Phase A, new iOS build order, `CLAUDE.md`, `parity.md`, `N0.md` updated |
| 2026-12-19 | Mac | `ios-requirements.md` written: every iOS feature and requirement (all PWA parity IDs and the Apple extras, plus new IOS- requirements for clinical rules, data, security, accessibility, performance and release), tiered P0 (MVP = PWA parity) / P1 / P2, with a build order and seven decisions for you. Draft for your review; nothing in the roadmap changed |
| 2026-12-26 | Mac | N3 built: `AuraModel`, `AuraRules`, `AuraCrypto`, `AuraStore`, `AuraReports` skeletons; tokens, components, kitchen sink, layout audit and `scripts/audit-matrix.sh`; widget extension target (added through Xcode); CI tests every package. The audit made us change dark-mode accent text and round-button colours. All tests pass on 7 simulators; nothing committed |
| 2026-12-26 | Mac | N2 completed except UI message strings: spec files `codes`, `data-model`, rules part 2 (ILAE 2025, dates, regimens, doses), `crypto`, `merge`, `csv`; 180 new vector cases (277 total, all `proposed`); crypto vectors from NIST/RFC standards and OpenSSL/Python cross-checks; `catalogue.json`; `Labels.xcstrings` (325 x 9); `N2-signoff.md`. Package tests and swift-format lint pass; nothing committed |
| 2026-12-15 | Mac | At your request the throwaway hello app (N0 slice 6a) is skipped: `AuraTrack7-Apple` starts as the real project. `AuraTrack7.xcodeproj` (iPhone/iPad app `eu.greymatter.auratrack7`, Watch app `.watchkitapp`, unit and UI test targets, shared scheme), local package `Packages/AuraKit`, `.swift-format`. Swift 6, strict concurrency complete, warnings as errors, iOS 18 / watchOS 11, version 7.0.8. Builds and tests pass on the iPhone 17 simulator (Xcode 27.2), Watch app builds, `swift-format lint --strict` clean. No team set yet, no app icon yet (`docs/brand/logo-mark.png` has an alpha channel; the App Store refuses that). Branch `n0/apple-app-skeleton`, not committed |
| 2026-12-14 | Mac | Mac set up as the Apple machine (Xcode 27.x, Swift 6.4.2; Node/pnpm and `xcode-select` pending on your side); Apple organisation enrolment reported done; hello app to be created in Xcode |
| 2026-11-03 | WSL | Discussion of the native apps; roadmap approved and written into `docs/AuraTrack7/` |
| 2026-11-03 | WSL | `N0.md` drafted; the six-folder move brought forward into N0 Part A, before the accounts |
| 2026-11-03 | WSL | N0 A1: coverage brought back over 90%, flaky CSV import test fixed, baseline recorded (session crashed once, resumed) |
| 2026-11-03 | WSL | N0 A2–A4: the move on branch `n0-move`, paths updated, all checks green; waiting for your commit and the Vercel preview |
| 2026-11-04 | WSL | Part A on `main` and in production; CI timing fix in a sync test |
| 2026-11-04 | WSL | D-16: the seizure type fills in the ILAE answers it settles (PWA editor + model rule); heading renamed in 9 languages. Then replaced by D-17: ILAE 2025 and seizure profiles (PWA M8 plan drafted; native N2, N4, N8) |
| 2026-11-06 | WSL | Version 7.0.8 (root, PWA, hub, tray, `version.ts`, hub `main.ts`); every "7.2" in code and docs is now 7.0.8, other versions written with three parts; the purge notice names no version |
| 2026-11-06 | WSL | Records from before 7.0.8 deleted at load with a notice (`dataVersion`); last wording, profile-limit and M8 sign-off fixes |
| 2026-11-06 | WSL | CI actions moved off Node 20 (GitHub's deprecation warning): `actions/checkout@v7`, `actions/setup-node@v7`, `pnpm/action-setup@v6` (pnpm 12 support since 6.1.0), `actions/upload-artifact@v7`; all run on Node 24. Not yet run in CI |
| 2026-11-06 | WSL | Second round: every superseded legacy item removed (ILAE 2017, plain-language type, 6.1 importer, legacy-optional fields, unused messages); bundle id approved |
| 2026-11-06 | WSL | Review of code and native plan against the PWA, then the fixes and doc updates (see "Review and fixes of 2026-11-06"); D-18, D-19, D-20 |
| 2026-11-04 | WSL | PWA M8 (D-17) built on `7.2.0---M8`: ILAE 2025 questions, seizure profiles, reports and CSV; all checks green (see `docs/plan/M8-signoff.md`) |

# N12d sign-off: the wellbeing check-in and the EEG diary, rebuilt

Built 2026-12-30 (Mac) from `N12d.md` with your answers D1 to D11. Committed (`512f40b`, fixes `c1299c4`).

## What was built
- **Catalogue 3** (both copies the same):
  - the 7-step scale `mood.scale.*` (−3 to 3, as Apple's State of Mind)
  - 9 feelings (D2)
  - 16 factors in 5 groups plus extras (D3)
  - 21 EEG entries in 5 groups, 5 of them moments (D7)
  - the old moods, factors and activities removed (D1)
  - `Labels.xcstrings`: 55 labels added, 118 removed, 7 changed; `codes.json` and `codes.md` follow
- **Records:**
  - `wellbeingEntry`: `moodCode` (a scale step), `feelings`, `factors`, `fromHealth`; no `intensity`
  - `eegSession.recorderOffsetSec`
  - `eegActivity`: kinds `activity`, `event` and `seizure_reference`, with `feelings`, `symptomCodes` and `eventButton`
  - spec: `data-model.md`, `rules.md` (Wellbeing 8 rules, EEG diary 10), `reports.md`, `csv.md`
- **Rules and vectors** (`proposed`):
  - `wellbeing.json`: 9 new cases (15 to 23)
  - `eeg.json`: 9 new cases (18 to 26): the timeline with lanes, edits, a moment never given a length, the recorder offset (nearest within 12 h), doses in a session
  - `settings.json`: `trackMenstrualCycle`, `healthPersonId`
- **Check-in:**
  - the scale is the only thing needed, and Save waits for it
  - feelings; factors by group
  - Missed Medication shown "From your doses" when there are scheduled medications (D6)
  - Period Today and PMS only for a person with Track Menstrual Cycle on (D4: in the set-up wizard and in Settings → Wellbeing; never sex or gender)
  - the overview shows the scale's spread, feelings, and factors beside seizure days
- **Apple Health (D5):**
  - read only: State of Mind and menstrual flow
  - Settings → Wellbeing → Read From Apple Health, for the one person whose Health data it is
  - a Health row on the Permissions page
  - fills in a new check-in only, marked "From Apple Health", and can be changed
  - `NSHealthShareUsageDescription` and the HealthKit entitlement added; nothing is written
- **EEG diary (D8 to D11):**
  - entries are moments or spans, with Still Going or 15/30/45/60 minutes; open entries end with Finished or when a new entry ends them
  - times can be changed later (It Has Ended, end and length)
  - Felt Something Unusual with the symptom picker and Event Button Pressed
  - doses come from the dose records
  - the optional recorder clock check, at the start or later
  - a drawn Swift Charts timeline: lanes for overlaps; 2 h, 6 h, 24 h or All; a tap opens the entry; the list below reads it all
  - Home card: Add an Entry, Felt Something Unusual, Finished
- **R-4 report:** the clock fact, the same timeline, and rows for entries, events, seizures and doses with recorder time. The wellbeing section shows the scale and the feelings. 15 new `rep.*` strings in 9 languages.
- **CSV:** new columns, listed in `csv.md`; the import reads `feelingCodes` and `fromHealth`.
- **Watch (D11):**
  - an EEG Diary row on the start screen while a session runs
  - the quick entries, and Felt Something Unusual (with a question about the event button)
  - sent with `transferUserInfo`; the iPhone takes each one once, by id, and only into a session that still exists

## Checks
| Check | Result |
|---|---|
| Package tests | AuraModel 4, AuraRules 56, AuraStore 128, AuraReports 11, AuraVectors 4 (with the lint): all pass |
| App unit tests (iPhone 17) | 78 pass |
| iPhone build-for-testing, Watch build | pass, no new warnings |
| `swift-format lint --strict` | clean |
| Whole app suite (iPhone 17, 2026-12-30, at your go) | 61 of 65 pass; all 9 `AuraWellbeingUITests` pass; the 4 failures are audit findings on earlier screens only (below) |

Story 5 (old PWA check-ins) is dropped by D1. Stories 7 and 8 test the parts the UI can reach reliably (the length, changing it, an entry added later). Moving a time on a wheel is covered by the store and rule tests. Updated with them:
- the audit anchors for check-in and the EEG session
- the Permissions test (Health row)
- the two N12 wellbeing and EEG UI tests, now replaced

The fake data for the check-in and EEG session screens adds Keppra with a missed or taken dose (`seedDosesPreview`).

## Found and fixed by the test run
- **The entry form and the check-in forgot a choice:** they filled themselves in on every appearance, so coming back from the "What Was Happening" list (or a factor's list) undid what was just chosen, and changing an entry lost the edits. They now fill in once.
- The Finished button in Still Going was under 44 points (now large).
- The EEG session's timeline is in its fourth section, not yet made when the screen opens: the tests and the audit now anchor on the clock row at the top.
- From the design pass (Home as a list):
  - Home's rows were still found under the recording screen, and the audit reported them overlapping it: the modifier hiding them does not reach a list's rows, so they are not drawn while the recording screen covers Home.
  - The Home trip card's identifier hid its Call button's own (now a container).
  - "Between Seizures" and the trip card are made only once scrolled to; the tests scroll.
  - Home's audits use the same "partially unsupported" exemption as the other list screens; the title test now skips contrast where text meets the tab bar's glass, as the layout audit does.
- The Care Circle update may need more than one QR code with the larger fake data; the test accepts "1 of n".

## Audit findings left open (not N12d; your rule: no chasing contrast)
- **"Contrast nearly passed"** on tinted buttons and section headers in the Care Circle, Trips, Reports, Restore, Import, Automatic Backup, Clear All, Questions and Travel Card ("Country") screens. They vary from run to run, and the same items were listed in earlier sign-offs.
- **"Contrast failed"** on the Home trip card's "Emergency Number: 112" (a bordered button, dark mode). It is worth a look by eye.
- **"Text clipped"** with no element named, on Questions for the Doctor and Automatic Backup. Already open since `N13-N15-signoff.md`.

## Needs you
1. **Your clinical adviser: D2 (feelings), D3 (factors), D7 (EEG list)** before beta.
2. **Native check of the new labels and report strings:** the non-English texts are model-drafted (`needs_review`).
3. **Device checks:**
   - HealthKit capability and signing (the entitlement is in the file; Xcode may want the capability added in Signing & Capabilities)
   - reading State of Mind and menstrual flow on a real iPhone
   - Watch quick entries reaching the iPhone
   - the timeline by touch and VoiceOver
4. **Known limits:**
   - The chart's legend uses the app's language, also in a report made in another language.
   - HealthKit never says whether reading was allowed, only that it was asked. Once asked, the Health row on the Permissions page shows "Asked" (blue, not the green "On"), with where to see or change it: the Settings app, Privacy and Security, Health, AuraTrack7.
5. A look by eye at the open audit findings above, then your commit.

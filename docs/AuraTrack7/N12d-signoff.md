# N12d sign-off: the wellbeing check-in and the EEG diary, rebuilt

Built 2026-12-30 (Mac) from `N12d.md` with your answers D1 to D11. Not committed.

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
| UI tests (`AuraWellbeingUITests`, 9 tests for stories 1–4 and 6–10) and the layout audit | **written, not run (your rule)** |

Story 5 (old PWA check-ins) is dropped by D1. Stories 7 and 8 test the parts the UI can reach reliably (the length, changing it, an entry added later). Moving a time on a wheel is covered by the store and rule tests. Updated with them:
- the audit anchors for check-in and the EEG session
- the Permissions test (Health row)
- the two N12 wellbeing and EEG UI tests, now replaced

The fake data for the check-in and EEG session screens adds Keppra with a missed or taken dose (`seedDosesPreview`).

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
5. **The batched UI run and audit, when you say so**, then your commit.

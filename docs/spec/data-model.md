# Data model: records, ids, stamps, versions

**Draft, 2026-12-26.** N2 slice 3. The field list is taken from the PWA's model schemas (read, not a dependency, D-25);
the Swift types in N3 follow this file. Settled rules: `CLAUDE.md` (D-18, D-24).

## Principles
1. **Medical data integrity first.** A record is never lost or silently changed. Corrections are new edits that keep history.
2. **One shape.** Every record has one shape. No field may be missing because an older record lacked it.
3. **Codes, not text.** See `codes.md`.
4. **Times are instants** (epoch milliseconds) **and the zone is kept** with the record where it matters
   (`timeZone`, an IANA name). Calendar days are local days (`rules.md#local-calendar-dates`).
5. **Ids are random UUIDs**, lower case. Records made by a CSV import get derived ids (`csv.md#ids-and-duplicates`).

## Every record
`id`, `careCircleId`, `patientId`, `deviceId`, `createdAt` (instant), `dataVersion`.

- **`dataVersion` is 2.** A record **without** `dataVersion` is from before 7.0.8. **The native app does not take such
  data in:** a file or backup holding it is **refused with a clear message before anything is written** (D-24).
  **The native app never deletes records on load.**
- **Forward compatibility.** A record of an **unknown type**, or one with a **value this version does not know**, is **kept,
  synced, backed up and counted on Home. Never dropped.** Fields this version does not know are kept as they are.
- **No silent hiding:** anything not shown is announced.

## Record types
| Type | Holds |
|---|---|
| `seizure` | `timeZone`; `phases` (start, auraEnd, seizureEnd, recoveryEnd, each with an instant and a `source`: `timed`, `edited`, `entered-later` or, for Start only, `detected` (an estimated onset, approximate, `detection.md`; *proposed 2026-12-29, N9*)); `status` (`in_progress`, `recorded`, `complete`); `ilae2025` (answers, `rules.md`); `profile` (snapshot: id and name then); `symptoms` (code, places, direction, phase, order, moment); `spread` (where it started and how it spread, *N8c*); `afterFindings`; `prodromeSecondsBefore` (0 to one week); `quickNotes`; `triggerCodes`; `notes`; `video` (null, or `fileName`, `deviceId`, `startMs`, `durationSec`; the file goes only to devices that may hold it, `recording.md#video`, *N13, N16b*); `recordedWhileLocked`; `recordedOnWatch` (timed on the Apple Watch; *proposed 2026-12-28, N9 part 1*); `cancelled`; `recoveryOngoing`; `isManualEntry`; `isEmergencyStop` (ended by the 12-minute rule); `recordedBy` (`self` or `carer`); `eegSessionId`; `place` (null, or `lat`, `lon`, `accuracyM` where the recording started, only when the Care Circle's `alertLocation` is on; *proposed 2026-12-29, N17*); `heartRate` (null, or `source` `watch` and `samples` of `[seconds from Start, beats per minute]` read during a Watch recording; *proposed 2026-12-29, N9*; set only by the patient's own watch, D-35); `combinedInto` (on a tombstone only: the id of the record it was combined into, Recorded Twice, D-35, *proposed 2027-01-02*) |
| `interictalEvent` | A symptom between seizures: `occurredAt`, `timeZone`, `symptomCode`, `places`, `direction`, `notes`, `recordedBy` |
| `symptomSet` | A named set of symptoms for quick choosing |
| `seizureProfile` | `name`, ILAE answers it pre-fills, `signs` (code, phase, and the usual `places` and `direction`, *N8c*), `spread` (the usual start and path, *N8c*), `position` (at most 12; 3 shown in a row) |
| `medication` | The regimen (`rules.md`) plus `isRescue`, `showInEmergency`, `reminderEnabled`, `active`, `startedAt`, `stoppedAt` |
| `medicationChange` | Append-only: `medicationId`, `type` (`started`, `changed`, `stopped`, `correction`), `effectiveAt`, `recordedAt`, `from`, `to`, `changedFields`, `note`, `isBaseline` |
| `doseLog` | `medicationId`, `scheduledTime`, `scheduledDay` (the slot's local day, `YYYY-MM-DD`; null for an extra dose; *proposed 2026-12-28*), `takenAt`, `status` (`taken`, `early`, `assumed`, `late`, `missed`; `early` *proposed 2026-12-28*), `note`, `doseSnapshot`, `unitSnapshot` |
| `medicationSupply` | `medicationId`, `kind` (`box`, `count`), `at`, `count` (pieces, or ml), `strength` (per piece, or null), `strengthUnit`, `piece` (`tablet`, `capsule`, `sachet`, `ml`, `piece`), `note`; changed or deleted only for a mistake (`rules.md#medication-supply`; *proposed 2026-12-28*) |
| `patient` | `name`, `dateOfBirth`, `color`, `bodyFigure` (`figure_1` or `figure_2`, the figure on the 3D map; never a sex or gender; *N8c*) |
| `wellbeingEntry` | `recordedAt`, `dayKey` (local day), `moodCode` (a step of the seven-step scale), `feelings` (codes), `factors`, `notes`, `fromHealth` (what was read from Apple Health: `moodCode`, factor codes); *N12d, 2026-12-30* |
| `eegSession` / `eegActivity` | The EEG diary: times, `durationPreset`, `status`, `recorderOffsetSec` (null when the clock was not checked); entries with `kind` (`activity`, `event`, `seizure_reference`), `activityCode`, `customText`, `moodCode` (scale step) and `feelings`, `startTime`, `endTime` (optional), `durationSec`, `linkedSeizureId`, `symptomCodes` and `eventButton` (events); *N12d, 2026-12-30* |
| `setting` | `scope` (`device`, `patient`, `careCircle`), `key`, `value` |
| `customCode` | `kind`, `code`, `label`, `parentCode` (`codes.md`); circle-wide, no `patientId` (`sharing.md` rule 1) |
| `doctorQuestion` | A question for the doctor (D-26): `patientId`, `text` (1 to 500 characters), `createdAt`, `answeredAt` (null while open); backed up and merged like any record (*proposed 2026-12-28, N14*) |
| `trip` | A planned stay abroad (N12.15, `rules.md#trips`): `patientId`, `country` (ISO 3166-1 alpha-2), `firstDay`, `lastDay` (`YYYY-MM-DD`), `language` (a language code, or empty for the country's main one), `translation` (null, or the prepared card: `language`, `madeAt`, `heading`, `parts` of `id`, `title`, `text`, `translatedTitle`, `translatedText`), `createdAt`; backed up and merged like any record |
| `careCircle` | The Care Circle (`sync.md`): `relayOn`, `alertLocation`, `namesInAlerts` (all off unless chosen) (*proposed 2026-12-29, N16*) |
| `careCircleDevice` | A device of the Care Circle (`sync.md`): `name`, `platform`, `agreementKey`, `signingKey`, `state` (`active`, `removed`; removed wins), `follows`, `alerts`, `pushAddress`, `pushSecret`, `criticalAlerts`, `addedBy` (*proposed 2026-12-29, N16*) |
| `careCircleKey` | An epoch's Care Circle key sealed to one device (`sync.md` rule 9): `epoch`, `deviceId`, `sealed` (*proposed 2026-12-29, N16*) |
| `careState` | Who cares for a patient and who decides (`care-circle.md` rules 6–14): id = `<patientId>:<seq>`, one record per change, a numbered chain; `state` (`patientId`, `seq`, `canConsent`, `caregivers` (person ids), `undoable`, `sharesReports`, `confirmed`, `inPerson`, `signedBy` (device), `signedAt`, `cosign` (null, or `by`, `signature`), `signature`); circle-wide (*proposed 2026-12-31, N16c*) |
| `personDevices` | The devices a person uses (`care-circle.md` rules 15–18): id = `<personId>:<seq>`, a numbered chain; `state` (`personId`, `seq`, `devices`, `emergency` (this patient's emergency phones), `signedBy`, `signedAt`, `signature`); circle-wide (*proposed 2026-12-31, N16c*) |
| `caregiver` | A person with the role Caregiver (`care-circle.md` rules 1, 5): id = the person's id, `name`, `phone` (empty or the number the emergency plans call, D-35, *proposed 2027-01-02, N16d*); a person with both roles has a `patient` and a `caregiver` record with the same id; goes where rule 5 says (*proposed 2026-12-31, N16c*) |
| `careRequest` | A change waiting for a second caregiver (`care-circle.md` rules 11, 12): `patientId`, `kind` (`unlink`, `deletePatient`), `target`, `proposed` (the signed care state for `unlink`, else null), `by` (person id), `at` (*proposed 2026-12-31, N16c*) |
| `careLog` | The patient's care log (`care-circle.md` rule 8): `patientId`, `kind` (`link`, `unlink`, `consent`, `undo`, `export`, `inPerson`, `delete`), `by` (person id), `at`, `detail` (codes and ids only) (*proposed 2026-12-31, N16c*) |
| `detectionEvent` | A detection on the Watch (`detection.md`, debug builds only until approval): `at`, `onsetAt`, `outcome` (`cancelled`, `recorded`), `recordingId`, `patientId`, `detector` (version) (*proposed 2026-12-29, N9*) |
| `changeLog` | Append-only audit trail: `stamp`, `at`, `recordType`, `recordId`, `kind` (`create`, `update`, `delete`, `import`), `fields` |
| tombstone | `recordType`, `recordId`, `deletedAt` (stamp), `deviceId`: a deletion is final (`merge.md`) |

Rules:
1. A seizure's `phases.start` always exists. The three other marks may be absent. Lengths are in `rules.md`.
2. A seizure with `isEmergencyStop` has no `seizureEnd` (the end is unknown, `recording.md`).
3. `medicationChange` is never edited; a mistake is fixed with a `correction`.
4. A `doseLog` made by the app for a dose never logged is `missed` or `assumed` and carries the dose and unit as they were then.

## Canonical JSON
For comparing and counting, values are written with **keys sorted** and no extra spaces (`merge.md`, `stableStringify`).
Stored and exported files may be pretty-printed; only comparison uses the sorted form.

## Crash recovery and Log past seizure
*Proposed here; the exact steps are part of N5 and get their vectors then.*
1. **Every event is saved as it happens** so the recording can be rebuilt after a crash. On launch, any seizure
   with status `in_progress` is rebuilt into a session by replaying its saved events with `reduce`, then `settle`
   (`recording.md`) ends it at once if the 12 minutes have already passed. Nothing is invented.
2. **Log past seizure** makes a record with `isManualEntry` true. Each time the person types gets source
   `entered-later`; status is `recorded` until the person has looked at the details, then `complete`.
   Times may be in the past and never in the future.

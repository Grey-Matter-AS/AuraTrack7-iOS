# Rules: emergency plan, lengths, clusters, ILAE 2025, dates, regimens, doses, settings, wellbeing and the EEG diary

**Draft, 2026-12-26.** `rules.md` (N2 slice 4). Part 1: emergency plan, lengths, clusters.
Part 2: ILAE 2025, local dates, regimen history and doses. The recording engine is in
`recording.md`.

The clinical numbers here are the settled ones in `CLAUDE.md`; this file restates them and
never changes them. The vectors are `rules-emergency.json`, `rules-length.json` and
`rules-cluster.json` (format: `README.md`). Where this file differs from, or deliberately keeps, what
the PWA did, it says so under **Decided points** (R1 to R3, decided 2026-12-26).

All times are instants (epoch milliseconds in the app). Lengths are whole seconds. "Round" means
round half up (0.5 goes up); a length is never negative.

## Emergency settings
Three settings make the emergency plan. A user may change them; the plan is always read from the
clamped values.

| Setting | Default | Limits (inclusive) |
|---|---|---|
| `emergencyAlertMinutes` | 5 | 1 to 11 |
| `clusterMinCount` | 3 | 2 to 20 |
| `clusterWindowMinutes` | 8 | 1 to 10,080 (one week) |

Rules:
1. A missing setting uses its default.
2. A value outside the limits is moved to the nearest limit (never rejected, never wrapped).
3. The alert time is limited to 11 minutes so it always stays below the 12-minute auto-stop.
4. The plan has: `alertSec` = `emergencyAlertMinutes` × 60; `warnSec` = `alertSec` − 60 (never below 0),
   the one-minute-earlier warning; `clusterWindowMs` = `clusterWindowMinutes` × 60,000.

## Recording state by elapsed time
`elapsedSec` is the whole seconds since Start (a partial second does not count). The state is:

| Elapsed | State |
|---|---|
| 720 s or more | `auto_stop` |
| `alertSec` or more | `alert` |
| `warnSec` or more | `warning` |
| otherwise | `recording` |

Rules:
1. The alert is counted **from Start**, an aura included (settled rule). It does not restart at the
   end of an aura.
2. The tests are inclusive: at exactly 300 s (default plan) the state is `alert`; at exactly 720 s it is
   `auto_stop`.
3. With the shortest alert time (1 minute) `warnSec` is 0, so the state is `warning` from the first second.
4. The state only describes a seizure that has not ended. Once the seizure has ended, the
   recording screen shows recovery and no alert (see `recording.md`).

## Lengths
From the marks of a record: `start`, `auraEnd`, `seizureEnd`, `recoveryEnd` (each may be absent except
`start`).

| Length | From | To | Absent when |
|---|---|---|---|
| **Seizure length** | `start` | `seizureEnd` | `seizureEnd` is absent |
| Aura | `start` | `auraEnd` | no aura end |
| Recovery | `seizureEnd` | `recoveryEnd` | either is absent |
| Seizure phase (breakdown only) | `auraEnd`, or `start` if none | `seizureEnd` | `seizureEnd` is absent |
| Total | `start` | `recoveryEnd`, else `seizureEnd` | both absent |

Rules:
1. **The seizure length is from Start to the end of the seizure. An aura is part of it. Recovery is never counted.** It is the number shown on every screen and report.
2. The seizure phase is a breakdown only and is never called the seizure length.
3. A length is the difference in milliseconds divided by 1000 and **rounded**, and never below 0.
4. A length is `null` (unknown), not 0, when an end is missing. Nothing is guessed.

## Long seizure
A record is **long** when its seizure length is `alertSec` or more, **or** the 12-minute auto-stop ended it
(`isEmergencyStop`; the end is then unknown, but the seizure ran past the alert).

## Cluster
For each seizure the **cluster count** is the most seizures (itself included) that fit in one window of
the plan's length while also containing this seizure. A window is measured **from the first start to
the last start** in it, and **both ends are inclusive**: starts exactly one window apart fit.

Rules:
1. Only start times are used. Order of the input does not matter; seizures with the same start all count.
2. Chains do not add up: starts at 0, 5, 10 and 15 minutes with an 8-minute window never hold more than two
   (10 minutes from first to last would not fit).
3. A seizure is part of a **cluster** when its count is at least `clusterMinCount`.
4. The count for a seizure is at least 1 (itself).
5. The rule is the settled one (D-19): "3 in 8 minutes" means three starts no more than 8 minutes
   apart from first to last. Starts at 0, 7 and 14 minutes are **not** a cluster; 0, 4 and 8 are.
6. **One seizure recorded twice counts once (D-35, *proposed 2027-01-02*).** Seizures are counted per
   person. Records of the same person whose times overlap are one seizure: a record joins another when
   its Start is **before** the latest known end of the records already joined (a Start at the very
   second another ended is a new seizure). A record's end is its last mark; a recording still running
   ends at the 12-minute stop at the latest; a record with no known end takes no later record in.
   Every record of the group gets the group's count, measured from the group's earliest Start.
7. **The warning at Start** counts this person's earlier records only. A record still running at this
   Start (the same seizure started on another device) does not count; earlier overlapping records count
   once; a record with no known end counts as before.

## Danger flags
A record has the flag `long_duration` when it is long, and `cluster` when its cluster count is at least
`clusterMinCount`. Flags are in that order. The count is reported only when the record is part of a
cluster (otherwise 0).

## Cluster warning at Start
When a recording is started, `previousStarts` are the start instants of the seizures already saved.
The recording screen warns at once if, counting this new recording, the number of seizures whose start
is within `clusterWindowMs` of now reaches `clusterMinCount`.
1. The count is 1 (this recording) plus the previous starts that are not in the future and not more than
   `clusterWindowMs` before now (inclusive).
2. `warn` is true when the count is at least `clusterMinCount`.

## Decided points (2026-12-26, by you: "as recommended")
**R1. Seizure length when `seizureEnd` is missing but `recoveryEnd` is present: the length is `null`.**
The PWA fell back to `recoveryEnd`, which counts recovery as part of the seizure and breaks the settled
rule: a 2-minute seizure with 10 minutes of recovery would read as 12 minutes. In the app's own recordings
the shape cannot occur (Back to normal always sets the end of the seizure), so this only matters for
damaged or imported data. A blank cannot mislead a clinician; a wrong number can. Vector `rules-length-007`.

**R2. A stored length rounds to the nearest second (half up); the live timer rounds down.** A seizure
of 299.6 s is stored as 300 s and flagged long, although the live alert had not yet fired. Kept on purpose:
a report that shows 5:00 must flag the seizure as long, and the difference errs on the side of caution.
Vectors `rules-length-004` to `-006` and `-015`.

**R3. The window edges are inclusive.** Starts exactly one window apart count as a cluster (0 and 480
seconds in an 8-minute window; 0, 4 and 8 minutes is a cluster). A borderline pattern raises the warning;
the cost of being inclusive is an occasional extra warning, while a missed one could matter in an emergency.
Vectors `rules-cluster-002`, `-003`, `-009`, `-010`, `-016`, `-017`.

None of the three changes a settled rule in `CLAUDE.md`. **To confirm with your clinical adviser:** that the
5-minute line, the cluster definition and the way recovery is counted match how your neurologist wants
them reported (cluster definitions vary between clinics; the app lets each person set their own count
and window).

# Part 2

## ILAE 2025 classification
The basic version of the ILAE 2025 classification (Beniczky et al., Epilepsia 2025; D-17) is the only
classification. The **answers are stored** (`class`, `recall`, `responsive`, `bilateralTonicClonic`,
`observable`, `generalized`); the type and every other word is **worked out from them**, so the
editor, History and reports always agree. Vectors: `rules-ilae.json`.

Answers: `class` is `focal`, `generalized`, `unknown` or `null` (not answered). `recall`, `responsive`,
`bilateralTonicClonic`, `observable` are `yes`, `no`, `unknown` or `null`. `generalized` is one of the kinds in
`codes.md` (`absence`, `typical_absence`, `tonic_clonic`, and so on) or `null`.

1. **Consciousness** is `impaired` if `recall` is `no` or `responsive` is `no`; `preserved` only if both are `yes`;
   otherwise unknown (`null`). Impaired wins over preserved.
2. **Type.** In this order:
   1. `class` generalized: `g.<kind>` if a kind is answered, else `generalized`.
   2. `class` null: no type (not classified).
   3. `bilateralTonicClonic` is `yes`: `focal_to_bilateral_tonic_clonic` for focal, `unknown_bilateral_tonic_clonic` for unknown.
   4. Consciousness known: `<class>_preserved_consciousness` or `<class>_impaired_consciousness`.
   5. Otherwise the class alone (`focal` or `unknown`).
3. **Observable manifestations.** Generalized or not classified: no answer (`null`). Impaired consciousness or
   bilateral tonic-clonic: `yes` by definition. Otherwise the answer given.
4. **Which questions apply** (the others are hidden and **their answers are not saved**):
   `recall`, `responsive`, `bilateralTonicClonic`: class focal or unknown. `observable`: focal or unknown, consciousness
   not impaired and not bilateral tonic-clonic. `generalized`: class generalized.
5. **Saving.** An answer to a question that does not apply is set to `null`. If every answer is `null`, the whole
   `ilae2025` is `null`.
6. **Aura-like.** A focal seizure with preserved consciousness and observable `no`. Its editor has no During tab.
7. **Switching profile.** A seizure profile can pre-answer some questions. When the chosen profile changes
   from `from` to `to` (either may be none): each answer `to` sets is set; an answer `from` set that `to` leaves open
   is cleared **only if nobody changed it since**; answers given by hand are kept.

A profile is a saved set of answers plus a name (at most 12 profiles, 3 shown in a row). A saved seizure keeps a
**snapshot** of the profile it was chosen from (`id` and `name` at that time), so renaming or deleting the profile
never changes an old record.

## Local calendar dates
A calendar day is always the **local day in the time zone in force**, never the UTC day. A record keeps its
`timeZone` (an IANA name) when it has one; reports use the viewer's zone for days.

1. `dateKey(instant, zone)` is `YYYY-MM-DD` of the local day; `monthKey` is its first 7 characters.
2. A date text `YYYY-MM-DD` is read as **local midnight**, never as UTC. Anything else is invalid.
3. The start of a day is local 00:00; the end is the last millisecond before the next day's start.
4. The next day is the next calendar day's start. **Never add 24 hours**: the day the clocks change is 23 or 25 hours.
5. Near midnight the local date can differ from the UTC date; the local date is the right one.
6. File names use the local date.

## Regimen history
A **regimen** is the clinically relevant part of a medication: `name`, `activeIngredient`, `form`, `dose`, `unit`,
`slotDoses` (a dose per time), `slotUnits`, `frequency`, `scheduledTimes`, `scheduledDays` (0 = Sunday to 6 = Saturday).
Every confirmed change stores the whole regimen before (`from`) and after (`to`) as an append-only change record
(`type`: `started`, `changed`, `stopped`, `correction`). Vectors: `rules-regimen.json`.

1. **Default times** by frequency: `OD` 08:00; `BD` 08:00, 20:00; `TDS` 08:00, 14:00, 20:00;
   `QDS` 08:00, 12:00, 16:00, 20:00; `PRN` none. Days default to all seven.
2. **Slot dose** is the slot's own dose if set, else the medication's dose. **Slot unit** likewise.
3. **Daily total** is per unit, and doses in different units are never added together. A PRN medicine has none. Sums
   round to 3 decimals.
4. **What changed** (`diffRegimen`): the fields that differ, in this order: `name`, `activeIngredient`
   (ignoring upper/lower case), `form`, `unit`, `frequency`, then `slotDose:<time>` for each time both regimens share
   (or `dose` when none are shared, or PRN), `slotUnit:<time>` where either side set a unit, `scheduledTimes`,
   `scheduledDays` (lists compare as sets).
5. **Regimen in force at an instant** (`regimenAt`), changes ordered by `effectiveAt` then `recordedAt`:
   1. No change records: the current medication if active and started by then, else none.
   2. Before the first record: none if it is `started` (or before `startedAt`); otherwise the first record's `from`.
   3. Else the latest record effective at or before then: `stopped` gives none; the **last** record gives the live
      medication (if active); an earlier one gives its `to`.

## Scheduled doses and their status
Vectors: `rules-doses.json`.

1. **Status of a logged dose.** Never logged: `missed`. Logged **more than 12 hours before** its slot: `early`
   (*proposed 2026-12-28*). Otherwise, logged **up to 90 minutes after** its slot (inclusive): `taken`. After that:
   `late`.
2. **Scheduled for a day.** Active, not rescue, not PRN, and the weekday listed (no days, or all seven, is daily).
   Each slot uses the regimen in force **at that slot's time**: a change effective from the 20:00 dose leaves
   the same day's 08:00 dose on the old regimen. Doses are in time order.
3. **Which day a log belongs to** (*proposed 2026-12-28*, `medications-058` to `066`): its stored `scheduledDay`.
   Every log the app writes for a scheduled dose stores the day of the slot it stands for (the day on the list it
   was ticked from, the reminder's day, or the day being filled in), so changing when it was taken, marking a missed
   dose taken late, or an edit in Dose History never moves it to another day. Only a log without a stored day is
   placed by `slotDay`: the day whose slot is nearest to when it was taken (a 23:00 dose taken at 00:20 belongs to
   the evening before).
   **Asking first.** Marking a dose more than **12 hours** from its slot, either way, asks before saving
   (`isFar`; exactly 12 hours does not ask). The log is saved for the slot's own day, at the time it was marked.
4. **Filling in doses never logged** (`planMissedDoses`, a pure plan; the store writes it once). A scheduled dose is
   due once its 90 minutes have passed (a slot exactly 90 minutes old is due). For each due dose with no log for that medicine, time and day: add a log with status `missed`, or `assumed`
   when "assume taken" is on, at the slot time, with the dose and unit then. Without "assume taken" only **today** is
   filled. With it, days are filled back to the day it was switched on, at most **31 days**.

   The cut-off is `now − 90 minutes`; a dose whose slot is **later than** the cut-off is skipped.

## Changing a medication
*Proposed 2026-12-27 (N11), from the PWA's `planMedicationChange`. Vectors: `medications.json` (`proposed`).*

A medicine is never rewritten silently: every confirmed change writes the medicine **and** an append-only change record
(`data-model.md`) holding the whole regimen before (`from`) and after (`to`). A stopped medicine is kept.

1. **Not in the future.** A change effective more than **5 minutes** after it is recorded is refused (`future`).
2. **Stopped.** Refused when there is no medicine or it is already stopped (`already_stopped`). Otherwise the medicine
   becomes `active: false`, `stoppedAt` = the effective time; the record has `from` = the regimen, `to` = none, no
   changed fields.
3. For every other type the name (trimmed) must not be empty (`name_empty`), and a medicine on a schedule (not `PRN`)
   needs at least one time (`no_times`). The stored name is trimmed.
4. **Started.** Refused when the medicine is still taken (`not_stopped`). A **new** medicine is created active, with
   `startedAt` = the effective time and no `stoppedAt`. A **stopped** one is **taken up again**: the same medicine, active
   again, `startedAt` = the effective time, `stoppedAt` cleared, with its earlier history kept. The record has
   `from` = none, `to` = the regimen.
5. **Changed** or **correction** (something entered wrongly). Refused without a medicine (`no_change`). The changed
   fields are `RegimenRules.diff` (`#regimen-history` 4); when there are none and no flag (`isRescue`, `showInEmergency`,
   `reminderEnabled`) changed either, it is refused (`no_change`). `active`, `startedAt` and `stoppedAt` stay as they are.
6. The note is kept up to 5000 characters. `isBaseline` is false for every change made in the app.
7. **Renaming** a medicine asks why. A **typo** is a `correction`; a **brand** name is a `changed`; a **different
   medicine** is not a rename: the old one is stopped and a new one started, both effective now, each with its own history.

## Checking a dose
Proposed 2026-12-28 (N12, at the owner's request). Before a medicine is saved, the form asks about doses that are
likely typing slips. It is a question, never a block, and it never says what a dose should be.

1. **Limit.** A dose over the broad limit for its unit, at one time: 10,000 mg, 10 g, 10,000,000 mcg, 100 ml,
   100,000 IU. Exactly the limit passes. Other units have no limit.
2. **Big change.** For a change, a time whose dose until now was more than 0 in the same unit: a new dose more than 3
   times it, or under a third of it, is asked about (0 included). Exactly 3 times, or exactly a third, passes. A time
   with no dose until now, or a dose in another unit, is checked against the limit only.
3. A dose over the limit is asked about as over the limit, not as a change.
4. A "when needed" medicine has one dose; it is compared with its dose until now if that was also "when needed" in the
   same unit.
5. The flagged doses come in time order, in one question.
6. The question (wording approved 2026-12-28): title "Check the Dose at 08:00" (one dose; "Check the Dose" for "when
   needed") or "Check These Doses"; for a change "You entered 6000 mg. Until now it was 600 mg."; over the limit "You
   entered 600 500 mg for one dose. This is a very large number for a single dose, so it may be a typing mistake.";
   then "If this is the new prescribed dose, save it. If it is a typing mistake, correct it." Buttons: **Correct the
   Dose** (default; back to the first flagged dose) and **Save as Entered**. No number on a button.

## The day's doses
*Proposed 2026-12-27 (N11), from the PWA's `dosePanel`, `takenDose`, `extraDose`, `doseGrid` and `adherence`.*

1. **Rows of a day.** The doses scheduled that day (`#scheduled-doses-and-their-status` 2), in time order. A row's log is
   the first log of the same medicine and time whose slot day (`#scheduled-doses-and-their-status` 3) is that day. Its
   state is the log's status; without a log, `due` once the slot has come (slot ≤ now), else `upcoming`.
2. **Marking taken** writes a log at the moment it is marked: status by `#scheduled-doses-and-their-status` 1
   (`taken`, or `late` more than 90 minutes after the slot), with the dose and unit of the row.
3. **An extra dose** (rescue medicine, or a dose outside the schedule) has no scheduled time and status `taken`. Its
   amount is the one given, or the medicine's dose when none is given; the unit is the medicine's.
4. **Dose History** lists the days from the newest back to the oldest, each with its rows. It includes **stopped**
   medicines, so their doses before the stop still show; the regimen in force decides (`#regimen-history` 5).
5. **Adherence** counts taken, late, assumed and missed per medicine; extra doses are not counted.

## Dose reminders
*Proposed 2026-12-27 (N11). The PWA reminds inside the open app only; the native app schedules them ahead.*

1. **Reminded doses**: scheduled doses of active medicines with reminders on, **after now**, not logged yet (a dose taken
   early is not reminded).
2. **One reminder per time and person**: doses of the same person at the same instant share one reminder, which names
   no medicine (it says the time and how many).
3. **The rolling schedule**: the next reminders in time order over the coming **7 days**, at most **24** (iOS keeps 64
   pending notifications; the rest stay free for the recording's alerts and other reminders). It is worked out again on
   opening the app and after every change.
4. **Taken** from a reminder logs each of its doses that is still not logged, as in "The day's doses" 2, at the moment
   it is tapped. **Snooze** reminds again 10 minutes later, once, and not after the 90 minutes.

## Medication supply
*Proposed 2026-12-28 (N11b, your answers: "boxes with count and strength, counted in mg, days left, halves and quarters
shown, mixed box sizes and strengths fine, correct the count any time"; entries editable, a supply can start part-way
through a box).* Records: `medicationSupply` (`data-model.md`).

1. **Entries.** A `box` adds what a box holds: `count` pieces (tablets, capsules, sachets; or ml for a liquid) of
   `strength` `strengthUnit` each. A box already opened adds what is left in it. A `count` says how much is there now
   and the supply starts again from it; it is also how a supply starts part-way through a box. An entry can be changed
   or deleted for a mistake (change log, tombstone); nothing else is changed by the app.
2. **Counted in the medication itself.** An entry's amount is `count × strength`, in the base of its kind: mass in mg
   (1 mcg = 0.001 mg, 1 g = 1000 mg), volume in ml, IU in IU. Without a strength only ml pieces count (a liquid dosed
   in ml). An entry of another kind than the medication's unit, or of a kind this version does not know, is **not
   counted and is listed** ("1 entry could not be counted"), never dropped.
3. **The amount now.** Entries in time order (ties by id). From the last `count` (or the first entry when there is
   none): that entry and every later one add their amount; every dose log of the medication marked `taken`, `early` or
   `late` **after** that moment subtracts its dose snapshot (in its unit snapshot; the medication's dose and unit when
   missing). `assumed` and `missed` doses subtract nothing. Rounded to 3 decimals.
4. **Below zero** (more marked taken than counted) is shown as none left with "Count again"; the number is kept.
5. **Pieces.** While every entry since the last count has the same piece and strength, the amount is also shown in
   pieces (amount ÷ strength, to 2 decimals). With mixed strengths only the days are shown.
6. **A dose in pieces.** Dose ÷ strength in one kind: a 125 mg dose from 250 mg tablets is ½ tablet. Shown as ¼, ½, ¾,
   1, 1¼ and so on, or the number to 2 decimals otherwise.
7. **Days left.** The daily use is the sum of the scheduled times' doses (in one kind), times the share of the week's
   days when days are chosen (3 days a week is 3/7). Days left = amount ÷ daily use, rounded down, never below 0. A
   "when needed" medication has no days left, only the amount.
8. **Low and the reminder.** Setting `supplyReminderDays` (per person, 0 to 60, default 7; 0 is off). Low when days
   left ≤ that number: Home and the medication show "Running Low". The reminder is a notification at 09:00 local on the
   day the days left first reach the number, naming no medication ("A medication is running low."); none when already
   low (it is shown at once), off or "when needed". Worked out again after every change.

## Settings
*Proposed 2026-12-28 (N12), from the PWA's `schemas/settings.ts` and `app/settings.ts`. Cases: `settings.json`.*

1. **A setting is a record** of type `setting`: `patientId`, `deviceId`, `scope`, `key` and `value`. Settings back up
   with everything else and, from N16, sync.
2. **Each key has a scope**, which decides whose records count:
   - **patient**: the person's own records (`patientId`): the emergency plan's three keys (each person's own since
     2026-12-31: one person's seizures may be focal, another's tonic-clonic), quick-note labels, wellbeing and the EEG diary
     on or off, the wellbeing factors, the carer, the neurologist and the report's options;
   - **device**: this device's records only (`deviceId`): theme, page size, the widget, haptics, reminders, the
     backup reminder, the app lock, the recording screen (`recordingMode`) and who uses the device outside a Care
     Circle (`selfPatient`). *(A departure: the PWA reads any device's.)*
   - **Care Circle**: any record, whoever and wherever it was written: no key uses it now.

   The key decides, not the record's `scope` field, so a plan the PWA wrote as `device` still counts for its person.
   *(A departure: the PWA has one plan for everyone.)* The screens show and use the chosen person's plan.
3. **The newest record counts**: the one written last (the value's stamp), the id breaking ties. When its value is
   not allowed for the key, the **default** is used, not an older value. A bad stored value never breaks a screen.
4. **Allowed values**: each key's kind (yes or no, a whole number in its range, a choice, text up to a length).
   Quick-note labels: at most 8, each 1 to 24 characters. Wellbeing factors: each with a code and a type of
   `boolean`, `scale` or `number`. A reminder time is `HH:MM`. The plan's keys take any whole number; the plan clamps it
   (`#emergency-settings`).
5. **Defaults**: theme System *(the PWA's is Dark)*, page size 20, Recording Mode Simple, alert 5 minutes, cluster 3
   in 8 minutes, wellbeing and the EEG diary off, no quick-note labels, backup reminder on every 30 days, wellbeing
   reminder 20:00, app lock on after 60 seconds, the report includes the date of birth, video while locked off
   (`lockedVideo`, N13), automatic backup off, daily, keeping 7 (`autoBackup*`, device, N15; `backup.md`).
6. **Unknown keys** are kept on their records, backed up and synced, and not read.
7. **Changing a setting** changes the record that counts for this person and device (3), or makes a new one when
   there is none.
8. **Not shown on this app**: the PWA's font size, language, date, time and duration formats. The system's settings
   decide; their stored values are kept untouched.

## Emergency plan content
*Proposed 2026-12-28 (N12.13, decision 14 and D-26). Cases: `settings.json` 029 onwards.*

The emergency plan's clinical rules stay `#emergency-settings`, per person like its **content**. The content is per person: the
doctor's written instructions as the family typed them. The app adds no advice of its own and never suggests a
dose, a time to give medication or when to call.

| Setting | Scope | Default | Allowed |
|---|---|---|---|
| `planFirstAid` | patient | empty | text up to 1,000 characters |
| `planRescueInstructions` | patient | empty | text up to 500 |
| `planCallWhen` | patient | empty | text up to 500 |
| `planEmergencyNumber` | patient | empty | empty, or up to 20 of `0-9 + - ( )` and space, with a digit |
| `planReviewedOn` | patient | empty | empty, or a real day `YYYY-MM-DD` |
| `planContacts` | patient | `[]` | at most 3 objects `{name, phone, caregiverId}`, name 1 to 120, phone 1 to 40 characters, `caregiverId` absent or 1 to 120 characters (D-35) |
| `planOnLockScreen` | device | no | yes or no |

Rules:
1. A value that is not allowed gives the default (`#settings` 3); a bad contact list gives no contacts, never part
   of one.
2. **The number to call** is `planEmergencyNumber`, or when empty the **region's medical emergency number**: a
   country's own medical number where it has one (Norway 113, France 15, Italy 118, Austria and Switzerland 144,
   the UK 999, the US and Canada 911, Australia 000, New Zealand 111), 112 for the other listed European
   countries, and 112 for any region not listed. Shown as "From Your Region" until a number is entered. N12.15
   extends the list beyond Europe (`trips.json`, op `number`); every entry is `proposed` until checked against an
   official source, and the list is checked again in the clinical review.
3. **Contacts** (D-35, *proposed 2027-01-02, N16d*) are at most 3, each either a Caregiver chosen from the Care
   Circle (`caregiverId`, with the name and number copied when chosen) or a contact copied from the phone's
   contacts. A Caregiver contact shows the Caregiver's current name and number from the Care Circle; one no longer
   in the circle keeps the copied name and number. Each contact says whether they get the Care Circle's alerts: "In
   the Care Circle: alerted automatically." (a Caregiver with a device in the circle), or "No app: no automatic
   alerts." (anyone else). The patient record has no emergency contact fields (D-18: one shape).
4. **The rescue medications** shown are the person's active medications with `isRescue` and `showInEmergency`.
5. **The Lock Screen** shows the plan only when this device's `planOnLockScreen` is on: a short card on the Live
   Activity after the alert time, and the plan in the alert notification's text.
6. Empty parts are not shown anywhere.

## Trips
*Proposed 2026-12-28 (N12.15, approved with you the same day). Cases: `trips.json`.*

A trip says where the person will be and when, so the travel card is ready before leaving and the local emergency
number is at hand during the stay. Each trip is a `trip` record (`data-model.md`).

1. **A trip** has a country (ISO 3166-1 alpha-2, two letters A to Z, kept in upper case), a first and a last day
   (`YYYY-MM-DD`, the iPhone's calendar), and a language (a language code such as `es`; empty means the country's
   main language as the iPhone knows it). The last day is not before the first, and a trip is at most 365 days
   long. Saving anything else is refused with a message; nothing is changed. A stored trip this version cannot read
   is kept and counted, never dropped (D-18).
2. **Several trips** may follow each other or overlap. On a day, the **current trip** is one whose first day is on
   or before it and whose last day is on or after it. When two are current (a day of travel between countries), the
   one that began later counts: the country being arrived in; then the later last day, then the id.
3. **The trips list**: Now (the current trip), Upcoming (first day after today, earliest first), Past (last day
   before today, latest first). Past trips stay until deleted.
4. **The number abroad.** During a current trip the number to call is the trip country's number from the list
   (`#emergency-plan-content` 2), not `planEmergencyNumber`, which was typed for home. A country not in the list
   gets 112 with "check the local number". In the EU and EEA, where 112 reaches emergency services by law, a
   country number other than 112 is shown with "112 also works".
5. **Which country, where.** The travel card takes the location when allowed (asked when the card opens), else
   the current trip, else the phone's region; the person can change it. Home and the emergency screen take the
   current trip only; they never read the location.
6. **Prepared before leaving.** Saving a trip asks iOS to download the language and translates the plan's parts on
   the device (`#emergency-plan-content`; machine translation, marked as such). The translation is kept with the
   trip. It is **current** when its language is the trip's and each part's heading and text are the plan's now,
   with the same parts; otherwise the trip shows "Translate Again" and the card translates live when it can, else
   shows the original. A stale translation is never shown as if it were current.
7. **One reminder** per upcoming trip, at 10:00 three days before the first day, when that time is still to come:
   "Your travel card for Spain is ready." when the translation is current, else "Your travel card for Spain needs
   the internet once."; the text below is "Open AuraTrack7 before you leave." No medical detail. Worked out again
   after every change to trips or the plan; deleting a trip removes its reminder.
8. **During a trip** Home shows a card: the country, until which day, the local number and the travel card; the
   emergency screen's first Call button is the local number with the country's name, and its travel card opens in
   the trip's language.

## Wellbeing
*Proposed 2026-12-28 (N12), from the PWA's `rules/wellbeing.ts`; rebuilt 2026-12-30 (N12d, `N12d.md` D1 to D6). Cases:
`wellbeing.json`. Earlier check-ins are not read (N12d D1, allowed before the public release).*

1. **The factors asked**, in the catalogue's group order (Sleep, Health, Daily Life, Medication, Menstrual Cycle, More
   Factors): the person's own list when they made one, otherwise the usual ones (every catalogue factor but the
   extras, Constipation and Recreational Drugs, and the menstrual cycle). A catalogue factor keeps its catalogue
   group; the person's own factors are in More Factors. **The menstrual cycle's factors** (Period Today, Premenstrual
   Symptoms) are asked **only when the person's Track Menstrual Cycle is on** (`trackMenstrualCycle`, off by default,
   asked per person in the set-up wizard); the app never asks or stores sex or gender.
2. **A check-in** is one step of a **seven-step scale**, Very Unpleasant (−3) to Very Pleasant (3), as Health's State
   of Mind; then **feelings** (optional, more than one: kept once each, in catalogue order, unknown codes left out);
   then the factors. **Cleaning the answers** before saving: a yes is kept (no is no answer); a scale is rounded and
   kept for 1 to 3 (0 means none, the same as no answer); an amount is kept for 0 or more. Answers to factors not
   asked are left out.
3. **An entry belongs to the local day** it was recorded (`dayKey`). A day can have more than one; the latest counts in
   the overview.
4. **The daily reminder** is due once its time has come on a day without an entry. The app schedules it for the next 7
   days, skipping days that have an entry and times already past, and again after every change.
5. **The overview** shows the scale's spread (each of the seven steps, in order, with its count) and the feelings by
   count, the commonest first, then by code.
6. **Factors on seizure days and other days.** A seizure day is the local day of a seizure's start. For each factor,
   over the days with an entry: the number of days, the days it was present (a yes, a scale of 2 or more, an amount
   above 0) and, for amounts, the average. **This shows what came on the same days; it does not show what caused
   what.** The screen says so.
7. **Missed Medication from the doses** (D6). When the person has scheduled medications, Missed Medication is not
   asked: a day has it when a dose log of that day is `missed`. The check-in shows it, marked "From your doses", and
   the overview reads it from the doses, so it never contradicts them. Without scheduled medications it is asked.
8. **Apple Health** (D5), read only, never written, on the one device whose owner's Health it is: Settings names that
   person (`healthPersonId`, a device setting; nobody by default). In that person's check-in the scale is filled in
   from today's latest State of Mind (valence × 3, rounded, held from −3 to 3) and, while the menstrual cycle is
   tracked, Period Today from today's menstrual flow. Either can be changed before saving; what was kept from Health
   is listed in `fromHealth`. Without permission or without data, everything is typed by hand.

## EEG diary
*Proposed 2026-12-28 (N12), from the PWA's `rules/eeg.ts`; rebuilt 2026-12-30 as a timeline of moments (N12d D7 to
D11). Cases: `eeg.json`. Earlier entries are not read (N12d D1).*

1. **Planned end**: the start plus 2, 4, 24, 48 or 72 hours, or the hours given for "other" (more than 0). Without a
   length there is no planned end.
2. **One session at a time** per person: the running one is the person's `active` session (the earliest if there were
   ever two).
3. **Entries** are activities from the catalogue's list in five groups (or the person's own words), events (**Felt
   Something Unusual**: the symptom codes of the seizure editor's picker and Event Button Pressed, yes, no or not
   said) and seizure references. An activity has a start and **an end that is optional**. **Moments** (Went to Bed,
   Lights Off, Fell Asleep, Woke Up, Got Up) never have a length. An activity that is not a moment and has no end is
   **open**; several can be open at once. Adding an entry ends the open ones **only when the person says so**.
4. **Linking seizures** (F-214, F-583). A seizure of the same person that began during a session (from its start to
   its end, or to now while it runs), not cancelled and not tied before, gets a **reference** in the diary: its start,
   end and length. An open activity at the seizure's start **stops at that moment**; with two seizures, at the first.
   A moment is never given a length.
5. **Safe to run again**: a seizure that has its reference is not linked twice. When the seizure changed (it ended,
   or its end was edited), the reference's end and length follow.
6. The sweep runs on every refresh and when a recording ends. Ending a session ends its open activities at that
   moment. Deleting a session deletes its entries; **the seizures stay in History**.
7. **Times can be changed** at any time, and an entry can be added at any past moment of the session. Changing the end
   changes the length; changing the length moves the end; an end before the start is held at the start. The length
   is in whole seconds, rounded.
8. **The drawn timeline**: entries in time order. An activity without an end is drawn to the start of the next
   activity, else to the session's end (now while it runs); events do not end it. Moments, events and a seizure
   without an end are marks. Bars that overlap sit on separate lanes, each on the lowest free one.
9. **Doses during the session** come from the dose records (D9): taken, early, late or assumed, from the session's
   start to its end (or now). Nobody types them twice.
10. **The recorder's clock** (D10, optional): at the start the person types the time the EEG recorder shows. The
    difference to the phone (the nearest one, at most 12 hours either way) is stored on the session as
    `recorderOffsetSec`; the R-4 report prints each entry in phone time and recorder time. Skipped means no recorder
    time is shown.

## Backup reminder
*Proposed 2026-12-28 (N12), from the PWA's `app/backupReminder.ts`. Cases: `settings.json` (op `backup`).*

1. **Due** when the interval (30 days unless changed, 1 to 365) has passed since the last backup or, when there never
   was one, since the first use. With neither, nothing is due.
2. **Remind Me in 3 Days** snoozes it for 3 days; **Turn Off** switches it off. Neither is due while it lasts.
3. The card says how many whole days since the last backup, when there was one.

## Not yet in this file
Crash recovery from a saved record and Log past seizure are in `data-model.md`.

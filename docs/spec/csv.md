# CSV: the app's own export and import

**Draft, 2026-12-26.** N2 slice 8. Vectors: `csv-reading.json`, `csv-dates.json`, `csv-tokens.json`, `csv-ids.json`. Decided in
D-25: **no PWA-specific import**; the app's own CSV format is exported and imported. An exported file can be edited in a
spreadsheet and brought back; the empty export is the template. The format below is taken from the PWA's reader (read, not
a dependency). *Where the writer is described it is a proposal: the PWA's writer was not read (open point V1).*

## The file
One **block** per kind of record: a title line, a heading line, then rows. A blank line ends a block.

**The data version (D-34, 2027-01-01):** an export starts with the block `AURATRACK`, heading `dataVersion`, and one row,
the data version (`2`). On import, a file whose version is newer than the app's is refused before anything is written
("This file was made by a newer version of AuraTrack7. Update the app to import it."); a version the app cannot read is a
problem and nothing is imported. A file without the block (made by hand in a spreadsheet) is read row by row as before.

| Title | Columns |
|---|---|
| `SEIZURES` | id, date, time, timeZone, profile, ilae2025Type, ilae2025Start, ilae2025Remembered, ilae2025Responded, ilae2025BilateralTonicClonic, ilae2025Observable, ilae2025Kind, lengthSeconds, recoverySeconds, auraEnd, seizureEnd, recoveryEnd, symptoms, symptomCodes, triggers, triggerCodes, afterFindings, afterFindingCodes, afterFindingPlaces, spread, spreadCodes, spreadToWholeBody, warningSecondsBefore, notes, recordedBy, status, autoStopped, enteredLater, recordedWhileLocked, video |
| `BETWEEN_SEIZURES` | id, date, time, symptom, symptomCode, places, placeCodes, direction, notes, recordedBy |
| `MEDICATIONS` | id, name, activeIngredient, form, formCode, dose, unit, frequency, scheduledTimes, scheduledDays, slotDoses, slotUnits, rescue, showInEmergency, reminder, active, startedAt, stoppedAt |
| `MEDICATION_LOGS` | id, medicationId, medication, takenAt, scheduledTime, status, dose, unit, note |
| `MEDICATION_CHANGES` | id, medicationId, medication, type, effectiveAt, changedFields, fromDose, toDose, note, then the medicine after the change: name, activeIngredient, form, formCode, dose, unit, frequency, scheduledTimes, scheduledDays, slotDoses, slotUnits |
| `WELLBEING_ENTRIES` | id, recordedAt, day, mood, moodCode, feelings, feelingCodes, factors, factorCodes, notes, fromHealth (N12d; a file without the feelings columns imports with no feelings) |
| `EEG_SESSIONS` | id, startTime, plannedEndTime, actualEndTime, durationPreset, customHours, title, status, notes, recorderOffsetSec |
| `EEG_ACTIVITIES` | id, sessionId, kind, activity, activityCode, customText, mood, moodCode, feelings, feelingCodes, startTime, endTime, durationSec, linkedSeizureId, symptoms, symptomCodes, eventButton (`yes`, `no` or empty), notes |

1. **Columns are found by their heading name**, so their order does not matter and **extra columns are ignored**. A heading
   name is case-sensitive; a block title is not.
2. Words are in the person's language for reading; the `…Code` columns hold the codes **the import reads first**.
3. `lengthSeconds` is the seizure length as the app shows it (Start to end of seizure, aura included); `recoverySeconds` is
   separate (`rules.md`).
4. Several values in one cell are separated by `|`.

## Reading the file
Vectors: `csv-reading.json`.
1. **Cells:** RFC 4180 quoting. A quoted cell may hold the delimiter, quotes (written twice) and line breaks. CRLF or LF.
   A final line break makes no empty row. Line numbers start at 1 and count line breaks inside quoted cells.
2. **Byte-order mark:** a leading U+FEFF is ignored.
3. **Delimiter:** comma, semicolon or tab, chosen by counting them (outside quotes) in the first 200 lines: semicolon if it is
   more than comma and at least tab; tab if more than comma; otherwise comma. (Spreadsheets in most European languages save with semicolons.)
4. **Formula guard:** the export writes a leading `'` before a text starting with `=`, `+`, `-` or `@`, so a spreadsheet does not run it.
   The import removes exactly that one `'`; other cells are only trimmed.
5. **Blocks:** a row with **one** filled cell that is upper-case letters and `_` is a block title. A known title starts a block;
   an unknown title is **listed** (`unknownSections`) and its rows are left out. The next row is the heading; later rows are data.
   A data row before any title is a **problem** ("is not under a block title such as SEIZURES").

## Dates and times
Vectors: `csv-dates.json`. Nothing is guessed.
1. **Date:** `YYYY-MM-DD` (also with `/` or `.`, and one- or two-digit month and day) is always clear. `D.M.YYYY` is day first.
   `A/B/YYYY` or `A-B-YYYY` follows the person's date setting (`dmy` or `mdy`); with `ymd` it is **refused** as ambiguous.
   Anything else is not a date. An impossible date (30 February) is a problem.
2. **Time:** `H:MM`, `H.MM`, with optional seconds and optional `AM`/`PM` (12 AM is 00, 12 PM is 12). Hour 0–23, minute and second 0–59.
3. **Local time:** date and time are read in the record's `timeZone`. A time that **did not exist** (the clocks went forward)
   is a problem, never moved by an hour. A time that **happened twice** (clocks back) is read as the **first**. *(Proposed; the PWA used the device's rule for the first.)*

## Tokens
Vectors: `csv-tokens.json`.
- **Place** (*N8c, 2026-12-30*): `part` or `part:side`; several places joined by `+`. Spaces are ignored; an empty token is no place. A side this version does not know is kept.
- **Symptom:** `code`, then optionally `@places`, `~direction` and `#phase`, in that order (`symptom.x@body.wrist:left+body.palm:left#seizure`, `symptom.y~left`). A phase that is not `prodrome`, `aura`, `seizure` or `recovery` is **kept as a bad phase and reported**.
- **Finding:** `code` or `code@place+place`.
- **Spread:** `spreadCodes` lists the steps as places (`|` between them), the first being where it started;
  `spreadToWholeBody` is `true` or `false`. A step's link to a symptom is not exported.

## Ids, duplicates and the report
Vectors: `csv-ids.json`.
1. **Id:** the row's `id` if it is a valid UUID, else a **derived id**: SHA-256 of the parts joined by a zero byte (Care Circle, `csv`,
   record type, person, then what identifies the row), first 16 bytes as a version-5 UUID. The same file imported twice gives the same ids. *Until Care Circles exist (N16) the
   Care Circle part is the person's id (N15, 2026-12-28): it is the same on every iPhone the data is restored on.*
2. **Records already in the app are never changed.** A row whose id is there, or that has the same time (to the minute, same
   person, and the same symptom or medicine where that applies) as one that is, is counted as **already there** and left out.
3. Each imported record keeps its CSV row (`importedFrom`), so nothing is lost in translation.
4. **Check first, write after.** The person sees a report before anything is written: per block, rows found, ready, already
   there and rejected; every **problem with its line and reason**; unknown blocks; and the first rows' times as read (so a
   wrong date order shows early).
5. **Every row is accounted for:** ready, already there, or rejected with a reason. The count of rows that are none of these is always 0.
   **A value the import cannot read is listed as a problem, never dropped** (`CLAUDE.md`); the row is left out of the import and listed.
6. A file or row of data from before 7.0.8 is refused (`data-model.md`).

## Export (proposed)
1. One block per kind in the table's order, the empty file being the template. Dates are `YYYY-MM-DD`, times `HH:MM:SS`, local.
2. A cell is quoted if it holds the delimiter, a quote or a line break; quotes are doubled. The formula guard is applied.
3. File name `auratrack-<what>-<local date>.csv`, UTF-8 with a byte-order mark so spreadsheets read non-English letters.

## Open points
**V1.** The writer's exact quoting and delimiter were not read from the PWA; the export above is proposed.
**V2.** Delimiter detection counts commas in decimal-comma numbers; a file with few headings and many `1,5` values can be
misread. The heading lines normally decide it; N6 should test a real Excel/Numbers file in a European language.

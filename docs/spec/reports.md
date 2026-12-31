# Reports: what each report counts

**Proposed 2026-12-28 (N14, D-27).** From `docs/plan/report-inventory.md` (R-1 to R-5, the 6.1 reports), rebuilt for the
native app. Cases: `reports.json` (the numbers) and `csv-writing.json` (the CSV export, `csv.md`). The numbers come from
`AuraReports` (pure: records in, numbers out); the pages are drawn by the app. The same data always gives the same
numbers.

## The period
1. A report covers **one person** and **a period of local days** `from` to `to`, **both ends included**, in the
   report's time zone (the device's). Days are local days (`rules.md#local-calendar-dates`), never UTC days.
2. A seizure **belongs to the day its Start falls on**, locally. A seizure is in the period when that day is between
   `from` and `to`.
3. `periodDays` is the number of calendar days from `from` to `to`, both included (a day with a clock change is one day).
4. **The period before** is the same number of days ending the day before `from`.

## Which seizures count
1. **Counted:** seizures of the person in the period that are neither cancelled nor still recording.
2. **Cancelled** recordings and ones **still recording** are not counted; their numbers are stated in the data quality
   section ("Cancelled: 1. Still recording: 0."), so nothing is hidden.
3. Records this version cannot read are counted and stated the same way (D-18).

## The numbers (R-1)
| Number | Definition |
|---|---|
| `seizures` | counted seizures |
| `daysWithSeizures` | distinct local days with a counted seizure |
| `averageLengthSec` | mean seizure length (Start to End Seizure, aura included; `rules.md`) of counted seizures whose length is known, rounded to the nearest second (halves up); `null` when none is known. A seizure stopped by the timer has no known length and is left out of the mean |
| `longestLengthSec` | the longest known length; `null` when none |
| `types` | distinct kinds among counted seizures: a profile, else the ILAE 2025 type; "Type Not Set" is not a kind |
| `prolongedMinutes` | the person's plan alert minutes (5 unless their doctor set another), **stated in every report** (D-27) |
| `prolonged` | counted seizures with a known length of at least `prolongedMinutes`, or stopped by the timer (`SeizureLengths.isLong`) |
| `autoStopped` | counted seizures stopped by the 12-minute rule |
| `inCluster` | counted seizures in a cluster by the plan's rule (D-19), worked out over all the person's seizures, so a cluster that starts before the period still counts |
| `previousPeriodSeizures` | counted seizures in the period before |
| `perDay` | every day of the period with its count, zeros included |
| `firstHalf`, `secondHalf` | counts in the first `floor(periodDays / 2)` days and in the rest |
| `awareness` | counts of consciousness from the ILAE answers: `preserved`, `impaired`, `unknown` (`rules.md#ilae-2025`) |
| `triggers` | the 5 most frequent trigger codes: count descending, then code |
| `findings` | the 5 most frequent after-seizure finding codes, the same order |
| `symptoms` | every symptom code on counted seizures with how many seizures had it, the same order |

## For the neurologist and the surgical team (native additions, 2026-12-28)
At your request the report goes beyond 6.1. The app counts; it never interprets (no diagnosis, no localisation).
| Number | Definition |
|---|---|
| `per28Days` | `seizures × 28 ÷ periodDays`, one decimal, halves up |
| `changePercent` | `(seizures − previousPeriodSeizures) ÷ previousPeriodSeizures × 100`, whole per cent, halves away from zero; `null` when the period before had none |
| `longestFreeDays` | the longest run of whole local days in the period without a counted seizure (from the first day, between seizure days, to the last day) |
| `lastSeizureDay` | the local day of the last counted seizure; `null` when none |
| `bilateralTonicClonic` | counted seizures whose ILAE 2025 type is focal to bilateral tonic-clonic, unknown onset bilateral tonic-clonic, or generalised tonic-clonic |
| `timeOfDay` | counted seizures by the local hour of Start: `night` 22:00–05:59, `morning` 06:00–11:59, `afternoon` 12:00–17:59, `evening` 18:00–21:59 |
| `firstSigns` | the first symptom of each counted seizure (order 0) by code, ranked like `triggers`, at most 5 |
| `firstSignSide` | the side of that first symptom from its places and direction (N8c): `left` or `right` when only that side was marked, `both` when both were, else `notGiven` (never a guess) |
| `withAura` | counted seizures with an aura end mark or an aura-phase symptom |
| `recovery` | recovery times (seizure end to back to usual self) of counted seizures that have one: `median` (the middle one, or the mean of the two middle ones rounded halves up), `shortest`, `longest`, `count` |
| `withVideo` | counted seizures with a video linked (on any device) |
| `inEegSession` | counted seizures linked to an EEG session (`eegSessionId`) |
| `changeEffects` | for each medication change in the period: counted seizures (any period) in the 28 days before its `effectiveAt` and in the 28 days from it, each also per 28 days |

## Where signs were noted (N8c.6)
*Proposed 2026-12-30.* `BodyMap.counts` over counted seizures (History: the seizures its List filters show), not
cancelled:
| Number | Definition |
|---|---|
| `withPlaces` | seizures with any place on a symptom or a spread step |
| `noted` | per area and side (`BodyMarking.areas`): seizures with a place there, each seizure once per area and side; the whole body and unknown codes kept as they are |
| `started` | per area and side: seizures whose first spread step is there |
| `leftOnly`, `rightOnly`, `bothSides` | seizures by the sides of their noted areas |
| `wholeBody` | seizures that spread to, or noted, the whole body |
R-1 adds a section after the charts when `withPlaces > 0`: the figure from the front and the back with each area on
each side on one sequential scale (count ÷ highest; none is the plain figure), drawn as vectors, the sides line, and a
table of areas (most first; equal counts by code) with seizures and "started here". Words say "where signs were
noted", never more.

## Data quality
- **Fully recorded:** status `complete` and a kind (profile or type). **Partly recorded:** status `complete` without a
  kind. **No details yet:** status `recorded`.
- **Confidence:** `high` when fully recorded is at least 80 % of counted seizures, `medium` from 50 %, else `low`;
  `null` when there are no counted seizures.

## Doses
1. Dose logs belong to their **scheduled local day** (`scheduledDay`); an extra dose (no slot) to the local day of
   `takenAt`.
2. Per medication: `taken`, `early`, `late`, `assumed`, `missed` counts in the period.
3. **Assumed doses are always shown apart from doses marked taken and are never in a taken percentage.**
   `takenPercent` = (taken + early + late) ÷ (taken + early + late + missed), as a whole per cent, halves up; `null`
   when the divisor is 0. The report says how many were assumed and that nobody marked them.
4. **Rescue medication used:** dose logs of rescue medications in the period, with status taken, early or late.

## Wellbeing
Check-ins in the period (by `dayKey`), distinct days, **the scale's spread** (each of the seven steps in order with its
count, zeros too, when there are check-ins) and **the feelings by count** (count descending, then code). *N12d,
2026-12-30.*

## Questions for the doctor (D-26)
Open questions (not ticked off) of the person, oldest first, at the top of the neurologist report. A question is
ticked off after the visit (`answeredAt`); ticked-off ones are not printed.

## Event log (R-2)
Counted seizures oldest first: local date and time, kind, length (or "Stopped by the timer"), notes; then the
medication changes in the period by `effectiveAt`.

## Monthly diary (R-3)
One month (`YYYY-MM`): for each local day, its counted seizures (time, kind, length, prolonged, a trigger noted). The
total for the month; the medicines and the changes that month.

## EEG diary (R-4)
One session: title, start, planned and actual end, notes, and whether the recorder's clock was checked; the drawn
timeline (as on the screen, `rules.md#eeg-diary` 8); then, in time order, its entries (start, end or "until the next
entry", length), the events ("Felt something unusual", what was felt, event button yes or no), the seizures whose
Start falls inside the session (start to actual end, or planned end, or now) and the doses taken in it from the dose
records. **Each time is printed in phone time and, when the clock was checked, in recorder time** (phone time plus
`recorderOffsetSec`). *N12d, 2026-12-30.*

## Pages
A4 in regions that use it, US Letter in the US and Canada (the device's region), drawn as a vector PDF. Every report
states the language it was made in, the period, when it was made, `prolongedMinutes`, and that it is a diary, not a
diagnosis. The report's language is a choice on the export page (default: the app's); texts come from the shared i18n
package (D-27).

## File names
`auratrack-<report>-<local date>.pdf` and `auratrack-export-<local date>.csv` (`csv.md#export`).

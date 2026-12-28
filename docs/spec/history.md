# History: the list, the trend chart and the timeline

Written 2026-12-27 for N10 (decision 1 of `N10.md`), from the PWA
(`AuraTrack7-PWA/src/screens/History.tsx`, `src/app/seizureName.ts`, `packages/ui/src/Charts.tsx` and
`packages/model/src/rules/{history,emergency}.ts` in the web repository). Vectors: `history.json`. Every case starts
`proposed`.

Days are **local days** in the phone's time zone (`rules.md#local-calendar-dates`); a vector names its zone. A seizure's day
is the local day its `phases.start` falls on. Instants in the vectors are local times (`2026-12-01T08:05:00`) in the
case's zone.

## Kind
1. A seizure's **kind key** is `profile:<id>` when it was saved with a profile; else `ilae2025:<type>` when its ILAE
   2025 answers give a type (`rules.md#ilae-2025-classification`); else none (not classified).
2. A seizure **needs details** when its status is `recorded` or it has no kind.
3. **The kinds in a list** (the filter's choices and the timeline's colours): each kind key that occurs, named by the
   profile as it is now (or as saved, if the profile is gone), else the ILAE type's name. Profiles come first in their
   order (`position`); a profile that no longer exists comes after them; then the ILAE types; within each, by name.
4. **Colour slot** of a kind: slot 1 for a seizure with no kind; otherwise `(index in the kinds mod 7) + 2`, so slots 2
   to 8 repeat after seven kinds.

## Counted
1. **Departs from the PWA (proposed).** A cancelled seizure (Discard) is listed in History with its badge, and the
   filters treat it like any other, but it is **not counted**: not in the trend chart, not on the timeline, and not in
   the danger flags of the seizures around it (it gets none itself). The PWA counts it everywhere; a recording started
   by mistake would then raise the counts a clinician reads.
2. A record this version cannot read (an unknown shape, D-18) is never shown as a seizure; History says how many there
   are ("2 entries from a newer version are not shown here"), and they stay in the store, the backup and the sync.

## List
1. Newest first: by start, latest first; same start, by id.
2. **Filters**: seizure type (any, one kind key, or "not set"); From and To, either may be empty; Needs Details.
   *Proposed 2026-12-28 (`history-059` to `062`):* From and To are each a local **day** (`YYYY-MM-DD`, the whole day)
   or a local **moment** (`YYYY-MM-DDTHH:mm`, the whole minute). A seizure counts when its start is at or after the
   start of From and before the end of To, so both are inclusive. The app's pickers write moments. All must hold. Changing a filter goes back to page 1. Clear empties them all.
3. **Pages**: the page size is a setting, 5 to 100, default 20. Pages = at least 1, `ceil(count / size)`. The page asked
   for is kept within 1 and the last page (a page past the end shows the last one).
4. The filters, the page and the view are kept when the person opens a seizure and comes back, and while the app runs.

## Bars
1. **Bar size** for a period of `d` days (a From–To period: its length in days, not rounded): day when `d ≤ 45`, week
   when `d ≤ 200`, otherwise month.
2. A **week** starts on Monday; a **month** on its first day. The bars run from the bar holding the period's first day
   to the bar holding its last instant, every bar included, also the empty ones (the chart has no holes).
3. A seizure counts in the bar holding its day. **A bar the period cuts into counts all its seizures**: the bars are
   whole weeks and months, so a week bar may count a seizure from before the period's first day.
4. Each bar has its **count** and its **long** count: seizures at or over the alert time, or stopped by the emergency
   rule (`rules.md#long-seizure`).
5. Weeks and months follow the calendar, so a bar that crosses a clock change is still one week or month.

## Average and upper limit
1. **Average** = all counted seizures in the bars ÷ the number of bars. Shown only when there is at least one seizure.
2. **Upper limit** = average + 3 × √average, as on a count chart in process control: a bar above it is unusual. Only with
   7 bars or more and an average above 0; otherwise there is no limit.
3. Both are shown to one decimal; the person switches each line on or off (the average is on at first).

## Period
1. The trend chart's steps are 7, 14, 30, 91, 182 and 365 days, starting at 30. The timeline's are 1, 7, 30 and 91 days,
   starting at 7.
2. The period **ends** at the end of a local day (at first: today), and **starts** at the start of the local day `days − 1`
   days before its last day.
3. **−** and **+** take the next longer or shorter step (none past either end). **◀** and **▶** move the last day by
   `max(1, round(days / 2))` days earlier or later; never past today. **Today** brings the last day back to today.
   Each of them clears a From–To period.
4. **From–To**: a date and time each; used only when To is after From (otherwise the person is told). Its length in days
   is `(To − From) / 1 day`, rounded up for the timeline's ticks; − and + then start again from the step shown before.

## Timeline
1. **Items** from the period's start to its end, both inclusive: counted seizures (by start), between-seizures entries,
   medicine changes (not the baseline that starts a medicine's history), and missed doses of this patient's medicines.
   In time order; at the same instant, by id.
2. **Zoom** for a period of `d` days: day when `d ≤ 1.5`, week when `d ≤ 10`, month when `d ≤ 45`, otherwise quarter.
3. **One circle per day.** Seizures on the same local day share one circle with their number in it (a single seizure
   shows 1); in the day zoom every seizure has its own circle. A circle is:
   - at the mean of its seizures' starts; it opens the earliest one (the list under the chart opens each);
   - as large as its longest seizure: `size = min(1, seconds / 720)` (12 minutes fills it; no end counts as 0);
   - in that longest seizure's colour slot;
   - a ring (open) when any seizure in it has no end;
   - with the alert ring when any seizure in it is long.
4. **Radius** in points: `max(count > 9 ? 9 : 7.5, 4 + size × 9)`.
5. **Lanes.** Circles are placed in time order. A circle steps down to lane 1 when it would come closer than 4 points to
   the circle before it (`x − previous x < radius + previous radius + 4`) and that one is in lane 0; otherwise it stays
   in lane 0. So two neighbours never overlap, and every number stays readable.
6. Under the chart, the same items as a list, with the time (a seizure to the second), the name, and its length; tapping
   a seizure opens it. This list is the chart's text alternative.

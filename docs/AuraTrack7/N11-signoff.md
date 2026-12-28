# N11 sign-off: Medications and doses

**Built 2026-12-27 (Mac).** Plan, scope and decisions: `N11.md` (approved 2026-12-27). Slices 11.0 to 11.7 were
built in order. Your addition the same day, alarms for dose times, is in 11.4.

## What was built
- **11.0 Specification and test cases.**
  - `docs/spec/rules.md` gains three sections: "Changing a medication", "The day's doses" and "Dose reminders".
  - `AuraVectors/.../medications.json` has **41 cases, all `proposed`**. They cover: plan, rename, rows, taken, extra,
    grid, adherence and reminders.
- **11.1 Model, rules and store.**
  - **AuraModel:** `Medication`, `MedicationChange` and `DoseLog` hold every field the PWA writes, in one shape (D-18).
    A dose may be empty (`Regimen.dose` is optional).
  - **AuraRules:** `MedicationChanges.plan` (with the problems the spec names), `DoseDay` (rows, taken, extra, grid,
    adherence) and `DoseReminders.upcoming`.
  - **AuraStore:** `MedicationStore` can:
    - apply a plan: the medicine, then its change record; the first write is undone if the second fails;
    - log and edit doses;
    - delete a medicine entered by mistake (a tombstone; its history stays);
    - fill in missed doses, never twice.
- **11.2 Medications tab (F-501 to F-506, F-409).**
  - The tab shows once there is a medicine. Until then, More has a Medications row.
  - The screen: Today's Doses, Add Medication, Extra Dose, Dose History, Being Taken, Stopped.
  - One Form adds or changes a medicine:
    - the name, locked until Rename, which asks why: a spelling mistake, the brand name, or a different medicine;
    - the active ingredient (30 names, or your own), the form, how often;
    - for each time: a row that opens a wheel, a dose and a unit;
    - the days of the week and the daily total per unit;
    - rescue medicine, show on the emergency screen, reminders;
    - the start date (new medicines only).
  - A change is confirmed on a sheet: a change or a correction, when it takes effect, a note.
  - The medicine's screen shows what it is now, its dates and its change history, with Change, Stop, Take Up Again and
    "Delete, Entered by Mistake" (asks first).
- **11.3 Doses (F-104, F-105, F-405, F-507, F-508).**
  - The dose panel on Home and on the Medications tab: tick the doses taken, then Save Doses Taken.
  - Each dose shows its state: To Come, Due, Taken, Taken Late, Missed or Assumed Taken. A missed dose shows ⊗ and can
    still be marked; it then becomes Taken Late.
  - Extra Dose: rescue medicine is offered first.
  - Dose History covers 7, 14 or 30 days. Tap a dose to change its status, time or note; a changed dose is marked
    "Edited".
  - The missed-dose fill-in runs on every refresh. With Assume Doses Taken on, doses go back to the day it was turned on,
    31 days at most.
- **11.4 Reminders (F-509, X-110, X-702).**
  - One notification per dose time: "2 doses are due at 08:00". **No medicine is named.**
  - **Taken** needs the phone unlocked and logs that time's doses. **Snooze** is 10 minutes, once, within the 90 minutes.
  - At most 24 reminders, 7 days ahead, refilled on every change. That leaves 40 of iOS's 64 places for the recording's
    alerts, and never fewer than 8.
  - **Ring like an alarm (your addition):** Set-Up → Remind With: **Notification** or **Alarm**.
    - Alarm uses AlarmKit: one-off alarms for the next doses. They ring through silent mode and Focus.
    - A silent notification is still left in Notification Center, for Taken.
    - Alarms are refilled with the notifications, so a dose already marked does not ring, and a change moves its alarms.
  - Neither the recording's alarms nor its notifications touch dose reminders: each cancels only its own ids.
- **11.5 Settings (F-605).** In Set-Up, as device settings until N12:
  - Assume Doses Taken, which keeps the day it was turned on;
  - Dose Reminders and Remind With;
  - Allow Notifications and Allow Alarms.
- **11.6 What N10 left empty.**
  - Trend chart: dashed purple lines where a medicine changed, with a "Medicine Changed" legend.
  - Timeline: real medicine changes and missed doses.
  - Seizure detail: rescue medicine given, as time from the start (5 minutes before to 2 hours after).
- **Preview data:** Keppra twice a day (500 mg at 08:00, 750 mg at 20:00, reminders on), Buccolam (rescue, 10 mg) and
  Lamictal (stopped two days ago). All fake. Debug screens: `-aura-screen medications`, `medication-form`,
  `medication-detail`, `dose-history`; an Xcode preview "Medications".

## Found and fixed while testing
1. **A typed dose could be lost.** `TextField(value:format:)` writes its number only when editing ends. Tapping Review or
   Save straight after typing kept the old dose; the UI test caught it. The new `AuraNumberField` writes on every
   keystroke. Text it cannot read turns Save off; it is never saved as "no dose".
2. **A missed dose showed a filled tick.** It now shows ⊗. Marking it changes its log rather than adding a second one.
3. **The summary hid a different evening dose.** It now reads "Twice a Day · 08:00 500 mg, 20:00 750 mg".
4. **The audit's findings, fixed in the screens, not exempted:**
   - Menu pickers were under 44 points, and navigation-link pickers showed their value in grey. They became
     `AuraChoiceRow`: a full-width row in the text colour that opens a list.
   - The compact time buttons were 36 points. They became a full-width row that opens a wheel, as in the seizure editor.
   - Action rows in tinted or red text were below 4.5:1. The text now uses the text colour; the icon carries the colour
     (red for Stop and Delete).
   - SwiftUI's `Label` in a list row was reported as "text may be clipped". The rows now use a plain stack
     (`AuraRowLabel`).
   - The medicine's large title, fading under the top edge, failed contrast at the largest size. The title is now
     inline, as on the seizure detail.

   More's rows still use `Label`. They are not audited at these sizes and may show the same finding when they are.

## What was checked (2026-12-27)
| Check | Result |
|---|---|
| `swift test`: AuraRules 38 (with the 41 medication cases), AuraModel 4 | pass |
| `swift test`: AuraStore 76, with 7 new medication store tests | pass (3 runs in a row, after the fix below) |
| App unit tests, with 9 new medication model tests | pass on iPhone 18 Pro |
| Medication UI tests (7): add; change with the confirm sheet; rename asks why; stop and take up again; tick a dose and save; an extra dose; edit a dose in Dose History | pass on iPhone 18 Pro |
| Layout and accessibility audit of the 4 medicine screens, at the usual and the largest text size, light and dark | pass on iPhone 18 Pro |
| The whole UI suite again, after the list-row changes | **not finished**: the 6 tests that ran passed (4 editor, 2 History); the Mac then reached a load of 78 |
| Watch app build | pass |
| `swift-format lint --recursive --strict` | clean |

**The unfinished run.** As in N10, every app launch in the simulator stalled for 5 to 17 minutes, in the editor tests as
well as History's. The load stayed between 35 and 78 after the run was stopped and the app was no longer running, so
the cause lies outside the app. **To run again when the Mac is quiet:** the whole UI suite on iPhone 18 Pro. It covers
More's rows, which use `Label` and were not changed.

**A flaky store test, fixed.** `aChangeKeepsWhatANewerVersionWrote` took the last change record, but "started" and
"changed" carried the same time, so either could come last. It now picks the change by its type. In the app, two
changes of one medicine with the same time could likewise be listed in either order.

## Departures from the PWA (please read; all are in the `proposed` cases)
1. **Reminders are per time, not per medicine, and name no medicine** (decision 3). Lock-screen privacy and the
   64-notification limit.
2. **Taken from a reminder logs all that time's doses** (decision 4). To mark only some, open the app.
3. **Dose History includes stopped medicines** for the days they were taken; the PWA's grid drops them.
4. **A missed dose marked taken changes its log** (shown as Edited); the PWA adds a second log for the same dose.
5. Only today's unmarked doses become Missed by themselves, as in the PWA. Earlier days stay "Not Marked" unless Assume
   Doses Taken is on.

## Known risks
- **Two writes** (decision 7). A crash between the medicine and its change record could leave a change without its
  record; a failed second write is undone. A batch write is noted for N15.
- **No upper limit on a dose.** **Decided 2026-12-28:** a dose check becomes N12's first slice (see `ROADMAP.md`, N12): the form will ask before saving a dose above a broad limit per unit, or more than 3 times or under a third of the previous dose. Until then, the form accepts any number ≥ 0; a slip such as 600500 mg is saved as typed. The original question was: should
  there be a check, for example a warning above a set amount? Your call; the clinical rules are unchanged.

## Not yet, by plan
- Medicines on the emergency screen ("Show on the Emergency Screen" is stored, shown in N12/N14 as planned).
- The Watch's dose actions (N9).
- Screen strings are still English, as in N6 to N10.
- The Extra Dose, Edit Dose and confirm sheets are covered by the UI tests but not by the layout audit.

## Needs you
1. Read the 41 `proposed` medication cases, especially the departures above.
2. On a device:
   - a dose **alarm** in silent mode and in a Focus;
   - **Taken** from the Lock Screen (it asks to unlock first);
   - Snooze, then Taken from the snoozed reminder;
   - a notification at a dose time with Remind With set to Notification.
3. ~~Decide on a dose upper limit~~: decided 2026-12-28, N12's first slice.
4. Commit.

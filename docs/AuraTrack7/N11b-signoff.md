# N11b sign-off: medication supply and scanning a box

**Built 2026-12-28 (Mac).** Started without a separate plan approval (your rule for N11b and N9 part 1); the real
decisions were asked as they came up. **No test runs yet** (your rule: none until N12b, N11b and N9 part 1 are built);
the package tests below are the fast checks.

## Your answers
- **How a dose uses up the supply:** each box records its count and strength; the app counts in the medication itself
  (mg, ml, IU), so **half and quarter tablets**, **boxes of any size** (30, 100) and **boxes of another strength or
  brand** all add up. "About N days left", and "about X tablets" while one strength is in use. Taken doses count
  down, assumed doses don't. The count can be corrected any time.
- **Starting part-way through:** a box can be "already opened" with how many are left; "Count Again" sets the number
  now. **Several boxes at once:** "Unopened Boxes" (a stepper) plus "And an Opened Box" with what is left, in one save
  (your case: 3 unopened and one half used).
- **Editable:** every supply entry can be changed or deleted for a mistake, from Supply History (change log and
  tombstone, as for any record).

## What was built
- **Spec:** `rules.md` "Medication supply" (rules 1–8); `data-model.md` gains `medicationSupply` (`kind` box or count,
  `at`, `count`, `strength`, `strengthUnit`, `piece`, `note`). 18 new `proposed` cases in `medications.json`
  (medications-067 to 084): one box, part-way start, several boxes and an opened one, taken vs assumed/missed, halves,
  mixed strengths, a count restarting, doses before the first entry, another kind listed not counted, an unknown kind
  kept, below zero, "when needed", days of the week, g and mg, a liquid in ml, running low, the reminder off, a dose in
  pieces. Setting `supplyReminderDays` (per person, 0–60, default 7).
- **Model, rules, store:** `MedicationSupply` (AuraModel); `SupplyRules` (amount, pieces, ½ and ¼, days left, low,
  reminder day) and `BoxScan` (AuraRules); `supplyEntries`, `addSupply`, `editSupply`, `deleteSupply` (AuraStore). The
  type is known (not counted as unknown) and goes with its person when a person is removed. An entry this version
  cannot read is kept and counted with the medicine records not shown.
- **Screens:** the medication's **Supply** section (days and tablets left, Running Low, "One dose is ½ tablet", entries
  not counted, Set Up the Supply / Add Boxes / Count Again / Supply History); the supply form (counted in tablets,
  capsules, sachets, ml or other; strength and unit; full box, unopened boxes, an opened box; a running total); Supply
  History (tap to change, swipe to delete, asks first); **Running Low** card on Home; Settings → Medications →
  Supply ("Running Low at 7 Days Left", 0 is off).
- **Reminder:** one notification at 09:00 on the day the first medication reaches the reminder's days, naming none
  ("A medication is running low."); worked out again after every change.
- **Box scan (X-114):** **Scan the Box** in Add Medication and in the supply form. VisionKit reads the text on the
  device (nothing photographed or kept); the app suggests the name (you pick the line), the ingredient if it is one of
  the list, the form, the strength (also per ml, "250 mg/5 ml"), and the count ("100 film-coated tablets", "30
  tabletter", "56 Filmtabletten"). An empty field is filled, nothing typed is overwritten, a note asks to check that
  the dose is the prescribed dose and not only one tablet's strength; the dose check still applies when saving.
- **Camera permission:** added to the Permissions page (wizard and Settings) and Info.plist, with its reason.

## Checks run
- AuraRules 49 tests (84 medication cases, 7 box-scan tests), AuraVectors 4, AuraStore 96 (5 new supply tests) pass.
- iPhone and Watch builds pass; lint clean; terminology check clean (2,570 strings).

## Batched run (2026-12-28)
- Unit: `AuraPermissionTests` covers the camera reason; passes. All 84 unit and UI tests pass.
- UI (run): set up a supply with 3 unopened boxes and an opened one (350 tablets), count again (80) and the history.
  **Not written yet:** a dose marked taken counting down, editing and deleting an entry, Running Low on Home, the
  reminder setting (the rules are covered by the package cases).
- Audits: the medication screens with the Supply section, the Add Boxes form and Supply History pass at the usual and
  the largest text size, light and dark. Found and fixed (list in `N12b-signoff.md`): the form's sheet did not open,
  34-point pickers, overlapping number rows at the largest size, a NaN strength accepted.

## Open
- **Device checks:** the scan on real boxes in Norwegian and English (the simulator has no camera); the 09:00
  reminder.
- The piece words the scan knows (9 languages) are a first list, to grow from real boxes.
- Stored data: a medication's strength is not part of the regimen; it lives on each box (as decided). Reports (N14)
  can show the supply later if wanted.

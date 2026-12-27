# N8 sign-off: seizure editor and logging

**Built 2026-12-26 to 2026-12-27 (Mac).** Plan, scope and the four decisions: `N8.md`. Slices 8.0 to 8.6 were built straight through, as decided (decision 4).

## What was built
- **8.0 Specification and test cases.** `docs/spec/editor.md`, from the PWA's editor (`draft.ts` and the editor screens), plus `AuraVectors/.../editor.json` with **38 cases, all `proposed`**. They cover entries, gaps, the draft, the patch, recovery, profiles, moving, areas, timeline phases and "usual". The vector lint passes.
- **8.1 Model and store.** `SeizureRecord` (one shape per record, D-18) with symptoms, findings, body areas, phase marks and their sources, and the ILAE answers. `SeizureProfile` (12 at most), `SymptomSet` (40 items), own codes (`custom.<id>`) and between-seizure entries. `SeizureEditing` in AuraRules. `EditorStore` on the sealed record store: the editor writes only a patch of changed fields, so fields this version doesn't know are kept. Edit history comes from the change log.
- **8.2 to 8.4 Screens** (SwiftUI and AuraKit only):
  - The editor, with Classification, Timeline and Notes tabs. Cancel asks first when something changed. Save, Review, Save Timing Only and Discard sit in the overflow menu.
  - The symptom picker: Usual, Added by You, groups, search in any of the 9 languages, Add Your Own.
  - The body map, drawn with Canvas, for touch and Apple Pencil, with Pickers for VoiceOver.
  - The seizure timeline.
  - The seizure detail screen.
  - Profiles and Saved Symptom Sets, reached from Set-up.
  - Between seizures.
  - Ways in: "Add Details" after a finished recording, "Add Details" cards on Home, and the editor opening after Log Past Seizure (decision 1).

## What was checked (all run 2026-12-26/27)
| Check | Result |
|---|---|
| `swift test` AuraRules (34, including the 38 editor cases), AuraStore (58, including 8 editor-store tests), AuraModel, AuraCrypto, AuraVectors, AuraReports | pass |
| iPhone app build (Xcode), Watch app build | pass |
| App unit tests, all UI tests (4 new editor tests: Log past then Add details and save, leaving with changes asks first, classification shows the type, between-seizures entry) | pass on iPhone 18 Pro and 17e; the editor tests also on iPad mini |
| Layout and accessibility audit, all six audit tests (kitchen sink, Home/recording/emergency, the editor's three tabs and the detail screen at the usual and largest text size, light and dark) | pass on iPhone 18 Pro; editor audit also on iPhone 17e and iPad mini |
| `swift-format lint --recursive --strict` | clean |

## Changes you should know about
1. **A recording that is replayed no longer overwrites a completed seizure.** If the record is already "complete" (edited and saved), only `recordingEvents` is written. Before this, a late replay could have undone an edit (medical data integrity).
2. **Duration field fix, also in N6's Log Past Seizure.** An empty field now shows the `00:00:00` placeholder. Typing used to go into a row of zeros wherever the cursor was. The field is now shared (`AuraDurationField`).
3. Symptoms and quick notes from a recording now carry the recording event's id, and symptoms are saved with exact gaps.
4. **Profiles and Saved Symptom Sets are reached from Set-up** (and used inside the editor), not managed inside the editor.
5. **Finding areas are not editable**, the same as the PWA.
6. **8.5: the screen strings are still English**, as in N6 and N7. This includes the ILAE wording, taken from the PWA's English text. Stored data is codes, and the symptom, finding and trigger labels come from `Labels.xcstrings` in 9 languages. This departs from the N8 plan; the screen strings are to come into the string catalogue in one pass.

## Changes after your review (2026-12-27)
1. **Title Case:** "Log Past Seizure" on Home (and three labels on the debug kitchen-sink screen).
2. **Time entry:** every time is an HH:MM:SS row; tapping it opens hour, minute and second wheels (system wheel pickers, as in the Clock app's timer; the system time picker has no seconds). The start is a Date row (calendar) and a Time row (HH:MM:SS), in Log Past Seizure and in the editor. Typing digits is gone.
3. **Aura and seizure length (your choice):** the form asks for the Aura and the Seizure After the Aura and shows the Total From the Start, in Log Past Seizure and in the editor. What is stored is unchanged: the seizure length is the total from the start, aura included (ILAE: the aura is the start of the seizure); the 5-minute alert and the test cases are unchanged. An aura alone is a seizure: either length is enough. In the editor, changing the aura keeps the length after it (the seizure end moves with it).
4. **The editor opens on Classification**, with a "Continue to Timeline" button at its end.
5. Log Past Seizure is now in the layout audit, also with the wheels open.

Checked after these changes: all UI tests and audits on iPhone 17e; on iPhone 18 Pro all of them as well (the Home/recording audit once reported "End Aura" as possibly clipped while two simulators ran side by side, then passed alone: watch it); lint clean. **Not rerun after these changes:** iPad mini, the Watch build.

## Code review (2026-12-27, high effort) and what was fixed
1. **A replay could undo the person's changes** (times fixed with Save Timing Only, a Discard). A replay now writes a field only while it still holds what the previous replay wrote, worked out from the events the record keeps (`editor.md#replay`); completed seizures get events only, as before. 3 store tests.
2. **Edits lost what a newer version wrote** (nested keys, entries this version cannot read), also when renaming a profile or set. Written objects now keep unknown keys, unreadable entries stay at the end of their list, and profile/set saves write only changed fields (Patch 8). 2 store tests.
3. **Gaps after removing, moving or swapping a symptom** kept a time measured from a different symptom (the PWA does the same). Now the gaps in between are added up where that is still true, otherwise unknown (`editor.md#gaps` 5). 5 new test cases, `proposed` (editor.json now has 43): **please read them, this departs from the PWA.**
4. "Seizure After the Aura" 0 with an aura now ends the seizure with the aura (as Log Past Seizure does).
5. Warning signs longer than 99 hours showed and saved wrongly: the time fields now hold seconds, and the warning-sign wheel goes to 168 hours.
6. Save Timing Only now asks before leaving out other changes.
7. The detail screen now reloads after an edit, and shows own findings by name.
8. The ILAE type names come from the shared labels in 9 languages (copied from the web repository's `m8` messages; the 8 translations are drafted and need a native check, like the other labels).
9. The Discard message no longer promises a question on Home that does not exist.
10. New unit tests for the editor's own logic (`AuraTrack7Tests/AuraEditorModelTests.swift`, 10 tests).

## Second code review (2026-12-27, high effort, after the fixes) and what was fixed
1. A symptom moved into the warning signs and back kept its old exact gap: now unknown (Gaps 5). 1 more test case (44, `proposed`).
2. An aura alone (end = aura end): changing the aura left the end behind and Save was refused. The end now moves with the aura.
3. A seizure end that was not known (stopped by the timer) became "ended with the aura" after the wheels went back to 0: it now stays not known.
4. The merge kept a newer version's extras on a value this version had just changed (for example a "confidence" on an edited time). Now an object of plain values keeps extras only while unchanged (Patch 8).
5. (Before N8 too) A replay dropped recording events this version cannot read: now kept.
6. (Before N8 too) An edit could overwrite a replay merged while the editor was open: now refused with a message, checked in the same step as the write (Patch 9).
7. (Before N8 too) Editing a profile's signs or a set's items dropped entries this version cannot read: now kept.
8. (Before N8 too) Changing findings removed own findings' places on the body: an own finding with the same words is kept as stored.
9. The warning-sign wheels went past 168:00:00 and the value was cut silently: the wheels now stop at the limit.
10. Save Timing Only and Discard could be tapped twice while saving; the Other Time sheet kept an earlier, cancelled value: both fixed.
Tests: 4 new store tests (67), 2 new unit tests (15). All package tests, unit tests, lint, the Watch build pass. **UI tests and audits not rerun after either review** (your choice); run them before you commit.

**Newer-version rule (your choice, 2026-12-27).** The merge of review item 4 dropped a newer version's details from a value this version changed. Now such an edit is refused instead: if saving would change or remove a value holding details a newer version wrote (keys or entries this version does not read, in the ILAE answers, the profile, a phase mark, a symptom, a finding, a profile's sign or a set's item), nothing is saved and the person reads "This was recorded by a newer version of the app. Update the app to edit it. Nothing was saved." A symptom with such details may still move in the list. Everything else saves as usual, and the editor shows a notice when a seizure holds such values (`editor.md` Patch 10; stored `null`s do not count). Tests: 2 new store tests (69) and 1 new unit test (16); the merge test now also checks the refusal. Package tests, unit tests, lint and the Watch build pass; UI tests and audits not rerun.

**Kitchen sink removed (your request, 2026-12-27).** Its audits now run on Home: every text size in light and dark, and landscape; both pass on iPhone 18 Pro. ROADMAP N3 still names a kitchen-sink screen; the roadmap is not changed without your approval.

## Audit exemptions (narrow; check by eye please)
They live in `AuraTrack7UITests/AuraLayoutAuditTests.swift`, each with a comment:
- **Navigation-bar items** (Cancel, Save, the overflow button and the inline title) are exempt from the Dynamic Type, contrast and "text clipped" checks. Only elements inside the bar's frame are exempt. iOS shows these items in the Large Content Viewer on a long press, and the inline title ("Past Seizure") is truncated by the system between the buttons on the iPhone 17e. Bar buttons are also exempt from the custom 44 pt check.
- **Editor Form rows: Dynamic Type "partially unsupported".** Only this finding, only on the three editor tabs and Log Past Seizure. The audit reports it at the usual text size for text in SwiftUI `Form` cells. The same screens pass this check and the layout audit at the largest accessibility size, so the text does grow. Please look at the editor at a large text size.
- The glass Save button's contrast exemption from N6 is unchanged.

## Not checked
- **Nothing on a device.** Please check:
  - drawing on the body map with a finger and with Apple Pencil (iPad)
  - VoiceOver through the editor (the body map is hidden from VoiceOver; its Pickers stand in)
  - the number pad in the duration fields
  - "Add Details" after a real recording
- The full audit matrix (`scripts/audit-matrix.sh --all`) was not run. Run so far: iPhone 18 Pro, iPhone 17e, iPad mini (editor only).
- Once on iPhone 17e, the first launch of a freshly booted simulator showed Home instead of the requested screen; a rerun passed. Once on iPhone 18 Pro, a UI test tapped before a sheet was up; it now waits. Neither is a fault in the app.
- **The 38 editor cases are `proposed`.** The clinical ones (gaps, recovery, profile switching, area rules) need your reading before they are approved (decision 3).

## For you
1. Read the 38 cases in `editor.json` (and `docs/spec/editor.md`), and name any change.
2. The device check above.
3. Read the diff and commit (new branch from `main`). Nothing in it holds real medical data; the editor preview uses fake data.

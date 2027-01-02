# N13–N15 sign-off: video, reports and export, restore and automatic backup

**Built 2026-12-28 (Mac)** in one run, as the plan you approved. What each milestone holds: `N13.md`, `N14.md`,
`N15.md`. Decision D-27 (Video button, prolonged = plan alert minutes, Keychain passphrase, 9-language reports) is in
`decisions/` and `ROADMAP.md`; `CLAUDE.md`'s clinical rule now reads "no extra buttons on the recording screen, except
Video (D-27)".

## Checks done
- iPhone app: build and build-for-testing pass. Watch app: build passes.
- `swift-format lint --recursive --strict`: clean. `scripts/report-strings.py --check`: current.

## Test results (batched run, 2026-12-28, iPhone 18 Pro simulator, with your permission)
- **Packages (`swift test`): all pass.** AuraModel 4, AuraRules 52, AuraCrypto 12, AuraStore 121, AuraReports 11
  (holding the 38 report and 71 CSV vectors), AuraVectors 4.
- **App unit tests (`AuraTrack7Tests`): all 66 pass**, including `AuraVideoTests`, `AuraReportTests` (every report in
  every language) and `AuraBackupTests`.
- **UI tests:** `AuraRecordsUITests` 7 of 7 pass (camera over the recording, report preview and share sheet, CSV,
  question, restore and comparison, wrong passphrase, Clear All). The rest of the suite passes too, including the
  Permissions test with Microphone and the editor tests. In the audits, `testEditorScreens` passes;
  `testPeopleAndModuleScreens` fails on one older item and `testRecordsScreens` fails on the findings below.
- **Audit findings left open** (your rule: contrast is not chased; for a check by eye):
  - "Contrast nearly passed", light appearance at the usual text size only: the tinted Form buttons and the
    system's grey values in rows (Reports: Make the Report, Export as CSV, Period, Report; Questions: Add Question;
    Restore: Backup File, Open the Backup; Import: File; Automatic Backup: Folder, Turn On; Clear All: Make a Backup
    First, Delete All Data). The same finding on the Travel Card's "Country" row is older (N12).
  - "Text clipped" on one element the audit cannot name, on Questions for the Doctor, and on one passphrase field on
    Automatic Backup (usual size only). Neither shows clipped on screen in the audit's layout check (it passes).

## Departures from the plan (please read)
1. **Video cases are in `video.json`**, not `recording.json` (that file's test counts its 40 cases).
2. **One video per seizure:** a second is refused, never replaces the first.
3. **No fake camera in the simulator:** the camera screen says "No Camera" and keeps the phase bar; the UI test checks
   that the screen opens over the recording. Filming and the overlay need your device check.
4. **Questions for the doctor are not on Home** (to keep Home short): they are in More, on the Reports page, on a
   seizure's detail and by Siri. The Siri phrase opens the app and needs the phone unlocked (questions can hold
   medical details).
5. **Period choice on the Reports page** is its own (last 28 days, 3/6/12 months, chosen dates), not History's
   controls; **report charts** are drawn for print, not History's interactive charts.
6. **The report counts, never interprets:** the 6.1 flags "becoming more frequent / longer" are shown as the two halves'
   counts, without the conclusion. Medicine schedules print as OD/BD/TDS/QDS with the times.
7. **38 native report texts are English in the 8 other languages** until they are added to the shared i18n package
   (never invented): `rep.n.adherence, beforeAfter, bilateral, captured, change, changeNone, changed, clinicalHelp,
   clinicalTitle, correction, count, dosesNone, excluded, firstSigns, halves, impaired, language, lastSeizure, left,
   longestFree, month, noSeizures, none, notGiven, per28, phases, preserved, prolongedRule, questions, right, session,
   side, started, stopped, takenPercent, triggers, unknown, withAura` (all `rep.n.*`). The Reports page's own words
   are English, like the other screens.
8. **CSV import takes seizures, symptoms between seizures and check-ins**; the other blocks are listed row by row as
   not imported (medications and the EEG diary move with a backup). Until Care Circles exist, a derived id uses the
   person's id.
9. **A restore is not one transaction:** records merge one by one; merging is safe to repeat, so a restore that stops
   keeps what it did and can be run again (the screen says so). Nothing on the iPhone is ever deleted by a restore.
10. **Clear All Data also removes items that did not open** (the person asked for everything to go); loading still
    never deletes anything (D-24). Lock-screen drop-box entries not yet taken in are left; Clear All is refused during a
    recording.
11. **The automatic backup's folder bookmark is in the Keychain** with the passphrase (both deleted when it is turned
    off); the night run does not require the charger, iOS decides when it runs.
12. **A PWA 7.0.8 backup is not checked** against the native restore (F-802 says "incl. from the PWA").
13. **Buttons are never greyed out** on the new screens (Add Question, Open the Backup, Turn On Automatic Backup,
    Delete All Data): greyed text failed the audit as too faint. Tapped too early, each says what is missing and
    does nothing; Delete All Data still deletes nothing until DELETE is typed (the UI test checks this).
14. **The automatic backup's passphrase fields** ask iOS for a typed password, not a made-up strong one: the person
    must be able to write it down.

## Found and fixed on the way
- A duplicate "Video" badge I had added in N13 to the seizure list (the row already showed one) was removed.
- Force-unwraps in the CSV reader and writer (lint) replaced.
- **The video overlay crashed the test process** (Core Animation tool, `_xpc_api_misuse`). Rewritten with Core Image
  (one label drawn per second, placed on each frame). Checked on a frame: top left, readable, the right elapsed time.
- **Close on the camera screen could not be found by VoiceOver or the tests:** the screen's identifier covered its
  buttons; the screen is now a container.
- Reports page pickers became navigation-link pickers (they were under 44 pt and clipped); the date-order picker on
  CSV import too. The Clear All word field grows with the text.
- "Add a Question for the Doctor" and "Remove the Link" on the seizure detail were under 44 pt (now large).
- The questions were drawn in the tint and failed contrast; they are now plain text with a plain icon.
- Two test fixes: `video-020` expected "0:00" after 1 s (the code was right: "0:01"); the report vector helper
  read a local `HH:MM:SS`.
- **A UI test failed only after the unit tests:** the unit tests' host app opened with App Lock on, and its system
  passcode prompt stayed over the next UI test. A debug build hosting unit tests now has the lock off (release
  builds unchanged). Found by running the test on the last commit in a separate worktree (it passed with every
  change), then with and without the unit tests. A unit test waiting too briefly for the fake records was fixed too.

## Needs you
1. **A look by eye at the audit findings left open** (above), in light appearance.
2. **Read the new cases** (`video.json` 24, `reports.json` 38, `csv-writing.json` 20, `backup.json` 18; all `proposed`)
   and `docs/spec/reports.md`'s neurologist and surgical team section with your clinical adviser.
3. **Device checks:** film during a recording (front/back, sound, the burnt-in times, Video While Locked); play,
   share, delete; a report side by side with `docs/plan/reports-6.1/*.pdf` on the same fake data, printed on paper;
   open a `.atbak` from Files and restore on a second iPhone; turn on Automatic Backup to iCloud Drive and look the
   next morning; the Siri question phrase; Clear All Data on a test phone only.
4. **The 38 report texts** into the shared i18n package (web repository), then `scripts/sync-shared.sh` and
   `scripts/report-strings.py`.
5. **Commit** (new branch from `main`).

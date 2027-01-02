# N12 sign-off: Patients, settings, wellbeing, EEG diary, help

**Built 2026-12-28 (Mac).** Plan, scope and decisions: `N12.md` (approved 2026-12-28 with "go for n12 + execute in
full"). Slices 12.0 to 12.8 were built in order, the whole milestone in one go.

## What was built
- **12.0 Dose check (your approved wording).**
  - `DoseCheck` in AuraRules flags, per dose time, a dose above the broad limit for its unit (10,000 mg, 10 g,
    10,000,000 mcg, 100 ml, 100,000 IU) or more than 3 times / under a third of the same time's dose until now.
  - The form asks before the confirm sheet (or before saving a new medicine): "Check the Dose at 08:00" / "Check These
    Doses", the message lines, **Correct the Dose** (default; goes back to the first flagged field) and **Save as
    Entered**. No number on a button. It never blocks.
  - `rules.md` "Checking a dose"; 16 new cases in `medications.json` (57 in all), `proposed`.
- **12.1 Spec and cases.** `docs/spec/rules.md` gains "Settings", "Wellbeing", "EEG diary" and "Backup reminder".
  New case files, all `proposed`: `settings.json` (28, with the backup reminder), `wellbeing.json` (14), `eeg.json`
  (17).
- **12.2 Model and store.**
  - AuraModel: `Patient` (with the 8 colours), `WellbeingEntry`, `EegSession`, `EegActivity`, `SettingRecord`, in one
    shape; the catalogue lists the moods, factors and activities.
  - AuraRules: `Settings` (keys, scopes, defaults, allowed values, `resolve`, `holder`), `Wellbeing`, `EegDiary`,
    `BackupReminder`.
  - AuraStore: settings (read; write by changing the record that counts, else a new one; a bad value is refused),
    people (list in the order added, add, change, remove with tombstones of every record of theirs: the PWA's list of
    types; medicine change records stay, as in the PWA), check-ins, EEG sessions and activities (one session and one
    activity at a time), the EEG link sweep, and deleting a session (the seizures stay in History, untied).
- **12.3 People (F-601, F-111).** More → People: each person with their colour; tap to edit (name, date of birth,
  emergency contact and phone, colour from 8); Add a Person; Record for This Person; Remove (only with two or more,
  never during a recording, asks first naming the number of seizures and other records; "Remove for Good"). From two
  people on: "Recording For" on Home (a menu), the name under History's title and under "Recording". Switching
  reloads everything and tells the Lock Screen start which person it records for. This device remembers whom it
  records for.
- **12.4 Settings (F-602 to F-607).** More → Settings replaces Set-Up, in groups: People and Identity (who records,
  the carer, "the carer is the emergency contact"), Appearance (System, Light, Dark; text size and language follow the
  system, with a button to the app's page in the Settings app), Recording and Emergency Plan (alert 1 to 11 minutes,
  cluster 2 to 20 within 1 to 240 minutes, Back to the Usual Plan, quick-note labels up to 8, feel each tap),
  Wellbeing and EEG Diary (each on or off per person; the daily reminder and its time), Medications (N11's), History
  and Widgets, Clinician and Reports, Data and Backup (Make a Backup; the reminder, every N days; last backup), App
  Lock (on or off, lock after), Seizure Details (profiles, sets) and Permissions (what Set-Up showed).
  - Every value is a `setting` record. The N10/N11 preferences are copied once from UserDefaults, then left alone.
  - The app lock also keeps its copy in UserDefaults (read before anything is unlocked); a change counts from the next
    time away.
  - **Make a Backup:** a passphrase twice (8 characters or more), then the encrypted `.atbak` file with the share
    sheet (which includes Save to Files). The reminder counts from the moment the file is made.
- **12.5 Wellbeing (F-106, F-406, F-551 to F-554).** More → Wellbeing: Check In; Check-Ins (From, To, edit, delete
  with a question); Overview (days with a check-in, moods by count, each factor on seizure days and on other days,
  with "This shows what came on the same days. It does not show what caused what."); Factors (remove, add your own:
  yes or no, a little to a lot, a number with a unit; Back to the Usual Ten). The check-in: mood (12), how strong, the
  factors, the time, notes. The Home card while on. The daily reminder: local notifications for the next 7 days
  without a check-in, refreshed on every change; it names nothing but the check-in.
- **12.6 EEG diary (F-107, F-214, F-407, F-581 to F-583, F-585).** The Home card (start a session; or running for,
  planned end, the running activity, Start an Activity / Stop the Activity, Open the Diary). More → EEG Diary: the
  running session and earlier ones; a session's screen with what happened in time order (activities; seizures as
  references with their name and length), change or delete an activity, End the Session, delete a session (asks
  first). The link sweep runs on every refresh, so also when a recording ends.
- **12.7 Help, About, What's New, backup reminder, results (F-110, F-901, F-902, F-906).** Help in 11 expandable
  sections, written for this app. About: version (three parts), what the app is, "records and reminds; it does not
  diagnose or treat", licence and source links. What's New on Home once per version (then in Help). The backup
  reminder card when due: Back Up Now, Remind Me in 3 Days, Turn Off. Results: a save closes the sheet and VoiceOver
  says "Saved"; a failure is an alert saying nothing was changed.
- **Preview data:** Sam Example and Kim Example, three check-ins, a running "Ward EEG" session with Reading, a fake
  seizure during it and Resting after. Debug screens `-aura-screen people`, `person-form`, `settings`, `wellbeing`,
  `check-in`, `wellbeing-overview`, `eeg-diary`, `eeg-session`, `help`, `about`, `home-cards`; Xcode previews
  "People and modules on Home" and "Settings".

## Changed after your review (2026-12-28)
1. **Settings laid out as the Settings app:**
   - The top row is the person.
   - Then grouped rows with coloured icon tiles and their current value (Appearance "Automatic", Recording "Carer",
     Emergency Plan "5 min", Wellbeing "On", Backup "Never", App Lock "On"), each opening its own page.
   - Choices with few options are inline checklists on their page (theme, who records, lock after).
   - The groups:
     - Appearance and Language;
     - Recording, Emergency Plan, Medications, Wellbeing, EEG Diary, History and Widgets;
     - Carer, Clinician and Reports, Seizure Profiles, Saved Symptom Sets;
     - Backup, App Lock, Notifications and Alerts.
2. **Language was not tested and could not have worked.** The app declared only English, so iOS showed no
   Language row on the app's page in the Settings app.
   - Now `CFBundleLocalizations` lists the 9 languages.
   - Tested in Norwegian (`-AppleLanguages (nb)`, which is what the per-app setting sets): the shared labels switch
     (Rolig, Søvntimer, Sykdom / feber), but **the screen strings stay English** (decision 8), so a screen is mixed.
     See "Needs you".
3. **Medication form in sections:**
   - Medicine;
   - Schedule: How Often, and Days as one row ("Every Day", "Weekdays", or the days) that opens a checklist, as
     Repeat for an alarm;
   - one section per dose ("Dose 1 of 2": time, amount, unit);
   - Daily Total;
   - Reminders;
   - Emergency (rescue medicine, show on the emergency screen).
4. **The two reminder switches** now say what they are:
   - "Remind at Dose Times" in the medicine's form, for that medicine;
   - "Dose Reminders on This iPhone" in Settings → Medications, with Remind With.
   - Turning a medicine's reminder on also turns this iPhone's on (asking for notifications), so a reminder set in
     the form is never silently off.
5. Section headers in the new screens used the system's dimmed header style; they now use the app's (as N11's).

## Found and fixed while building
1. **The plan shown in Settings did not follow a change**: it read the recording's copy, which SwiftUI does not watch.
   It now reads the settings; the recording reads the same values.
2. **A first-load race in the model tests**: a test wrote a setting while the preview's first load was still
   reading the settings, and the load then overwrote it on screen (the record was right). The test helper now waits
   for the first load. In the app the same can only happen in the first moment after launch, and the next refresh
   puts the screen right.
3. **Card buttons** used the tint colour for their text on grey, which failed contrast in N11; they now use the text
   colour, as Home's other cards do.

## Your decisions after the review (2026-12-28, logged in ROADMAP.md)
1. **A dose's day is stored** (`scheduledDay` on every dose log), so late marking and Dose History edits can no longer move a
   dose to another day (found while testing: the day was guessed from the time taken). A tick more than 12 hours from
   its slot asks first; such a dose is `early`, "Taken Early". Spec and cases in `docs/spec/`, `proposed`.
2. **Caregiver** in every on-screen text (stored codes `carer`/`self` unchanged); Who Records offers "A Caregiver" or the
   person's name. The caregiver's details move to the person's page in People, one per person.
3. **Slice 12.9: the set-up wizard**, on first launch and from Settings → Set Up Again (change this person's set-up, which
   never touches a record, or add a new person).
4. **History:** "Kind" is "Seizure Type"; From and To are pickers shown directly, by date and time (spec `proposed`).
5. The system's compact date picker is not counted for the 44-point rule (like the segmented control).
6. **Screen strings translated into the 9 languages** as their own step before beta; native-speaker review marked.
7. The About source link `github.com/Grey-Matter-AS/AuraTrack7-iOS` is confirmed.
8. UI tests and audits run only with your permission, after fixes are batched.

## Built after your answers (2026-12-28; compile, package tests and lint only, nothing run in the simulator yet)
1. **Dose day:** `scheduledDay` on every dose log; rows, the fill-in and reminders use it (a log without one falls back to
   the nearest slot). Marking a dose more than 12 hours from its time asks first ("Mark This Dose as Taken Now?"); taken
   more than 12 hours early it is `early`, "Taken Early" in the list, Dose History and adherence. Merge rank: taken,
   early, late, assumed, missed. `rules.md`, `data-model.md`, `merge.md`; `medications-058` to `066`, `proposed`.
2. **Caregiver** on the person's page in People (name, phone, "Also the Emergency Contact"; with it off, the emergency
   contact's own fields), one per person; the Settings row is gone. The emergency screen does not show a contact yet:
   the old footer saying so was removed.
3. **History:** From and To are date-and-time pickers shown directly; a limit is a day or a minute, both inclusive.
   `history.md`; `history-059` to `062`, `proposed`. "Kind" is "Seizure Type".
4. **Set-up wizard (12.9, X-111):** welcome, the person, who records with the caregiver and emergency contact, the
   emergency plan, what to use (add a medicine, wellbeing, EEG diary), alerts, backup reminder and app lock, done.
   Each page starts with what is stored; Next saves that page; Close is always there; a recording closes it.
   Settings → Set Up Again asks "Change [name]'s Set-Up" or "Add a New Person". Debug screen `-aura-screen set-up`.
5. **Brand:** `AuraWordmark` (the hornbill mark and AURATRACK7 with the accent line under ATR, as the PWA's bar) on Home
   and the Watch; one text that scales instead of breaking, the mark above the name on a narrow screen.
6. Found while testing: two first loads could each make a person; making the first person is now one step in the
   store (`ensurePatient`, with a test).

## Terminology review (2026-12-28; compile, lint and the new test's check only, nothing run in the simulator)
Your 17 answers are in `glossary.md` and logged in `ROADMAP.md`.
1. **Wording pass** over every screen string (22 files): Back to Usual Self; Cancel This Recording and Cancelled;
   Entered Later and Log a Past Seizure; Medication(s), Stop Medication and Restart Medication; Type Not Set and Needs
   Details; Unknown; Care Team and Reports with a Doctor field, "your doctor" in sentences; Add Between-Seizure Note;
   The Person; Haptics, with a footer; Control Centre. Comments, accessibility ids, setting keys and stored codes are
   unchanged. Three UI tests use the new labels.
2. **`AuraTerminologyTests`** (app unit tests): fails when a retired term is in a screen string; a second test
   checks that it read the sources at all. The same check run as a script now finds nothing in 2,213 literals.
   **App unit tests run once (iPhone 18 Pro, at your permission): 45 of 46 passed.** The failure was the new test's
   own pattern (Swift's `Regex` has no lookbehind); fixed, not rerun at your choice. UI tests and audits not run.
3. **Not changed:** the ILAE seizure names from the shared i18n copy still say "Generalized" (a web-repository change,
   then a sync); the editor's own "Generalized" answer stays with them until then.
4. **Roadmap:** N12.13 (the emergency plan's content, planned with you first), N9 part 1 (the Watch recording) right
   after N12, the classification check (N22), clinical review and caregiver testing (N23) before beta.
5. To check by eye when the audits run: "Add Between-Seizure Note" is longer than "Log Symptoms" on Home's round
   button; "Cancel This Recording" is also the editor's button for a seizure that was entered later.

## After the milestone review (2026-12-28, D-26)
- `UISupportsFullScreenInAssistiveAccess` added to the app's `Info.plist` (X-117); the app builds and the key is in the
  built app. **Device check:** add AuraTrack7 to Assistive Access (Settings → Accessibility → Assistive Access) and try
  Home, a recording and the emergency screen; it cannot be tried in the simulator.

## What was checked (2026-12-28)
| Check | Result |
|---|---|
| `swift test` AuraRules (with 57 medication, 28 settings, 14 wellbeing, 17 EEG cases) | pass |
| `swift test` AuraVectors (the case files' lint) | pass |
| `swift test` AuraStore: 90, 14 of them new (settings, people, removal, check-ins, EEG, the sweep) | pass |
| App build, test build | pass |
| App unit tests: `AuraPeopleModelTests` (11) | see below |
| UI tests: `AuraPeopleUITests` (6) and the two dose-check tests | see below |
| Layout and accessibility audit of the 11 new screens | see below |
| Watch app build | see below |
| `swift-format lint --recursive --strict` | clean |

## Departures from the PWA (please read; all in the `proposed` cases or `N12.md`)
1. **A device setting is this device's only** (decision 2); the PWA reads any device's.
2. **Theme defaults to System** (decision 3); the PWA's default is Dark. Text size, language and formats follow the
   system; the PWA's stored values for them are kept untouched.
3. **The emergency plan is read as the Care Circle's** whoever wrote it, also when the PWA wrote it as a device setting.
4. **The newest stored value counts even when it is not allowed** (the default is used, not an older value).
5. **Colour names and screen strings are English** for now (decision 8); moods, factors and activities come in the 9
   languages.

## Known limits
- The backup counts as made when the file is made, not when it was saved somewhere: the share sheet does not say.
- Restore and CSV import are N15.
- Reports (the neurologist's options are stored now) are N14.
- The About screen links to `github.com/Grey-Matter-AS/AuraTrack7-iOS`; please check that this is the public source
  address you want.

## Needs you
0. **Decide on the screen strings.** With the Language row working, choosing Norsk gives Norwegian labels and
   English screens. Recommended: bring the screen-string translation forward (the shared i18n package already holds
   many of these texts for the PWA), as its own step before beta; or hide the Language row until then.
1. Read the new `proposed` cases (`settings.json`, `wellbeing.json`, `eeg.json`, `medications-042` to `057`) and the
   departures above.
2. On a device: the daily wellbeing reminder; Make a Backup → Save to Files; the app lock after changing it; switching
   people, then a Lock Screen start (it should record for the person chosen).
3. Rerun the whole UI suite when the Mac is quiet (N11's open item, and now N12's screens).
4. Commit.

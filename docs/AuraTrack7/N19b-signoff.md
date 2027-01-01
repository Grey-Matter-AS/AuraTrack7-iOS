# N19b sign-off: the full test round

**Run 2027-01-01** (your "go for 19b and all fixes", after the QA and security round of the same day).
Not committed. What N19b asks is in `ROADMAP.md`; this page says what was done, what was found and
fixed, and what is still open.

## Fixed in this round
Each fix has a test that fails without it.

### Security
- **The app lock leaked to accessibility.** While locked, Home's controls stayed in the accessibility
  tree under the lock screen (the system tab view ignores `accessibilityHidden`), and a sheet open when
  the app locked, or went to the app switcher, was drawn **above** the lock and the privacy cover. The
  lock screen and the privacy cover now have a window of their own above the app's (above its sheets and
  alerts); the app's window is hidden from VoiceOver, Switch Control and the keyboard meanwhile, and stays
  alive beneath, so a form half filled in is still there after unlocking (`AuraProtectedView.swift`,
  `AuraShield`). Test: `testAFailedUnlockShowsNoData` (no data in the tree, a tap on History shows
  nothing, ⌘N does nothing).
- **C2: caregivers' reminders after the seizure ended.** End Seizure now sends a new alert kind,
  `seizureEnded`, through the relay ("Seizure ended · Started at …, lasted …. Recovery is being timed."),
  which withdraws each caregiver device's own long-seizure reminder. From the iPhone, and from a Watch
  recording through its iPhone (the Watch's alert message now carries the end of the seizure). Tests:
  `endSeizureIsReportedOnceAndTheEndOfTheRecordingAfterIt`, the Watch alert message round trip.
- **Bonjour tag could be followed from place to place.** The fixed per-circle value is now a fresh nonce
  for each search plus a keyed code over it (`auratrack bonjour v2`): Care Circle devices still find each
  other, and no one else on the same Wi-Fi can link two adverts. `sync.md` rule 12 and vector `sync-003`
  updated (status `proposed`). Tests: `BonjourTagTests`.
- **The app lock setting** moved from UserDefaults (a plain file a Finder backup carries) to the Keychain,
  this device only; anything missing or unreadable means on after a minute. Tests:
  `AppLockStoredSettingsTests`.
- **Backups:** a file asking for fewer than 100,000 rounds is refused as damaged, and nothing is sealed
  with fewer; a new backup's passphrase is refused if anyone would try it first (a repeat, a run such as
  `12345678` or `qwertyui`, a common password such as `password` or `epilepsy`), and the backup screens
  say why. Tests: `CryptoTamperTests`.
- **A failed Keychain save of the Care Circle's alert settings** is now shown on Home, not silent.
- **Unit-test shortcut in release builds:** the check that skips the passcode for Care Circle changes
  when an XCTest variable is set is now debug-only; previews and UI tests skip it through an in-memory
  Care Circle instead.

### Data
- **CSV data version (D-34):** an export starts with an `AURATRACK` block holding `dataVersion`; a file
  from a newer version is refused before anything is written ("This file was made by a newer version of
  AuraTrack7. Update the app to import it."), an unreadable version imports nothing, a hand-made file
  without the block is read as before. `csv.md`, D-34 and vector `csv-writing-014` updated. Tests: 4 in
  `CSVEdgeTests`.
- **Entries from the Watch lost when the iPhone could not save them** (an Automatic Recording outcome, a
  quick EEG diary entry): the Watch had already let go. They are now kept in memory, tried again with
  the next Watch message and at every load, and Home says how many wait. Test: `AuraWatchRetryTests`.
- **A medicine change and its change record are one save** (your decision, 2027-01-01): the store has
  transactions now. The file storage writes the batch as one journal file first (atomic), then the
  items; a batch cut short by a crash is finished when the store next opens. Both are saved or
  neither is, with no undo step that could fail. Replacing a medicine (the old one stops, the new one
  starts) is one save too. Tests: 2 in `MedicationStoreTests`, 2 in `StorageDamageTests`.
- **Care Circle log lines are never dropped** (your decision): a line the disk refuses is kept with its
  own time and saved with the next change or the next reload, in order, once each (one saver at a time,
  so two changes at once never write a line twice). If iOS ends the app before then, a waiting line is
  lost. Tests: `CareLogRetryTests` (2).
- **The seizure editor keeps unsaved changes on this device** (your decision): a second after the last
  change and when the app leaves the foreground, the changed fields (what Save would write) are kept,
  sealed with the device key, as their own kind of item: not a record, so never synced, backed up,
  counted or in a report. The next time the editor opens: "You have unsaved changes from [time]. Continue
  with them, or delete them? The saved seizure has not changed." Continue lays them over the seizure as
  it is saved now and says so if another device changed it meanwhile; nothing is saved until Save. Save,
  Leave, Cancel This Recording, Clear All Data and deleting the seizure remove them. **Wording:** the
  buttons are Continue and **Delete Changes**, not "Discard": the glossary keeps Discard away from the
  seizure itself (the terminology test failed on it). Tests: 4 in `AuraEditorModelTests`, 2 in
  `EditorDraftTests`.

### Found by the UI tests
- **Medications after a restart:** a person whose last tab was Medications landed on More, because the
  tab was checked before the medicines had loaded. It now waits for the first load (`isReady`).
- **Who Uses This Device in previews** asked for the passcode, which a UI test cannot type: the 3
  Care Circle UI tests never got past it.
- Stale tests: Help's wording, the editor test's search (it tapped a row before the search text was in),
  the recording tests' Simple/Advanced mode.

### Clipped text and retired terms (2027-01-01)
- **The catalogues are the app's own:** `AuraTrack7-Shared/` and its sync script are removed; the labels
  and report texts live in AuraKit (`Labels.xcstrings`, `Reports.xcstrings`). Retired terms in them are
  fixed (carer, drug, "For the clinician"), and the terminology test now fails on any of them.
- **Settings rows:** the value goes on its own line under the title when the two do not fit side by side,
  and always at accessibility sizes. Remind With opens a list of choices at those sizes.
- **Recording on a narrow iPad:** the Emergency Plan goes under the controls when the window is narrower
  than 820 points or the text is at an accessibility size, so the recording has the full width. The
  plan's texts, the phase buttons and the Quick Notes wrap onto as many lines as they need. (Marking
  the recording modal for VoiceOver was tried and taken out: with it, every text on the recording was
  reported as clipped.)
- **Values on one line:** the trip card's Emergency Number (the number under the words when it does not
  fit), History's View menu, the questions for the doctor, the wordmark's letters (one line by their
  fixed size, no line limit), and every label on Home, in Settings and on the recording screen (a
  wrapping label style in AuraKit).
- **History's From and To at accessibility sizes:** the title, then the date, then the time, each a
  system picker, as you chose. Where even the date alone is wider than the column (an iPad mini's list:
  325 points in 308, which pushed the whole column 8.5 points off the screen), the row shows the title
  with the date and time underneath and a tap opens the system calendar in a sheet.
- **History's Seizure Type row:** the type's name under the title when they do not fit side by side;
  at the largest sizes it broke words in the middle.
- **The person switcher and Home's cards:** the texts in the switcher's label, the Emergency Plan card,
  the wellbeing card ("Today", "No wellbeing check-in"), the EEG card and What's New wrap onto as many
  lines as they need.
- **Home in a narrow window** (one third of an iPad mini, about 250 points): the three round buttons go
  one under another below 300 points, and the wordmark takes a smaller size when its full size does
  not fit (the "7" was cut off and the buttons ran off both edges).
- **The EEG diary's Open the Diary** is a system button that Home pushes from, not a link in the row
  (the iPad drew the link as a plain row, 20 points tall).

### What the audits now leave out, and why
- The iPad sidebar's tab names: clipping only (your decision, see System limits); and under the
  full-screen recording, where the tree still lists them though nothing of them is drawn (checked on the
  iPad mini's screen recording).
- Text inside a system date picker ("Today", its own label): clipping only, like segments and steppers.
- Secure fields: clipping only (see System limits).
- Under the full-screen recording in a regular-width iPad window, a clipping finding that names no
  element, only while the sidebar's names are in the tree (the sidebar is under the cover and not
  drawn). At compact width, with no sidebar, the same finding still fails.
- The editor in an emulated compact window (History at one third, half, or two thirds in portrait):
  the test's window emulation cannot hold a sheet, so the editor covers the whole screen and the
  list beside the window; the audit reported that content. The editor is audited at compact width
  on every iPhone. The emulation itself no longer draws a divider or filler beside the window (the
  audit listed them as elements without a description).
- An overlap that lies inside a navigation bar: at the largest sizes the page scrolls up under the bar's
  own buttons, as it does under the tab bar.
- The layout audit waits until the controls stop moving (at most 5 seconds) before it reads frames: a
  window changing size or a column sliding in gave overlaps that were not on screen.
- A screen's anchor is scrolled to when the largest text pushes it below the fold; a sidebar page under
  the system's More is found by its navigation bar.

### Warnings as errors in every package
All nine packages now build with `.treatAllWarnings(as: .error)`. It found an unused rollback result in
`MedicationStore` and two test warnings; all fixed.

## Results
| Run (2027-01-01) | Result |
|---|---|
| AuraStore, AuraSync package tests | 152 of 152, 90 of 90 pass |
| App unit tests, iPhone 17 | 139 of 139 test cases pass |
| swift-format lint (strict) | clean |
| UI tests and audits, iPhone 17e (smallest screen), all 90 | 73 pass, 9 skipped (iPad only), 1 expected failure (Escape, see Open), 7 fail on contrast only: 11 "failed" and 24 "nearly passed" findings, nothing else |
| iPad mini: largest text size | contrast only (History's "Filters") |
| iPad mini: windows of one third, half and two thirds, both orientations | contrast only (after the fixes above) |
| Watch UI tests | 2 of 3; the third fails only on the known crash of the Watch widget extension (see Open) |

**Not run this round, at your request (stopped after iPhone 17e so you can build on):** the other seven
devices of the matrix (iPhone 17, iPhone Air, iPhone 18 Pro, iPhone 18 Pro Max, iPad mini full suite,
iPad Air 11-inch, iPad Pro 13-inch) and the second pass. Run them with `/tmp/aura-matrix/run.sh`
or `scripts/audit-matrix.sh --all` when the build is settled.

## Open
- **The Watch control widget crash** (the third Watch UI test): caused by running an unsigned build
  (`CODE_SIGNING_ALLOWED=NO` leaves the extension without entitlements, the Shortcuts service refuses it,
  WidgetKit stops it). No code change. Every test run (iPhone, iPad, Watch, the audit script, CI) is now
  signed to run locally (`CODE_SIGN_IDENTITY=-`, no account), so the apps carry their entitlements;
  **all UI test and audit results above were from unsigned apps and are rerun.**
  Shown fixed with a signed build on the Watch simulator (no crash, the control's template made); the
  three Watch UI tests still to rerun.
- **Escape in sheets (iPad keyboard):** in the simulator, Escape sent by the UI test never reaches a
  sheet's Cancel (nor a menu command tried for it); ⌘N does. The test marks this as a known issue
  (`XCTExpectFailure`) until it is tried with a real keyboard (checklist below). N19's "Escape is Cancel
  on all 61 toolbars" is not proven.
- **The Watch widget crash:** `AuraTrack7WatchWidgetsExtension` crashes on its control
  (`ControlWidgetButton` with `WatchOpenAndStartIntent`) in the simulator, which fails the third Watch UI
  test. Not fixed in this round.
- Contrast "nearly passed" findings from the audits (listed under Results): a later pass.

## System limits (accepted)
- **Secure fields are one line:** the automatic backup's passphrase fields cannot wrap (iOS hides what
  is typed and draws one line). The audit skips only the clipping check, only on secure fields.
- **iPad sidebar names at the largest text sizes:** in landscape the system's tab sidebar
  (`.sidebarAdaptable`) cuts off "Home" and "Questions for the Doctor". iPadOS sets the sidebar's width;
  a long press shows the full name in the Large Content Viewer. Names kept (your decision, 2027-01-01).

## Your device checklist
What a simulator cannot show, with the checks still open from N4 to N19:
1. **App lock:** lock on, leave the app for over a minute with a seizure form open, come back: the lock
   covers the form; unlock: the form is as you left it. The app switcher shows the plain cover.
2. **VoiceOver on a locked app:** nothing but "AuraTrack7 is locked" and Unlock is read.
3. **Lock Screen start** (N7), alarms at 4 and 5 minutes with the phone locked, the 12-minute stop.
4. **End Seizure with a second device in the Care Circle** (once the relay is deployed): the caregiver
   gets "Seizure ended" and no long-seizure reminder at 5 minutes.
5. **iPad with a keyboard:** ⌘N opens Log a Past Seizure; **Escape closes it**; Return saves; no key ends a
   recording; two windows share one recording.
6. **Apple Watch:** a recording, End Seizure on the watch (the iPhone's Care Circle hears it), a quick EEG
   entry, complications, Double Tap, heart rate, Automatic Recording.
7. **Two iPhones joining a Care Circle** over Wi-Fi (the new Bonjour tag), Local Network permission.
8. **Backup:** make one with a weak passphrase (refused with the reason), then a good one; restore it.
9. Health reading, scanning a medicine box, the 3D body map, Pencil hover (from earlier sign-offs).

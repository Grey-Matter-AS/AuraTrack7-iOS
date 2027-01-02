# N16c sign-off: the Care Circle (D-33)

**Built 2026-12-31** (`docs/spec/care-circle.md`; plan, stages and the **(D)** choices in `N16c.md`). Not
committed. You approved it for build; the choices marked **(D)** were made so the work could go on, and
you may change any of them.

## What was built
- **The model** (`AuraSync/CareCircleRules.swift`): signed `careState` and `personDevices` chains (one record
  per change, `<id>:<seq>`), checked by every device from its pins (trust on first use); `CareRules` for
  every change (rules 6–17); `SharingPolicy` on the new rules: a device holds a patient when one of its
  people is the patient or a linked caregiver, whole (no categories); who decides; exports; deleting
  (rule 12); alerts. A patient no one has set up is shared as before, with a notice (rule 24).
- **Actions** (`CareCircle+Care.swift`): link, unlink (or a request a second caregiver agrees to), agree,
  decline, consent (switch, handover, Undo), Caregivers May Share Reports, agreed in person, device lists,
  caregivers, the care log. Joining signs the new device's person link.
- **Kept from N16b:** filtered sync (protocol 2), tidying after sync, videos home, update files, backups.
- **Screens:** Care on a patient's page (Set Up Care, Can Consent, Not Yet Confirmed, Agreed in Person,
  link, unlink, requests, the log); caregivers in People; Home notices (Who Uses This Device, Undo, Set Up
  Care, requests, waiting to go home); Add a Device asks **Who Will Use It?** and **Emergency Phone**;
  Reports export only for those who decide (exports by others are logged); **Care Circle** everywhere on
  screen; the wizard's welcome has **Join a Care Circle**, and a person added in a circle is asked "Can
  [name] consent?".
- **Recording Mode:** Settings → **Recording Mode** (Simple by default, or Advanced; this device only;
  also asked in the set-up wizard); outside a circle **Who Uses This Device**. `recordedBy` is `self` when the recording's patient
  uses this device. The per-person Who Records setting is gone.
- **Removed:** keepers, grants, the ten categories, `sharing.json`, the Keeper and Who Can See What
  screens, `care-circle-person` (now `care-person`).
- Docs: `care-circle.md` (rules 14 and 17 sharpened, below), D-33, `data-model.md`, the glossary's Care
  Circle terms, `sharing.md`'s note.

## Tests
- AuraSync 77 pass: `CareCircleTests` 7 (with `care-circle.json`, 29 cases `proposed`), `CareSyncTests`
  9 (incl. the property test that no device holds a patient without a link), `CareTidyTests` 3,
  `CareVideoTests` 5, **`CareScenarioTests` 35, one per edge case of `care-circle.md`**, and the rest.
- AuraStore 128, AuraRules 73, AuraVectors 4 pass. The app's unit tests pass except the known clock-bound
  `aDoseNotYetLoggedGetsOneLog` (fails after 20:00, from N11; not N16c).
- iPhone (with tests) and Watch build; `swift-format lint --strict` clean on the changed files.
- **Not run (your rule):** `AuraCareUITests` (Set Up Care on the preview screen `care-person`) and the
  layout audit.

## Found while testing (fixed)
- **A removed device's past changes stopped counting on replay.** A device that joined after a removal
  read the chains from the start, refused every state the removed device had signed, and so saw the
  patient as never set up: **shared with every device** (rule 24). Now a removed device's change counts
  when it was signed before the removal (the stamp of its `removed` state); after it, never.
- **Chains were read ahead of each other.** A device list could move on before the care state signed
  before it had counted, while the patient still looked "decided by everyone". Now changes are taken one
  at a time, earliest signed first (device lists first at the same moment).
- **A caregiver could add his own device to a patient who consents** once she had lost every device (the
  in-person exception made him count as deciding). Now only the patient's own device changes her device
  list; she comes back with the recovery kit (rule 17). Case 28 by another route.
- A caregiver's seizure is kept until its video has reached home (from S3).

## Your choices to check ((D) in `N16c.md`)
- Each change is its own numbered record, so a device that missed changes still accepts them in order.
- A device that joins from the wizard first made an unnamed, empty person: it is removed once the circle's
  people have come, only while still unnamed, without records and without care.
- The wizard asks "Can [name] consent?" only for a person added in a circle; without a circle the Home
  notice asks later.
- Outside a circle, who uses the device is one device setting (`selfPatient`).
- The Watch's recording screen follows the phone's `recordedBy` for the current person (its wearer).

## Open
- **Rule 12 deletions are checked on screen only.** A tombstone is not signed, so a changed app could
  delete a patient without the second caregiver; the other devices would take it in. To sign deletions
  of patients later.
- A removed device still holds the old epoch's key; a change it signs after removal is refused, but one it
  backdates to before its removal (and after the last state others pinned) would count. Note for the
  threat model.
- The circle's first device must say **Who Uses This Device?** before care can be set up (the Home notice
  and Set Up Care lead there).
- **Your device check:** two iPhones: make a circle on one, set up a child with you linked, add the second
  as Dad's device, check it holds nothing of the child until linked; link, sync, check everything arrives;
  switch an adult to "can't consent" from a caregiver's phone and Undo it on hers.
- New screen strings are English until N20; the care-circle vectors are `proposed`; ⚖ points in
  `care-circle.md` go to the lawyer and the regulatory adviser before beta.

## First-launch review (2026-12-31, after the build; all approved)
- **No empty person on first launch.** Outside a Care Circle the first person's id is reserved and
  nothing is written; the wizard makes the person under it, and a seizure timed before set-up gets its
  person record at the next load, so nothing is lost and Start always works. Inside a circle no person
  is made: a device holding no one says "No one is linked to you yet" and records for no one. Joining
  with an unnamed person who has records asks for their name first.
- **The emergency plan is each person's own** (your choice: focal and tonic-clonic plans differ);
  `rules.md` settings scope, `settings.json` 010–012.
- **The wizard asks first "Who are you setting this up for?"** (Myself / Someone I Care For, nothing
  chosen); the wording follows; it sets who uses this device and so Simple or Advanced.
- **One answer to "Who uses this device?"**: Make a Care Circle takes the wizard's answer, leaving a
  circle writes it back; the screen asks "Yes, Sam's Own" or "I Am [caregiver]".
- **Make a Care Circle goes on to a guided page:** this device, who has seizures, who cares for them.
- **Consent has no default** in the wizard and in Set Up Care.
- **Add a Device asks who uses this device first** instead of showing a code for no one.
- **After joining, the wizard goes on** with Permissions, Backup and the App Lock.
- Small: "Main Caregiver" (the emergency screen's contact) named as such and offered as the name when
  adding yourself as a caregiver; "Uses This Device" on when opened from Who Uses; Home's "Finish
  Setting Up" after Not Now; "this device" instead of "this iPhone"; the join footer names the welcome.
- Tests: app unit tests 94 pass (5 new) but the clock-bound one; AuraStore 128, AuraSync 77 pass;
  iPhone and Watch build; lint clean. **UI tests updated, not run:** `AuraPeopleUITests` and
  `AuraWellbeingUITests` (the new first page), `AuraCareCircleUITests` (the guided page, Who Will Use
  It), `AuraCareUITests` (consent Yes or No).

## Second look (2026-12-31, your remarks after the first-launch review)
- **Recording Mode has two choices:** Simple (the default on every device) and Advanced. Automatic is
  gone. Settings → **Recording Mode**; the wizard's first page asks it too. `settings.json` 001 and the
  unit test follow; `care-circle.md` rules 18 and 21 and edge cases 1, 8 and 13 say so.
- **The person page asks "Whose Seizures Are We Recording?"**
- **The emergency plan page is redone** (Settings and the wizard, which now uses the same page, titled
  Emergency Plan):
  - a help note at the top with an info icon: who sees the plan, write it with the doctor or epilepsy
    nurse, any part may wait;
  - each written part (What to Do During a Seizure; Rescue Medication, When and How to Give It; When to
    Call for Help) is a row with a pencil icon, showing what is written or "Not written yet. Tap to
    write it.", opening its own page with a framed text box, what to write, and a character count
    (1000, 500, 500);
  - Start From General First Aid sits on the first-aid page and asks before replacing anything;
  - Emergency Number is a labelled field; sections Calling for Help, Contacts, Checked With the Doctor,
    Show on the Lock Screen; footers rewritten.
- Fixed on the way: the wizard's **Join a Care Circle** showed only when no Care Circle object existed
  (`phase == .none` compared the optional, the compiler's warning); now it shows whenever this device
  is not in a circle.
- **The two unsteady app tests are fixed:** `aDoseNotYetLoggedGetsOneLog` read the Mac's real clock;
  after 20:00 both of today's seeded doses were past and filled in as missed, so none was left to mark.
  It now sets its clock to noon today. `theKeptCardGoesStaleWhenThePlanChanges` (and every test helper)
  polled for up to a few seconds for "a person exists"; under load the preview's loading could still
  write after the test's own change. The preview now keeps its setting-up task (`previewSetUp`) and
  the tests wait for it to end (`AuraAppModel.ready` in `AuraTestModel.swift`); the preview takes an
  optional fixed time (`at:`). Twelve polling loops are gone.
- Tests: app unit tests 95 of 95 pass, three times in a row at 23:32 (285 runs); AuraRules 73,
  AuraStore 128, AuraVectors 4; iPhone and Watch build; lint clean. UI tests and audits not run.
# Stories review: findings

## Usability walk, part A (2027-01-02, iPhone 17 simulator, iOS 27.3)

Covered: set-up wizard (through Care Circle > Add a Person With Seizures; the simulator already held
data, so not a true first launch), Home, recording (Simple mode), Add Details and the editor, Log a
Past Seizure, History, Help and About, Home at the largest text size. The simulator's passcode was
unknown, so every passcode prompt was cancelled. Part B (medications, wellbeing and EEG, emergency
plan and trips, reports, backup, Settings, the Care Circle page) was cut off by a usage limit and
left no report; it is still to run.

| # | Severity | Screen | Finding | Proposed fix |
|---|---|---|---|---|
| 1 | Blocker | Wizard, care step | With the passcode prompt cancelled (shown twice), the wizard carries on to "All Set". Care is left not set up, with no warning. | Stop at the failure with Retry / Skip for Now; no "All Set" while care is not set up; one prompt per wizard |
| 2 | ~~Major~~ likely not a bug | Belongs To > Add a Caregiver | With the passcode prompt "cancelled", the Caregiver was added anyway. **Checked in code:** Add a Caregiver and Set Up Care go through the same guard (`change` → `confirmChange`). The user typed the passcode twice during the walk, so this prompt was most likely passed, not cancelled. | Re-check once with a cancel |
| 3 | Major | Care Circle, device row | "Records for no one yet · No health data" on a phone holding two people's records | Word it by the real state |
| 4 | Major | Set Up Care | The wizard's "Can consent: No" is not kept; Save is disabled | Keep the answer, or ask in one place |
| 5 | Major | Recording (Simple) | Label says "Aura" for the whole recording; saved as Aura 0:00 + seizure 0:58; the wizard never offers Recording Mode | Show "Seizure" (or no phase) in Simple; offer the mode in the wizard |
| 6 | Major | Recording, Quick Notes | Tapping "Fell" gives no visible feedback (it is saved) | Selected state with the time |
| 7 | Major | Log a Past Seizure | Doesn't say who the seizure is for | "For [name]" and the person switcher |
| 8 | Major | After Save / Add Details | The editor sheet opens about 1 s late and takes the next tap; Home flashes first | Open at once, or only on tap |
| 9 | Major | Emergency plan text editor | Done does nothing (only Back leaves) | Done saves and goes back |
| 10 | Major | Permissions on a Caregiver device | Apple Health offered, though Caregiver devices never read Health | Hide it there, or say whose data |
| 11 | Major | Permissions | Time Sensitive and Critical Alerts "Not Asked Yet" with no action | An action, or "Asked when needed" |
| 12 | Minor | Add a Caregiver, Add Medication | No Cancel; only swipe down | Add Cancel |
| 13 | Minor | History delete | Confirmation popover without Cancel, covers the list | Confirmation dialog with Cancel |
| 14 | Minor | Editor "…" menu | "Cancel This Recording" next to the editor's Cancel; "Save Timing Only" unclear | Rename; explain |
| 15 | Minor | Titles | "Backup and Ap…", "Could the Person Remember It After…" clipped | Shorter titles; question in the body |
| 16 | Minor | Editor symptom row | Three round buttons squeeze the text to 5–6 lines | Menu; hide up/down for one symptom |
| 17 | Minor | Add a Person | Next blocked by an off-screen question; birth date starts today; colour repeats another person's, no swatches | Mark required; earlier year; unused colour; swatches |
| 18 | Minor | Body map | Adult figure for a child; arms hard to hit | Child figure; bigger hit areas |
| 19 | Minor | Times | Mixed formats (0:58, 00:00:58, 1:49:43, 01:49:43) | **HH:MM:SS everywhere** (the project's rule: `parity.md` "Times", F-102, F-306): History rows, the timeline, the widget, reports. The live timer and the video overlay stay m:ss by `recording.md` |
| 20 | Minor | Review | Empty phases listed; Quick Notes missing | Hide empty; include notes |
| 21 | Minor | Wording | Lower-case "caregiver"; "A Seizure That Was Not Recorded" vs "Log a Past Seizure"; "the Person" instead of the name; "0 long"; symptom casing; two wizard steps both "Emergency Plan" | Glossary terms, names, one casing |
| 22 | Minor | Start From General First Aid | Asks to replace an empty text; text appears 1 s later | No question when empty |
| 23 | Minor | History | Person header is not a switcher; tabs change per person | Person menu; stable tabs |
| 24 | Minor | Care Circle | "Add a Device" has no icon; Sync Now spins on first visit | Icon; result or timeout |
| 25 | Minor | Home at AX5 | Nothing clipped, but icons beside text make 5-line rows; dose rows oddly centred | Icons above text at AX sizes; leading alignment |
| 26 | Minor | Medication | Saved without an amount, no hint; "1 medication on the list." not tappable | Warn; make it tappable |

Worked well: recording continues under Video ("No Camera" in the simulator, timer running); "Leave
without saving?" on Cancel; a cancelled delete keeps the record; Use the Standard Plan resets to
5 / 3 / 8; clear camera and microphone reasons; Trend's "Medication Changed" marker.

Test data left on the simulator: "Test Child", Caregiver "Test Parent", "Test Med", two seizures.

## Retest on a brand-new install (2027-01-02)

The app was uninstalled, the simulator's keychain reset, and the app installed again. Nobody typed the
passcode; every prompt was cancelled. During part A the user had typed the passcode twice, which
explains finding 2.

**New blocker found:** on a fresh install the app was locked before Welcome, and every Cancel
brought the passcode prompt straight back. A new user could not get in. The rest of the retest was
walked with the debug `-aura-lock-off`.

Verdicts on the 26: 1 changed (the care prompt now comes on Next from The Person, twice; still "All
Set" with nothing said); 2 fixed (a cancel adds nothing); 3 changed ("Belongs To not set"); 4, 5, 6, 7,
9 to 18, 20 to 22, 24 to 26 confirmed; 8 not reproduced; 19 confirmed except Home; 23 not reachable
with one person.

New findings: the wizard's answers (Caregiver, own name, Can Consent) are lost when the prompt is
cancelled; Set Up Care is a dead end (Save needs a Caregiver, adding one is elsewhere); Log a Past
Seizure's Save does nothing with no length entered; Home's Add Details lists only the past seizure;
the Trend chart reads raw dates to VoiceOver; the recording screen doesn't name the person when
there is one.

## Fixed (2027-01-02, not committed)

| Finding | Fix |
|---|---|
| New blocker: locked before Welcome | No app lock until set-up is done, unless a lock setting is stored (set-up done with nothing stored still means on). The wizard always stores the choice. The lock screen asks by itself once each time the app comes to the front; after a Cancel the Unlock button stays. Test `asksByItselfOncePerVisitAfterACancel`. |
| 1 + new: wizard care | A failed care step stops on the person page: "Care Is Not Set Up Yet" with the reason, **Try Again** or **Skip for Now**. All Set then says who cares for [name] is not set up yet. One confirmation covers a minute of changes, so one Next asks once, not twice. |
| 3 | "Belongs To Not Set" (Title Case); "Care not set up yet" instead of "Records for no one yet" on this device when it holds people. |
| 4 + new dead end | The wizard's Can Consent answer and the user's own name are kept as a draft; Set Up Care starts with them. Set Up Care has Add a Caregiver (pre-filled). |
| 5 | Simple mode shows "Seizure" from Start (and on the Live Activity); no change to the timing or the stored record. |
| 6 | A tapped Quick Note shows a tick and the time ("Fell · 0:11"), with a haptic and a VoiceOver announcement. |
| 7 + new Save | Log a Past Seizure shows the person under the title and a For picker with more than one person; Save is off until a length is entered. |
| 9 | Done in the plan text editor saves and goes back. |
| 10 | Apple Health is not offered on a Caregiver's device (D-35). |
| 11 | Time Sensitive: "Asked With Notifications"; Critical Alerts: "Not Available Yet" (until Apple's approval). |
| 12 | Cancel on Add a Caregiver and on the wizard's Add Medication. |
| 13 | Delete is an alert with Delete Seizure and Keep It always shown. |
| 15 | "Backup and Lock"; the classification's yes/no questions are menus in their row, so the question wraps and is not a clipped title. |
| 21 (part) | Help says "Log a Past Seizure"; the wizard's second "Emergency Plan" step is "Written Plan". |
| 22 | No question when the text is empty. |
| 24 (part) | "Add a Device" has an icon that exists (`plus.circle`). |

**Not fixed, with the reason:**

| Finding | Why |
|---|---|
| 8 | Not reproduced on the fresh install. |
| 14 | "Cancel This Recording" is glossary term 2, approved by you; left. |
| 16, 17, 18, 19 (rest), 20, 23, 25, 26, the Trend and Add Details new minors | Not reached this session. 20 touches `timelinePhases`, a rule the vectors test. 18's child figure is roadmap work. |
| 21 (lower-case "caregiver" in sentences) | The glossary uses lower case inside sentences; not a defect. |
| 24 (Sync Now spinning) | Needs a look at the search timeout; not reached. |

**Checks:** iPhone and Watch build; app unit tests pass (iPhone 17); AuraStore 156 tests pass; lint
clean. UI tests and audits not run (your rule). **Still to do:** a walk on the fixed build (fresh
install again), then part B of the walk.

## Walk on the fixed build, fresh install (2027-01-02)

**Verified fixed on screen:** first launch opens on Welcome (no lock); one passcode prompt, then "Care
Is Not Set Up Yet" with Try Again / Skip for Now; Written Plan and Backup and Lock titles; Time
Sensitive and Critical Alerts wording; Cancel on Add Medication and Add a Caregiver; General First
Aid without a question, Done saves and goes back; All Set's care notice; the device row; Set Up Care
pre-filled (No) with Add a Caregiver; Simple mode shows Seizure; Quick Note tick and time; Log a Past
Seizure names the person and blocks an empty save; Delete alert with Keep It; the recall question as
a menu; Help's "Log a Past Seizure".

**Not fixed yet:**
- Apple Health still offered: this device's Belongs To is not stored when care is skipped, so it is
  not yet known to be a Caregiver's device (see the next point).

**New, to fix next:**

| Severity | Screen | Finding | Proposed fix |
|---|---|---|---|
| Major | Wizard → Home | With care skipped, "A Caregiver" and the Caregiver's name are not kept: Home asks Belongs To again, Set Up Care has no Caregivers | Keep the Belongs To answer and the name as a draft and pre-fill Belongs To too; or ask for the passcode once at the end of the wizard for all care changes |
| Major | Care Circle | Sync Now spins over 40 s with one device | Stop after the search (60 s max) and say "No other devices found" or the last sync time |
| Major (to confirm) | History filters | From and To default to now; a later seizure may fall outside To | To open-ended or end of today |
| Minor | Set Up Care | Save runs under the tab bar | Save in the toolbar |
| Minor | History | "1 seizures" | Plural variant |
| Minor | Care Circle | "Belongs To Not Set" as header and status; relay detail switches active while the relay is not available; "Update by QR Code or File" and Welcome's "Join a Care Circle" look dimmed | Header "This Device"; disable the switches; check the styles |
| Minor | Formats | "Saturday, 2 Januar…" mixed language; "1 000" count | One locale |
| Minor | Add a Caregiver | Pre-filled name has a trailing space | Trim (the draft and on save) |

Part 2 (medications, wellbeing, EEG, emergency plan and trips, reports, backup, Settings, the deeper
Care Circle rows) was not reached: the walk was cut short for the session's budget.

**Decided by you (2027-01-02):** seconds stay on times, a past seizure's start included; finding 19's
"no seconds for times entered later" is withdrawn, and the rounding to the minute was undone.

**Rule set by you (2027-01-02): every recorded time and length is HH:MM:SS; running timers show mm:ss.**
Done the same day: History rows, the last-seizure widget, the timeline's gaps and the report lengths
now show HH:MM:SS (a 12-minute stop `00:12:00+` in records); the recording screen, the Watch timer,
the Quick Note times while recording and the video overlay stay mm:ss. Recorded in `parity.md`
("Times"). App unit tests (two expectations updated) and lint pass. Finding 19 is closed.

## The two care majors fixed (2027-01-02, not committed)

| Finding | Fix | Checked on screen (fresh install) |
|---|---|---|
| Wizard answers lost when care is skipped | The wizard's answers (A Caregiver, the name trimmed, Can Consent) are kept on the device as a waiting set-up, held in the app model so Home sees it at once. Home shows one row, **Finish Setting Up Care for [name]**: one tap, one confirmation runs what the wizard was told. Apple Health is hidden on the Permissions step by that answer too. Shared `setUpFromWizard` in the Care Circle model; test `theWizardsCareAnswersCanBeFinishedLater`. | PASS: one row on Home (no Belongs To or Set Up rows); a cancel shows "Nothing was changed…" and the row stays; Health not listed |
| Sync Now spins forever | Alone in the Care Circle, Sync Now doesn't search: "No other device is in the Care Circle yet. Add a Device to sync." While a search runs: "Looking for the Care Circle's other devices on this network…". A search that finds no one ends with "No other Care Circle device was found on this network", with the last sync time when there is one. Test `syncAloneSaysWhyInsteadOfSpinning`. | PASS: no spinner, the line shown |

First check found a timing bug (Home took its copy before the wizard saved the answers); fixed by
keeping the waiting set-up in the observed app model, and checked again.

New minors seen: the device row still says "Belongs To Not Set" until care is finished (expected);
Sync Now's enabled style looks pale; its icon's VoiceOver label says "Syncing"; Home's Finish row has
no chevron; VoiceOver reads some status icons as "Close", "Circle" or "Exclamation Mark In A Filled
Circle". Builds, app unit tests and lint pass.

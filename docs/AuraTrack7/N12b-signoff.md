# N12b sign-off: the emergency plan's content (N12.13), the travel card (N12.14), one Permissions page

**Built 2026-12-28 (Mac).** Plan and your answers: `N12b.md`. N11b and N9 part 1 follow without separate plan approval;
**no test runs until all three are built** (your rule), so the tests below are written or listed but **not yet run**.

## What was built
- **12.13 Rules and spec.** `EmergencyPlanContent` in AuraRules: what to do (1,000), rescue instructions (500), when to
  call (500), the emergency number (up to 20 of `0-9 + - ( )` and space, at least one digit), agreed with the doctor on
  (a local date), up to 3 contacts (name 1–120, phone 1–40). New patient settings `planFirstAid`,
  `planRescueInstructions`, `planCallWhen`, `planEmergencyNumber`, `planReviewedOn`, `planContacts`; the device setting
  `planOnLockScreen` (off). `rules.md` "Emergency plan content"; `settings.json` cases settings-029 to 047, `proposed`.
- **The number by region** (a short bundled list, to be checked in the clinical review): 112 in the EU and the Nordics
  except **Norway 113** (112 there is the police), France 15, Italy 118, Austria and Switzerland 144, UK 999, US and
  Canada 911, Australia 000, New Zealand 111; otherwise 112. Shown "From Your Region" until changed.
- **Settings → Emergency Plan**: the doctor's words in three fields, **Use General First Aid** (asks before
  replacing), the number, contacts chosen from iPhone Contacts with the system picker (no Contacts permission; the
  older typed emergency contact shows first until one is chosen, never deleted), "Agreed with the Doctor On", the
  **First Aid on the Lock Screen** switch (this iPhone, off) with a preview of exactly what shows, **Preview the
  Emergency Screen** and **Travel Card**. The same fields are the wizard's **What the Doctor Said** step.
- **The emergency screen** (red, at the alert time and the 12-minute stop): what to do, rescue medication (those marked
  rescue and "Show on the Emergency Screen") with the instructions, when to call, **Call** buttons for the number and
  each contact (iOS asks before calling), "Agreed with the doctor on …", and **Travel Card** when the plan has
  instructions. The recording screen itself is unchanged.
- **Lock Screen (opt-in):** the Live Activity shows a short card (220 characters) and the alert and 12-minute
  notifications carry the plan text, which anyone can expand on the Lock Screen. The locked start's copy in the app
  group gains the text, kept current when the plan or the switch changes.
- **12.14 Travel card** (Settings → Emergency Plan, and the emergency screen): the plan's parts translated **on the
  device** with Apple's Translation framework into the country's main language (or one picked), headed "Machine
  translation" in both languages, the original under each part, large text; the **local number** with a Call button.
  The country comes from the location (asked when the card opens), otherwise from the picker, starting at the phone's
  region; a country not in the list says that 112 works from most mobile phones and to check the local number.
- **One Permissions page (your request, X-119).** `AuraPermission` lists every permission: Notifications, Time
  Sensitive, Critical Alerts, Alarms, Face ID, Location (Camera joins with N11b). Each row says what it is for, what
  happens without it, its state, and **Allow** when not asked yet. The set-up wizard's **Permissions** step and
  **Settings → Permissions** are the same page, so anything skipped in the wizard can be allowed later; a turned-off
  permission points to the Settings app. `AuraPermissionTests` compares the list with Info.plist's usage reasons, and
  the page's switches are exhaustive, so a new permission cannot be added without its reason and its row.

## Found and fixed on the way
- **Face ID had no usage reason in Info.plist** although App Lock uses it; on a Face ID phone the unlock would fail.
  `NSFaceIDUsageDescription` added. `NSLocationWhenInUseUsageDescription` added for the travel card, saying the
  location goes to Apple Maps to name the country and is not kept.

## Checks run
- iPhone and Watch builds pass (Swift 6, warnings as errors); swift-format lint clean; the terminology check finds no
  retired term (2,376 literals). `swift test`: AuraRules 42 and AuraVectors 4 pass (the new cases).

## Waiting for the batched run (with your permission)
- Unit: `AuraPermissionTests` (2), `AuraTerminologyTests`, plan content per person, switching people, a medication
  flagged for the emergency screen, empty fields hidden.
- UI: fill in the plan in Settings, reach the alert time, each part on the emergency screen; the Lock Screen switch off
  by default; the travel card opens; the wizard's Permissions step.
- Audits: the emergency screen with a full plan at every text size, Settings → Emergency Plan, Permissions, the travel
  card.

## Open, for you or later
- **General first-aid text is a draft** ("Draft, to be replaced by the approved source text") until the source text
  and its terms of use are confirmed; clinical review (N23).
- **The emergency-number list** is to be checked in the clinical review.
- **Device checks:** the Live Activity card on the Lock Screen (it shows from Start, as iOS gives no reliable update at
  the alert time while the app is closed); whether tapping it opens the plan without Face ID (the notification works
  either way); Call; the translation download; the location prompt and country.
- **Info.plist reasons are English only** (the AlarmKit one already was): they need an `InfoPlist.xcstrings` with the 9
  languages, from the shared i18n copy (web repository).
- Reverse geocoding sends the location to Apple Maps (stated in the reason); listed for the privacy label (N22).

## Batched test run (2026-12-28; N12b, N11b and N9 part 1 together, iPhone 18 Pro simulator)
**Final run: unit and UI tests all pass, 84 of 84** (52 unit, 32 UI, including the new `AuraPlanAndSupplyUITests`).
The layout audits were run until the open items below; the last audit run was stopped at your request ("stop with
contrast checks now"), so the final fixes in the last two items are built but not re-verified by an audit.

Found by the run and fixed:
1. **A sheet or dialog on a `Section` did not open** (SwiftUI hands the modifier to every row): Set Up the Supply,
   Use General First Aid, the contact picker, Scan the Box and its name question. Each is now on its screen or row.
2. **The wizard's Next stayed disabled** when Get Started was tapped before the stored details had loaded (a pushed
   page keeps its first toolbar). Get Started now waits for them.
3. **The wordmark was read twice** by VoiceOver and its letters were separate elements; rebuilt as one element, now
   centred, with a thicker amber line under "ATR" (your request).
4. **Permissions rows:** the row's identifier fell on the Allow button (34 points tall); rows are now one text
   element each with a 44-point Allow button; the status is a pill.
5. **Supply form:** the menu pickers were 34 points tall and the number rows overlapped at the largest text size;
   now the app's own choice rows and number rows. A strength that could not be read (NaN) is now refused.
6. **Check-in:** the system's compact date pickers did not grow with the text size; now the app's Date and Time rows
   (as in Log Past Seizure). This was N12's, whose audit had not run.
7. **Tests that did not scroll** to rows below the new Supply section or Permissions row; an audit test left the
   simulator in landscape after a failure (now always reset); half a point of rounding in the overlap check; system
   steppers are counted like the segmented control and date pickers (Apple's own, 32 points tall).
8. **Contrast:** buttons in the tint colour on rows (Use General First Aid, Choose From Contacts, Open Settings, Use
   the Usual Plan) now use row labels in the text colour; Call buttons use the shared danger red (white on it 4.5:1
   or more, not on the system red); the travel card's Country and Language pickers use the text colour.

Your request, added: **status pills** (`AuraStatusPill`): the words in the text colour, a capsule border and tint in
the shared tokens' meaning colours (red error, green ok, blue neutral, orange not known or needs a look; each 3:1 or
more against the page in both themes). Used for dose states (Missed, Taken, Taken Early/Late, Assumed Taken, To Come,
Not Marked), the Permissions page (On, Off, Not Asked Yet) and Running Low.

Open, not re-verified (stopped by you): the last audit pass on the emergency plan ("Use the Usual Plan", dark) and the
travel card ("Country", light) after their fixes; the audit's travel-card screen does not start a translation by
itself, as Apple's download prompt is not ours to audit.

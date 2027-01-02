# N16b sign-off: who sees what (D-32)

**Built 2026-12-31** (`docs/spec/sharing.md`; plan and decisions in `N16b.md`). Not committed. You said go
and to carry on alone; the choices marked **(D)** in `N16b.md` were made so the work could go on, and you
may change any of them.

## What was built
- **Keepers and grants** (`AuraSync/Sharing.swift`): a circle-wide `keeper` record per person (signed
  state, pinned on first use), signed `grant` records per device and category with `from`/`until` and a
  signed withdrawal, and `SharingPolicy`: who is home, who may hold which record, heart rate left out of a
  seizure without `heartRate`, who receives alerts. A person no one decides for yet is shared as before,
  with a notice on Home (nothing deleted on upgrade).
- **Filtered sync** (`SyncSession`, protocol 2): circle-wide records first, then each side sends only
  what the other may hold and refuses what it may not; then videos. A device before N16b can't meet one
  after it ("update needed").
- **Confirmed home and tidying** (`CareCircle+Sharing.swift`, `RecordStore.removeHere`): after each full
  session a copy this device may no longer hold is removed here only (no tombstone) once a home device has
  confirmed it; its own records wait until they reach home. Home counts what is waiting.
- **Videos home** (`SyncVideos.swift`): resumable, in 256 KB pieces, checked by SHA-256; to the person's
  own devices and to caregivers with `videos`; a caregiver's own film is removed once home holds it.
  `VideoRules.place`: a file on this device is `here` whoever filmed it (vector `video-004` changed).
- **Exports and backups:** Reports and CSV need a home device or `export`; update files hold what their
  readers may hold; a backup holds what the device holds.
- **Alerts:** a device without `alerts` (and not home) is left out of a person's alerts.
- **Screens** (`AuraSharingViews.swift`): People → [person] → Sharing → **Keeper** and **Who Can See
  What** (allow, change, withdraw, an end time; the app lock first); Home notices ("No one decides for
  [name] yet", devices waiting for a choice, "Nothing shared with this device yet", records waiting to go
  home).
- Specs: `sharing.md` (rules 1, 2, 6, 19, 21, 29 as built), `sync.md` 16–18, `recording.md#video` 3,
  `data-model.md` (`keeper`, `grant`, `customCode`).

## Tests
- AuraSync 71 pass (`SharingTests` 15, `SharingVectorTests` with `sharing.json` 30 cases `proposed`,
  `SharingSyncTests` 8 incl. a property test that no device receives a category it lacks,
  `SharingTidyTests` 5, `SharingVideoTests` 5, `SharingScenarioTests` 19, one per story); AuraStore 128
  pass; AuraRules 73 pass; the app's unit tests (`AuraTrack7Tests`) pass on the iPhone 17 simulator.
- iPhone and Watch builds succeed; `swift-format lint --strict` clean on the changed files.
- **Not run (your rule):** `AuraSharingUITests` (2: Keeper, Who Can See What, on the new preview screen
  `care-circle-person`) and the layout audit, which now also covers that screen.

## Found while testing
- **Teen handover is two steps.** A keeper device can't sign a state that leaves itself out, so a parent
  can't hand over alone: the parent adds the teen's iPhone as co-keeper, then the teen's iPhone decides
  alone. This also means no one is made keeper of someone without acting on their own device. Rule 29
  says so; change it if you want a one-step handover.

## Your choices to check ((D) in `N16b.md`)
- A new person in a Care Circle starts **undecided** (shared as before, with a notice), not with the adding
  device as keeper.
- `customCode` stays circle-wide.
- Records for "someone in this Care Circle" (no person yet) go only to devices that decide for someone.

## Open
- Start for "someone in this Care Circle" on a device that holds no one, and assigning such a recording,
  need a screen; today such a device still makes its own empty person.
- The name in an alert is not limited per recipient yet.
- The update screens don't offer "For which device?" yet (the code does).
- No "Video waiting to reach [name]'s iPhone" line on the seizure yet; a large video makes that session
  long.
- **Your device check:** two iPhones in a Care Circle: decide on one, allow the other Alerts and Seizures
  only, sync, check the other sees no medications and no heart rate, withdraw, sync, check its copies
  are gone; a video filmed on the caregiver's iPhone reaches the person's iPhone.
- The new screen strings are English until N20; the sharing vectors are `proposed`.

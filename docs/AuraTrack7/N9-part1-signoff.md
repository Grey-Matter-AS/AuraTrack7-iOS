# N9 part 1 sign-off: recording on the Apple Watch, hands-free phases by voice

**Built 2026-12-28 (Mac).** Started without a separate plan approval (your rule); no real decision came up. **No test
runs yet** (your rule); the package tests below are the fast checks. Spec: `recording.md` "Recording on the Apple
Watch" (proposed), `data-model.md` (`recordedOnWatch`, proposed).

## What was built
- **The Watch app** (replaces the title screen): a red round **Start** (a system `.borderedProminent` button with a
  circle border shape), then the timer, the phase and the same buttons as the iPhone (End Aura and End Seizure in the
  aura, End Seizure in the seizure, Back to Usual Self in recovery; one **Stop** when the person records for
  themselves), Cancel in the toolbar with a question. Nothing else added. The plan's alert time turns the screen red
  ("Long Seizure"); haptics at the warning, the alert and the 12-minute stop; the warning, the alert and the stop are
  also scheduled as notifications on the Watch, so they come with the app in the background.
- **Same rules, same engine:** `RecordingEngine` on the Watch, with the plan's numbers, whom it records for and
  `recordedBy` sent by the iPhone (defaults until then). A recording found on the Watch after 12 minutes ends there.
- **To the iPhone:** every tap is saved on the Watch first (protected until first unlock), then sent with all the
  recording's events so far (WatchConnectivity, queued while out of range). The phone merges by event id, sorted and
  replayed (`RecordStore.mergeWatchRecording`), so **every order of events gives the same record**: all at once, step
  by step, late, twice, out of order, a mark before its Start. A record deleted on the phone is not brought back;
  details added on the phone stay; a Watch without a person gets the phone's person. The record is marked
  `recordedOnWatch`.
- **Seen on the other device:** Home shows **Recording on Apple Watch** with the time while it runs; the phone's crash
  recovery leaves a Watch recording alone for its 12 minutes, then settles it (a Watch with a flat battery). The Watch
  shows **Recording on iPhone** with the time instead of Start while the phone records (at most 12 minutes). The phone
  tells the Watch which recordings it has saved; the Watch then removes its copy ("On the iPhone").
- **Hands-free by voice (X-116):** on the iPhone, Siri phrases for **End the aura / End the seizure / Back to usual
  self** in AuraTrack7 (the existing Live Activity intents: they go to the app's recording or the one started from the
  Lock Screen); on the Watch, Start and the three phases for the Watch's own recording. Nothing donated, no buttons
  added.
- **No names cross the link:** the phone sends the person's id, the plan's numbers and its recording's Start time.

## Checks run
- AuraStore 106 tests pass (10 new: the merge in every order, no takeover, settled after 12 minutes).
- iPhone and Watch builds pass; build-for-testing passes; lint clean; terminology check clean (2,655 strings).

## Batched run (2026-12-28)
- Unit: `AuraWatchLinkTests` (4: the message and the context come back the same, unreadable refused, no name, the
  phone's 12 minutes) pass; all 84 unit and UI tests pass. What was found and fixed: `N12b-signoff.md`.
- The Watch UI and WatchConnectivity need a paired simulator or devices: **device checks** below.

## Open
- **Device checks (yours):** start on the Watch with the iPhone near, and out of range then back; the alert haptic and
  notification with the Watch app in the background; Siri on the Watch and the iPhone ("End the seizure in
  AuraTrack7"); Recording on iPhone on the Watch.
- **The Watch app in the background:** without a workout session watchOS may suspend it; the timing is from the
  stamps, and the alerts are notifications, so nothing is lost, but the screen updates when raised. A workout or
  extended runtime session (and heart rate) belong to the rest of N9.
- **A phase from the iPhone's Siri for a Watch recording** is not forwarded (the phone says no recording is running);
  for the rest of N9.
- **A newer Watch version's event** is refused whole by this phone (the Watch keeps its copy); keeping unknown events
  in the record (D-18) for the rest of N9.

# Part 0 sign-off: the watch's wearer and the explicit send (D-32)

**Built 2026-12-31** (`docs/spec/sharing.md` rules 13–15; ROADMAP Part 0). Not committed.

## Your choices at the start (2026-12-31)
- **"Still Worn by [name]?" is never asked by itself.** watchOS tells an app nothing when the watch is
  taken off or moved to another wrist. The wearer is chosen in the watch's Settings; "Worn by [name]" is
  always shown under Start. Rule 13 reworded.
- **The iPhone sends the Care Circle's people to the watch by id and name only**, kept on the watch in a
  protected file (it was "no names" before).
- **A caregiver's watch runs no workout session**: no heart rate, and the alert and 12-minute stop come
  from the scheduled notifications only. Rule 14 notes it.

## What was built
- `AuraWatchSharing.swift` (AuraKit, all platforms, tested on the iPhone): `AuraWatchPerson`,
  `AuraWatchWearer` (`carer` or a person id), `AuraWatchSendChoice` (`automatic`, `whenIChoose`),
  `AuraWatchSettings`, the rules (`keepsHeartRate`, `offersAutomaticRecording`, `sendsAtOnce`, `wearer(in:)`,
  `notSentYet`, `releasable`), `AuraWatchKeptRecording` (one file per recording) and
  `AuraWatchAlertMessage` (started/ended only).
- **Watch recorder:** keeps several recordings (`watch-recordings/<id>.json`, protected until first
  unlock; the old single file moves in once, as already sent). A recording leaves at once only with Send
  Automatically; otherwise it waits for **Send to iPhone** (on the finished screen and in **Not Sent
  Yet**, with **Send All**). Nothing pre-selected: before anyone chooses, recordings wait. That a
  recording started or ended always goes. Heart rate and the workout session only when the recording's
  person is the wearer. Automatic Recording outcomes follow their recording (a cancelled one waits for
  Send All). A kept recording is removed only after the iPhone says it is saved. The context (with names)
  moved from preferences to a protected file.
- **Watch screens:** under Start "Starts the seizure timer for [name].", "Worn by [name]." and, until both
  are chosen, **Set Up This Watch**; **Settings** (Who Wears This Watch?, Send Recordings to iPhone?, Not
  Sent Yet); "Recording for [name]" on the recording screen; Automatic Recording only for the wearer,
  otherwise a one-line note, and it stops if the wearer changes.
- **iPhone:** sends the people in the Watch context; `receiveWatchAlert` alerts the Care Circle and shows
  "Recording on Apple Watch" without saving anything; a Start is never alerted twice. Home's text: "The
  recording comes here when the Watch sends it."
- Specs: `sharing.md` rules 13–15; glossary (wearer row); threat model T30.

## Tests
- `AuraWatchSharingTests` (12, new) and `AuraWatchLinkTests` (4, one changed: people by id and name only):
  all 16 pass on the iPhone 17 simulator.
- Watch build (`AuraTrack7Watch`, watchOS Simulator) and the iPhone build succeed; `swift-format lint
  --strict` clean on the changed files.

## Open
- **A Watch UI test:** there is no watchOS UI test target yet. It needs a new target (Xcode, your go), then
  a test: Set Up This Watch → wearer → Only When I Choose → Start, Cancel → Send to iPhone.
- **Your device check:** choose the wearer and the send choice; record as the wearer (heart rate on the
  iPhone's seizure) and as a caregiver (none, the alert still at 5 minutes with the screen off); Only When
  I Choose: Home shows "Recording on Apple Watch", nothing saved until Send to iPhone; Send All.
- The D-32 screen terms in `glossary.md` are still `proposed`; Part 0 uses them.
- New screen strings are English until N20.

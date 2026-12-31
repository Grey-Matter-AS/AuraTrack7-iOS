# Recording: events, state and what the screen shows

**Draft, 2026-12-26.** N2 slice 5. The vectors are `recording.json` (format: `README.md`). Settled
rules (`CLAUDE.md`, `docs/decisions/locked-start.md`) are restated here, never changed.

A recording is a **list of events**. One pure function, `reduce`, turns the list into one **session**
the same way whether the events were saved one by one, replayed after a crash, or taken out of the
locked-start dropbox. A second pure function, `derive`, turns a session and the clock into what the
screen shows. Neither reads a clock, a store or the screen.

## Principles
1. **Time comes from the stamps on the events, never from counting ticks.** A backgrounded app cannot drift.
2. **An event applied twice changes nothing.** Every event has an id; an id already applied is ignored.
3. **A mark never lands before an earlier one.** A new mark time is the later of its own stamp and the
   latest mark so far.
4. **Nothing is invented.** When the 12-minute rule ends a recording, the end of the seizure stays unknown (`null`).
5. A finished or cancelled recording accepts no more events.
6. The functions return a new value and never change the old one.

## Events
Every event has an `id` (unique) and an instant `at`.

| Kind | Extra fields | Meaning |
|---|---|---|
| `start` | `seizureId`, `patientId`, `recordedBy` (`self` or `carer`), `timeZone` | Start tapped |
| `end_aura` | `late` (optional) | The aura ended |
| `end_seizure` | `late` | The seizure ended |
| `back_to_normal` | `late` | Back to usual self (recovery ended) |
| `auto_stop` | | The 12-minute rule ended the recording |
| `finish` | | The user ended the recording |
| `cancel` | | The user cancelled it |
| `quick_note` | `label` (1 to 24 characters) | A quick note |
| `symptom` | `code`, `phase` | A symptom tapped, in a phase |

`late: true` means the mark was typed in afterwards (for example after a lost recording), not timed
live; the record keeps that fact.

## Session
`seizureId`, `patientId`, `recordedBy`, `timeZone`; `start`; `auraEnd`, `seizureEnd`, `recoveryEnd`
(each an instant or `null`); `late` for each of the three marks; `symptoms`; `quickNotes`; `status`
(`running`, `finished`, `cancelled`); `autoStopped`; `endedAt` (instant or `null` while running);
the ids already applied.

## reduce: applying one event
`reduce(session, event)`. `session` is `null` when nothing has been recorded.

1. **`start`:** with no session, create one: `status` running, all marks `null`, `autoStopped` false.
   With a session already there, change nothing (a second Start does not restart the recording).
2. **Any other event with no session, or with a session that is not running, or whose id was already
   applied: change nothing.** (A limit of 1,000 events per recording also stops further events.)
3. Otherwise record the event id, and let `mark` = the later of the event's `at` and the latest mark so far
   (the start and every mark).
4. **`end_aura`:** only if there is no aura end and no seizure end yet: `auraEnd` = `mark`.
5. **`end_seizure`:** only if there is no seizure end: `auraEnd` = its old value, or `start` if there was no
   aura (the seizure began at Start); `seizureEnd` = `mark`.
6. **`back_to_normal`:** only if there is no recovery end: `auraEnd` as above; `seizureEnd` = its old value, or
   `mark` if it was missed (back to normal means the seizure is over); `recoveryEnd` = `mark`;
   `status` finished; `endedAt` = `mark`.
7. **`auto_stop`:** only if there is no seizure end: `autoStopped` true; `status` finished;
   `endedAt` = the later of `mark` and `start` + 12 minutes. **`seizureEnd` stays `null`.**
8. **`finish`:** `status` finished; `endedAt` = `mark`.
9. **`cancel`:** `status` cancelled; `endedAt` = `mark`.
10. **`quick_note`:** append `label` at the later of its `at` and `start` (up to 200 notes).
11. **`symptom`:** append `code` and `phase` at the later of its `at` and `start` (up to 200 symptoms).

## derive: what the screen shows
`derive(session, now, plan)`. `elapsedSec` = whole seconds from `start` to `now` (rounded down, never below 0).

| Session | `stage` | `elapsedSec` | `stageSec` | `alert` | `autoStopDue` |
|---|---|---|---|---|---|
| cancelled | `cancelled` | since Start | 0 | `recording` | false |
| finished | `done` | from `start` to the end (`start` + 12 minutes if auto-stopped, else `endedAt`) | 0 | `recording` | false |
| running, seizure ended | `recovery` | since Start | seconds since `seizureEnd` | `recording` | false |
| running, aura ended | `seizure` | since Start | seconds since `auraEnd` | state from `elapsedSec` and the plan | true when the state is `auto_stop` |
| running, no aura end | `aura` | since Start | `elapsedSec` | as above | as above |

1. While the seizure has not ended, the alert state counts **from Start**, an aura included (`rules.md`).
2. **Once the seizure has ended, there is no alert**: the stage is `recovery` and `alert` is `recording`.
3. `autoStopDue` tells the caller to send an `auto_stop` event; `derive` itself changes nothing.

## settle: a recording found later
`settle(session, now, eventId)`. For a recording found after the app was closed or locked for a long time. If the session is running,
has no seizure end, and `now` is at or after `start` + 12 minutes, apply an `auto_stop` event stamped at
`start` + 12 minutes. Otherwise return the session unchanged. A recording that was ended or has a
seizure end is never auto-stopped.

## Vector shape
Times in vectors are **seconds after a base instant** (`atSec`, `nowSec`), so that the cases are easy to
read. A fractional `nowSec` (for example 299.9) is allowed.

`input`:
```json
{ "events": [ { "kind": "start", "id": "e1", "atSec": 0, "seizureId": "s1", "patientId": "p1",
                "recordedBy": "carer", "timeZone": "Europe/Oslo" } ],
  "nowSec": 100, "settings": { } }
```
`expected` has a `session` object (times as `…Sec` after the base, `null` when absent), or a `view`
object (the `derive` result), as the case says.

- A case with `nowSec` and `settings` and no `settleEventId` tests `derive`; the plan comes from
  `settings` (`rules.md#emergency-settings`).
- A case with `settleEventId` tests `settle` at `nowSec`; `expected.session` is the result.
- Every `session` lists `status`, `auraEndSec`, `seizureEndSec`, `recoveryEndSec`, `autoStopped`
  and `endedAtSec`. `seizureId`, `startSec`, `symptoms`, `quickNotes` and `late` are listed only in the
  cases about them; **a field a case does not list is not checked**.
- `symptoms` and `quickNotes` entries use `atSec`; the symptom and phase codes in the vectors are
  placeholders until the catalogue is written (`codes.md`).

## Recording on the Apple Watch
*Proposed 2026-12-28 (N9 part 1).*

1. **The same engine.** The Watch times a recording on its own with `reduce` and `derive` and the same plan (the
   iPhone sends the alert, cluster numbers, whom it records for and `recordedBy`; until it has, the defaults). The
   warning and the alert play haptics and are scheduled as notifications on the Watch; the 12-minute stop is the same.
2. **Saved on the Watch first.** Every tap is written to the Watch (protected until first unlock), then sent to the
   iPhone with **all the recording's events so far**. The system queues the messages while the iPhone is out of range.
3. **Merging on the iPhone.** The phone joins the message's events with those its record already has, by event id,
   sorts them by `at` (ties by id) and replays them. Any order of messages, a message twice, a late message or a mark
   before its Start (nothing written until the Start arrives) gives the same record. A record deleted on the phone is
   not brought back. A Start without a person gets the phone's current person. The record has `recordedOnWatch: true`.
   A replay never undoes what the family changed on the phone (`editor.md#replay`).
4. **One device times a recording.** While the Watch's recording runs (under 12 minutes from its Start), the phone's
   crash recovery leaves it alone and Home shows "Recording on Apple Watch" with the time. After 12 minutes the phone
   settles it like any other (`settle`), which covers a Watch whose battery ran out. While the phone records, the Watch
   shows "Recording on iPhone" with the time instead of Start, for at most 12 minutes from that Start.
5. **Letting go.** The phone tells the Watch which recordings it has saved; the Watch then removes its copy. A message
   the phone cannot read (a newer version's event) is not merged and the Watch keeps its copy.

## Video
*Proposed 2026-12-28 (N13, D-27). Cases: `video.json`.*

1. **A video belongs to one seizure.** The record holds `video`: `null`, or `{fileName, deviceId, startMs, durationSec}`;
   never the file. `fileName` is 1 to 120 of `A-Z a-z 0-9 - _`, one `.` and `mov` or `mp4`; any other name (a path, `..`)
   is refused and the video counts as missing. A new video is named `seizure-<seizureId>-<startMs>.mov`.
2. **The file stays on the device that filmed it** (or the one a video was added on; **from N16b, D-32,** it also
   goes to the person's home devices and to carers with `videos`, `sharing.md` rule 21): in one folder, with complete file
   protection, left out of device backups and iCloud, and never in the `.atbak` backup (which holds records only).
3. **Where it is, seen from a device:** `none` (no video); `here` (the file is on this device, whoever filmed it;
   N16b); `missing` (this device's id but no file: said plainly, never hidden); `otherDevice` ("On another device").
4. **Deleting** the seizure deletes its video file on this device (the record becomes a tombstone first). Deleting the
   video deletes the file, then sets `video` to `null`. Clearing all data deletes every video.
5. **Filming during a recording:** the recording screen's one Video button (D-27) opens the camera; the timer, alerts and
   the 12-minute stop run on, and the phase buttons stay on the camera screen with the same actions. Filming stops by
   itself when the recording is no longer running (finished, cancelled, or stopped at 12 minutes). While the recording
   was started from the Lock Screen, Video shows only if the device setting `lockedVideo` is on (default off).
6. **The overlay burnt in:** the seizure's Start time, local, `HH:MM:SS`, and the time since Start at that frame, `m:ss`
   (from one hour `h:mm:ss`); a frame filmed before Start shows `0:00`.
7. A video can be added afterwards from Photos or Files; it is copied into the folder, never linked where it was.

## Elsewhere
Crash recovery from a saved record and Log past seizure: `data-model.md`. The saved seizure's fields: `data-model.md`.
The locked-start drop box: `crypto.md`.

## Open points
None. R1 to R3 (decided 2026-12-26, `rules.md`) touch the recording screen only through the alert state.

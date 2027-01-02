# N18 health data: discussion (2027-01-01), closed 2027-01-02

## Outcome (closed 2027-01-02): D-35, milestone N16d
- **N18 is dropped.** Options 1 to 4 below are not built ("this section is useless"). Heart rate
  during recordings on the person's own watch (D-28) and Automatic Recording stay as built.
- Reading the code showed that the chain of devices was not reliable: three separate "whose is it?"
  answers, a Caregiver's device able to read its own Health as the patient's, and a watch recording for
  whoever was selected on its iPhone. The fix is **one Care Circle page where every device belongs to
  someone** (`decisions/D-35-one-care-circle-page.md`, plan `N16d.md`).
- Correction to the table below: heart rate is **not** filled when the iPhone records and the watch only
  shows it. It is kept only when the recording itself ran on the wearer's own watch.

The discussion as it was opened follows, unchanged.

---

Parked by you on 2027-01-01, to be discussed in its own session. Nothing is decided and the roadmap is
unchanged: N18 stays **deferred** (ROADMAP, N18).

## How it came up
You first proposed dropping N18: general Health views and statistics add no real usability. Then you
pointed out what would be useful: **the measurements around an actual seizure**. Example: Sam has a
seizure, Dad records it on his own iPhone (a Care Circle device) while Sam wears his watch. For Sam's
measurements to end up on that seizure, the devices have to be linked first.

## What the code does today (checked 2027-01-01)
| Link in the chain | State |
|---|---|
| The watch knows it is worn by Sam | built (Part 0: Who Wears This Watch; measures only its wearer) |
| The seizure is Sam's, whoever records it | built (a person on every record, N16b/N16c) |
| Dad's iPhone records it | built |
| Sam's watch measures during that seizure | **missing**: a recording on Dad's iPhone never reaches Sam's watch (the watch talks only to its own iPhone, D-32; no Bluetooth of our own) |
| The measurements reach Dad's copy of the seizure | half: `heartRate` on a seizure syncs across the Care Circle (`CareSyncTests`), but it is only filled when the recording ran on the watch, or on the watch's own iPhone and shown on the watch |

## What a watch can give (to be confirmed against Apple's documentation)
- **During the seizure:** heart rate (the workout session, D-28) and motion (already used by Automatic
  Recording, D-30). An app cannot start SpO2, breathing rate or wrist temperature when it wants.
- **Around it:** watchOS stores background heart rate in Health; sleep, wrist temperature and
  breathing rate are measured during sleep; SpO2 on watchOS's own schedule. So these are "the night
  before", not "during".

## Options raised, for the discussion
1. **Heart rate during the seizure, live:** Dad starts a recording, the relay alert reaches Sam's
   iPhone, which tells Sam's watch to start measuring. Dense readings; needs the relay and Sam's
   iPhone nearby.
2. **Heart rate during the seizure, after the fact:** Sam's own iPhone reads from his Health the
   heart rate his watch stored for that time window and attaches it to the seizure when the devices
   next meet. Sparser; works offline. On D-32's rules only Sam's own iPhone may read his Health
   (`healthPersonId`); Dad's iPhone never can.
3. **The night before:** sleep, wrist temperature, breathing rate, SpO2 attached to the seizure as
   context, neutral wording ("shown together").
4. **Possibly dropped:** the general statistics and correlation views; medications from Health (one of
   D-26's native additions).

## Questions to settle
- Which of 1 to 4, and in what order?
- Sam as a child without his own iPhone: his watch is a Family Setup watch (not built, after N19b), so
  the chain would run through the relay. Does N18 wait for it?
- Two records of one seizure (Dad's iPhone and Sam's watch, both started): how are they joined?
- What the listing and the screens may say (never "detects", "predicts"), and the regulatory question.

## To open the new session
"Read `docs/AuraTrack7/N18-discussion.md`. Let's discuss N18 as seizure-time data (the chain of
devices, what the watch can measure, options 1 to 4). Walk Sam's story first, check Apple's
documentation for what the watch can measure, then ask me the questions one at a time. No code and no
roadmap change until I approve."

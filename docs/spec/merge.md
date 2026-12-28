# Merge: stamps, fields, deletions

**Draft, 2026-12-26.** N2 slice 7. Vectors: `merge-hlc.json`, `merge-records.json`. The sync and hub protocol is N16; this
file is only the **merge rules**, so that any two devices that meet converge on the same data in any order, any number
of times. Merging is a maximum over a total order: commutative, associative and idempotent.

## The clock (HLC)
Every field edit carries a stamp from a hybrid logical clock.
1. **Written form:** `<time, 15 digits>-<counter, 5 lower-case hex digits>-<deviceId>`. Time is epoch milliseconds, padded with
   zeros. Plain text comparison orders two stamps correctly; the device breaks ties, so the order is the same everywhere.
   Limits: time up to 999,999,999,999,999; counter up to `fffff`; the device text is not empty.
2. **A local edit** (`tick`): `time` = the larger of the local time and the device clock; the counter is the old counter + 1
   if the time did not move, else 0. A device clock that runs backwards never makes a stamp go back.
3. **Receiving a stamp** (`receive`): refused (**clock drift**) if the remote time is **more than 24 hours** ahead of the device
   clock (exactly 24 hours is accepted). Otherwise `time` = the largest of local, remote and clock; the counter is the larger
   counter + 1 if local and remote share that time, the local + 1 if only local has it, the remote + 1 if only remote has it,
   else 0. A device with a wrong clock cannot overwrite newer data.
4. A text that is not a stamp (wrong width, wrong digits) is refused.

## Merging two copies of a record
A versioned record: `id`, `type`, `fields` (each `{ value, stamp }`) and `deletedAt` (a stamp or none).
1. Copies must have the same `id` and `type`; otherwise it is an error and **nothing is merged**.
2. **Each field is merged on its own.** Edits to different fields on different devices both survive.
3. A field one copy lacks is taken from the other.
4. For one field the winner is the larger by: **rank** (if the field has a rank rule), then **stamp**, then the **value** as
   JSON text (the larger text wins; this only matters for two different values under one stamp, which should not happen).
5. **Rank rule:** the value listed first wins whatever the clocks say. A value not in the list loses to any listed value. The
   only rule: dose-log `status` ranks `taken`, `early` (*proposed 2026-12-28*), `late`, `assumed`, `missed`. So a dose really logged is never overwritten by
   an automatic "missed" or "assumed".
6. **A deletion is final.** `deletedAt` is the later of the two. A record with a deletion stamp is deleted; later edits to its
   fields are merged and kept but not shown.

## Append-only records
Medication changes and the change log are only ever added. Merging is a **union by id**. The same id with different content
is **reported** (never silently lost) and, so that all devices still agree, the one whose JSON text is smaller is kept.

## Stable text
`stableStringify`: JSON with **keys sorted** at every level, no spaces. Equal values always give equal text.

## Not here
Which changes are sent, how devices find each other and how they are sealed on the way: N16. Backup restore replays the
change log through this merge (`crypto.md`).

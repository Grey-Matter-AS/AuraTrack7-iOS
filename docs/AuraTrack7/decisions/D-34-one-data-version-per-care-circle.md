# D-34: One data version per Care Circle; newer data is refused, never half-read

**Decided:** 2027-01-01, by you, during the test round's audit (Gate 1, question 2). Narrows D-18's "forward
compatibility always" for data written by a newer version; D-18's rule for data from before 7.0.8 stands.

## Why
A newer version may add fields an older version does not know. An older device that took such a record in
would read it partly, and a report or export made from it could show **incorrect data, which is worse than
no data**. So the Care Circle is made to update instead.

## The choices
1. **Only `dataVersion` 2 is taken in.** A record above 2 (from a newer version) is refused like one from
   before 7.0.8, with its own message: `StoreError.newerDataVersion`, `BackupError.recordsFromNewerVersion`.
2. **Sync:** each device's sync hello carries its data version. If two devices differ, **no records are
   exchanged**, both note a version pause, and **relay alerts stop both ways**: the older device sends none,
   and the newer one sends none to it. Each device's own alarms still ring and recording works.
   - The older device's Home: "Update AuraTrack7 to keep sharing with your Care Circle. Seizure alerts to
     your Care Circle are paused until then." with an App Store link (Info.plist `AuraAppStoreURL`, empty
     until the app is listed).
   - The newer device's Home names the device: "Seizure alerts to your Care Circle are paused until [device]
     is updated."
   - Shown until the update, never dismissed. The pause ends by itself: the older device's at once when it is
     updated, the newer device's when the two meet again with the same version.
   - **Known risk, accepted:** while the versions differ, a caregiver gets no relay alert from the outdated
     device during a seizure.
3. **Reports:** while this device holds any record it cannot fully read (an unknown type, or a seizure,
   medication entry or trip in an unknown shape), **no report, PDF or CSV is made**: "Some records were made
   by a newer version of AuraTrack7. Update the app to make a report, so nothing is left out."
4. **Restore:** a backup holding records above `dataVersion` 2 is refused before anything is written: "This
   file was made by a newer version of AuraTrack7. Update the app to restore it."

## Rule for later versions
A version that adds a field or a value an older version would misread **must raise `dataVersion`**; otherwise
point 2 cannot see the difference.

## Open
- **CSV (decided 2027-01-01, "all fixes"):** the export now starts with an `AURATRACK` block holding
  `dataVersion`; a newer file is refused before anything is written, an unreadable version is a problem and
  nothing is imported, and a hand-made file without the block is read row by row as before (`csv.md`).
- A device learns of a difference only when it meets the other on the same Wi-Fi (the sync hello). Relay
  alerts between two devices that have not met since one was updated still flow until they meet.

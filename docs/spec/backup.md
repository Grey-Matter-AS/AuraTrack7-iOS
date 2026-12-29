# Backup: restore, automatic backup, CSV import, clearing all data

**Proposed 2026-12-28 (N15, D-27).** The backup file itself (sealing, passphrase, payload, counts) is
`crypto.md#backup-file`; the CSV format is `csv.md`. Store cases: `AuraStoreTests/RestoreAndClearTests`.

## Restore (F-802)
1. **Open first, write after.** The file is opened with its passphrase and checked before anything is written: the
   payload's schema and version, every record and change-log line readable, the counts per type, tombstones and lines
   equal to what is in it, and every record carrying `dataVersion` 2. A wrong passphrase and a damaged file give the
   same message. **A file from before 7.0.8 is refused here**, with a clear message, and nothing is written (D-24).
2. **The preview** shows, per record type, how many the file holds and how many this iPhone holds now; records of a
   type this version does not know are counted and named "from a newer version" (D-18).
3. **Restoring merges** each record field by field with what is here (`merge.md`): nothing on this iPhone is deleted
   and a newer edit here is kept. The change log is added line by line (a union by id). Merging is safe to repeat: a
   restore that stops part way keeps what it restored and can be run again.
4. **The comparison** after: per type, in the file, before, and now; how many records differ from the file's copy
   (newer here); how many of an unknown type were kept. Videos are never in a backup (`recording.md#video`).
5. **A new iPhone** is a restore into an empty store: "copy everything" needs nothing else.
6. Not during a recording. A `.atbak` file opened from Files, Mail or AirDrop ("Open in AuraTrack7") opens the restore
   screen; nothing is read until the passphrase is typed.

## Automatic backup (D-26, D-27)
1. **Off by default.** Turning it on needs a folder the person chooses (Files: iCloud Drive, another provider, a drive)
   and the passphrase typed twice (at least 8 characters).
2. **The passphrase and the folder's bookmark live in this iPhone's Keychain only**: available after the first unlock
   (so a night-time run works while locked), this device only, never synchronised, never in a device backup.
   **Turning it off deletes both.** The settings (`autoBackupEnabled`, `autoBackupIntervalDays` 1 or 7,
   `autoBackupKeep` 1–60 default 7, `autoBackupFolderName`, `autoBackupLastAt`, `autoBackupFailedAt`) are device
   settings (`rules.md#settings`); none holds the passphrase.
3. **The file** is the same as Make a Backup, named `AuraTrack7-YYYY-MM-DD.atbak` by the local day; a second run the same
   day replaces that day's file.
4. **Due** when the interval has passed since the last automatic backup, up to 2 hours early. It runs as a background
   processing task at night (`eu.greymatter.auratrack7.backup`) and when the app opens if one is due; the first one
   runs straight away when it is turned on, so a wrong folder shows at once.
5. **Keeping:** after writing, only our own files (exactly `AuraTrack7-YYYY-MM-DD.atbak`) beyond the newest `keep` are
   removed. **No other file in the folder is ever touched.**
6. **A success** records `autoBackupLastAt` and also `lastBackupAt`, so the backup reminder counts it (F-110).
   **A failure** records `autoBackupFailedAt`; while it is later than the last success, Home shows a card with Try
   Again. Never silent.

## CSV import (F-801)
1. The file and how its dates are written (day first, month first, year first) are chosen; the plan is
   `csv.md#ids-duplicates-and-the-report`: per block rows found, to import, already here, cannot be read, and every
   problem with its line. The first seizures' dates as read are shown, so a wrong date order shows early.
2. **Imported:** seizures, symptoms between seizures and wellbeing check-ins, for the person chosen now. Other blocks
   are counted and each row listed as not imported (medications and the EEG diary move with a backup).
3. **All or nothing:** on Import, every record is checked (a type, an id not in the store and not twice in the
   file) before the first is written; if any fails, none is written.

## Clear All Data (F-805)
1. Offered with Make a Backup first. The person types the confirmation word (`DELETE` in their language); the button
   stays off until then, and during a recording.
2. It deletes, on this iPhone only, every record, tombstone, change-log line and item that did not open, every video,
   and the automatic backup's passphrase and folder. The device id stays. Nothing is sent: other devices and backups
   already made keep their copies.
3. Afterwards the app is as on first launch: a new, empty person is made.

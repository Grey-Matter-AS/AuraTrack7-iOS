# D-27: A Video button on the recording screen; prolonged = the plan's alert minutes; the automatic backup passphrase in the Keychain; reports in 9 languages

**Decided:** 2026-12-28, by you, when approving the plan for N13, N14 and N15 as one run.
Changes one settled clinical rule ("no extra buttons on the recording screen", CLAUDE.md).

## 1. A Video button on the recording screen (N13)
One `Video` button (a system `Button`, `.bordered`) below the phase buttons while a recording runs. It
opens the camera full screen; the timer, the alerts and the 12-minute stop keep running underneath,
and the phase buttons stay on the camera screen as a small bar with the same actions, so filming never
blocks a phase tap. The video stops by itself when the recording ends or stops itself. While the phone
is locked the button shows only if the setting **Video While Locked** (`lockedVideo`, off by default) is
on. The rule now reads: no extra buttons on the recording screen **except Video (D-27)**.

## 2. Prolonged in reports = the person's plan alert minutes (N14)
A seizure counts as prolonged in every report when its length (Start to End Seizure, aura included)
is at least the alert minutes of that person's emergency plan (5 unless their doctor set another), or
when the timer stopped itself. Every report states the number it used ("prolonged: 5 minutes or more").

## 3. The automatic backup passphrase in this iPhone's Keychain (N15)
The passphrase for automatic backups is typed twice and kept in the Keychain of this device only
(`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, never synced to iCloud Keychain), so a backup can
be written while the phone is locked. Turning automatic backup off deletes it. The file in the folder
stays unreadable without the passphrase. Accepted: someone who can unlock this phone can make a backup
the person can open with the same passphrase; they cannot read the passphrase from the app.

## 4. Reports in 9 languages now (N14)
The report texts come from the shared i18n package (`AuraTrack7-Shared/packages/i18n`), converted by
`scripts/report-strings.py` into `Reports.xcstrings`. A key a language lacks falls back to English and
is listed in the sign-off; nothing is invented. The report's language is a choice on the export page.

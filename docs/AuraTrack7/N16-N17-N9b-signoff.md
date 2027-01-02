# N16, N17 and N9 (the rest): sign-off

**Built 2026-12-29 in one run** (`N16-N17-N9b.md`; D-28, D-29). Committed (`315e2b6`; finished in `a8d8258`). **Since then:** monitoring became Automatic Recording in every build, opt-in (D-30; `scripts/check-detection-flag.sh` removed); the relay code was written (D-31); D-32 changes the Care Circle to per-device grants (N16b). Long UI test runs were not part of
this run (your rule): the UI tests and audits for the new screens are written and build, not run.

## What was built
### N16 · Care Circle sync (`docs/spec/sync.md`)
- `AuraSync` package:
  - Care Circle keys per epoch, device identity in a vault sealed under the device key, and joining (QR code and 6-digit PIN; 3 failures or 10 minutes void the invite)
  - removal with new keys for the devices that remain
  - digest sync, records both ways, conflict notes, and peers
  - updates by file (`.atupd`) or by QR codes, which open at the current epoch only
  - TLS 1.2 pre-shared key over Bonjour `_hhsync._tcp`, with a random instance name
- Settings → **Care Circle**:
  - make or join a Care Circle (scan or paste the code, PIN, name; over Wi-Fi, or QR codes both ways)
  - this device, the devices, and a device's page (name, Alerts, whose alerts it follows, Remove with a question)
  - Add a Device (code and PIN, or scanning the new device's code)
  - **Care Circle Up to Date?**, Update by QR Code or File, and Leave (asks; every record stays)
  - "How Syncing Works" (honest limits)
- Syncing:
  - when the app opens (a minute) and after a recording ends (three minutes)
  - a background refresh task (`eu.greymatter.auratrack7.sync`, half a minute)
- Info.plist:
  - Local Network reason and `NSBonjourServices`
  - background `fetch` and `remote-notification`
  - **Local Network** row on the Permissions page

### N17 · Alerts through the relay, app side (`docs/spec/relay.md`)
- `AuraNotify`:
  - the alert kit in the app group's Keychain, the seen-alert ids, and the relay client
  - the extension's logic: opens and checks each alert, shows started, long or ended, schedules `aura.remote.long.<rid>` at the alert time, and removes it on ended
  - shows "AuraTrack7 received a message it could not check." for anything refused
- Sending:
  - `started` at Start, `ended` at the end, also for a Watch recording reaching the iPhone
  - the person's name and the place only when the Care Circle turned them on
  - the location is never asked for during a recording
- The Notification Service Extension target is written (see "Needs you" 1).
- Relay settings:
  - `AuraRelayURL` and `AuraRelayPublicKey` are empty, so **alerts are off and nothing is sent** until the relay is deployed (D-29)
  - the push token is asked for only then
- **Text Your Contacts** on the emergency screen opens Messages with every contact and a short text. It works without a Care Circle.
- The notification filtering entitlement text is in `apple-requests.md` (section 4).

### N9, the rest (`docs/spec/detection.md`)
- **Complications and Smart Stack** (Watch widget extension):
  - the seizure timer, and the running recording's time (privacy-sensitive)
  - the app group shares only the Start
- **Double Tap:**
  - on the Watch: Start, the first phase button, and I'm OK
  - the Watch **control** (Control Centre, Smart Stack, Action Button) is written behind a flag (see "Needs you" 1)
- **Heart rate:**
  - read through a workout session during a Watch recording (D-28: no workout builder, so no workout is saved)
  - sent with the events and kept on the seizure as `heartRate` (`{source: watch, samples: [[s, bpm]]}`); the longer list wins
  - Health share and update reasons; HealthKit entitlement; background mode `workout-processing`
- Every new seizure now has `place: null` and `heartRate: null` (one shape, D-18), including the CSV import.
- **AuraDetect:**
  - the rule-based detector `rule-1`, and a replay bench of 8 synthetic traces: rest, the seizure pattern with and without a heart-rate rise, no heart rate, short bursts, irregular shaking, the 5-minute pause, and window measures
  - these traces show that the rules behave as written; **they are not clinical validation**
- **Monitoring (debug builds only):**
  - a toggle under Start ("Monitoring (Test)")
  - a 20-second countdown with **I'm OK**
  - the recording starts from the estimated onset, with Start marked `detected`
  - `detectionEvent` records on the iPhone (kept once, by id)
- `scripts/check-detection-flag.sh` **passes**: the Release Watch app holds no monitoring.

## Checks (2026-12-29, iPhone 18 Pro simulator)
| Check | Result |
|---|---|
| Packages | AuraSync 18, AuraDetect 8, AuraStore 127, AuraModel 4, AuraReports 11: all pass |
| App unit tests | 75 of 76 pass; `AuraMedicationModelTests/aDoseNotYetLoggedGetsOneLog` fails late in the evening: every dose of the day is past and already filled in as missed. This is a clock-dependent test from N11, not this run's change. Rerun it in the daytime or give it a fixed clock |
| iPhone build, Watch build, build-for-testing | pass |
| Lint (`swift-format --strict`) | clean |
| Release check | passes |
| UI tests and audits | written (`AuraCareCircleUITests`, 4 tests; `testCareCircleScreens` in the layout audit), **not run** |

## Needs you
**Done 2026-12-29 with you:** item 1 (both products linked by you; flags `AURA_NOTIFY_LINKED` and `AURA_KIT_LINKED`
set in Debug and Release, inheriting `DEBUG`). The Watch control then moved to its own small library,
`AuraWatchControl` (only the intent; the Watch app connects it to the recorder at launch), so the Watch widget
extension links that instead of AuraKit, with the flag `AURA_WATCH_CONTROL_LINKED`: Release size 8.9 MB → 528 KB, the
intent's metadata in both the extension and the Watch app. Notification extension 3.1 MB.
The iPhone widget extension's bundle id is now `eu.greymatter.auratrack7.widgets` (was `…AuraTrack7Widgets`, never
released). Item 2 is your first device build (signing registers the ids, app group and HealthKit).

1. **In Xcode, link two package products** (General → Frameworks; I cannot do this without editing `project.pbxproj`):
   - `AuraNotify` → target **AuraTrack7NotificationService**, then add `AURA_NOTIFY_LINKED` to its Active Compilation Conditions. Until then every push shows the neutral text.
   - `AuraWatchControl` → target **AuraTrack7WatchWidgetsExtension**, with `AURA_WATCH_CONTROL_LINKED` (done; see above).
2. **Capabilities when you sign:**
   - HealthKit on the Watch app
   - the app group on the Watch app, the Watch widget extension and the Notification Service Extension
   - Push Notifications on the iPhone app only when the relay is deployed (not added now, so signing is unchanged)
3. **Device checks:**
   - two iPhones joining on Wi-Fi, syncing, a removal, and an update by file and by QR codes
   - the Local Network question
   - the Watch complications, Double Tap and heart rate on a recording
   - monitoring in a debug build, by hand only
4. **The batched UI run** when the Mac is quiet: `AuraCareCircleUITests` and `testCareCircleScreens`.
5. **After TestFlight (D-29):**
   - write and deploy the relay on Cloud Run
   - fill in `AuraRelayURL` and `AuraRelayPublicKey`
   - add the Push Notifications capability
   - send the filtering request
6. **Commit.**

## Not done, on purpose or for later
- A Watch away from its iPhone sends `started` through the relay itself (9.9, cellular): waits for the relay. Today a Watch recording reaches the Care Circle through its iPhone.
- A Lock Screen Start sends `started` when the app next runs, not at once: the locked-start drop box is merged at launch.
- The place is sealed in the alert but not yet written to the seizure's `place`.
- Resuming the workout session after the Watch app is relaunched mid-recording: the recording itself resumes, without heart rate.
- The screen strings of these screens are English until the shared i18n package gains them.

## Device checklist (item 3)
Fake data only: a test person such as "Test Person", made-up seizures. Your own heart rate during the Watch checks is
real Health data: delete those test recordings afterwards, and never put screenshots of them in the repository.
Tick each line; note anything unexpected with the step number.

### 0. Preparing the second device (signed in to another Apple ID)
The Apple ID on the device does not matter for development builds. The Care Circle never uses iCloud or the Apple ID,
so a device on another Apple ID is the real case: a caregiver with their own phone.
- [ ] 0.1 Settings → Privacy & Security → Developer Mode on (restarts the device).
- [ ] 0.2 Connect it to the Mac, trust the Mac, pick it as the run destination, Run. Automatic signing adds it to your
      team's devices (it may ask once to register it).
- [ ] 0.3 The first time: Settings → General → VPN & Device Management → trust your developer certificate.
- [ ] 0.4 Both devices on the **same Wi-Fi**, Bluetooth on, neither in Low Power Mode.
Below, **A** is your iPhone, **B** the second device.

### 1. One device (A)
- [ ] 1.1 Settings → Care Circle: "Make a Care Circle" and "Join a Care Circle"; "How Syncing Works" at the bottom.
- [ ] 1.2 Make a Care Circle, name "Test A", all three alert switches off, Make. The device is listed as "This
      Device"; "Sync Now" shows.
- [ ] 1.3 iOS asks once about **Local Network**. Allow. Settings → Permissions lists Local Network, with no status
      pill.
- [ ] 1.4 Update by QR Code or File → Make an Update File → Share. AirDrop or Files works; the file ends `.atupd`.
- [ ] 1.5 Emergency screen with at least one contact: **Text Your Contacts** opens Messages with the number(s) and a
      short text. Don't send it.

### 2. Joining over Wi-Fi (A and B)
- [ ] 2.1 A: Add a Device. A QR code and a 6-digit PIN.
- [ ] 2.2 B: Settings → Care Circle → Join a Care Circle → scan A's code (or paste it) → type the PIN, name "Test B" →
      Join. B asks about Local Network; allow.
- [ ] 2.3 Within about 30 seconds: A says "Test B joined the Care Circle."; B's Care Circle lists both devices.
- [ ] 2.4 B now has A's person and seizures (Home and History), within a minute.
- [ ] 2.5 Wrong PIN on a new invite: B says joining did not work; after 3 wrong tries A's code stops working.

### 3. Syncing (A and B)
- [ ] 3.1 A: record a short test seizure and save it. Within about 3 minutes it is on B (open B's app if it was
      closed: a closed app cannot sync).
- [ ] 3.2 B: add a note to that seizure; A: Sync Now. A shows the note and "Synced with Test B: … changes."
- [ ] 3.3 Conflict: put both devices in Airplane Mode, change the **same** seizure's note differently on each, A
      first, then B. Wi-Fi back on, Sync Now. Both show B's note (the later one), and a line that details were
      changed on both devices.
- [ ] 3.4 Care Circle Up to Date? on A: B's last-met time and "Up to date".
- [ ] 3.5 Delete a test seizure on B. After a sync it is gone on A too (deletions are final).

### 4. Update by file and by QR codes, without Wi-Fi
- [ ] 4.1 QR codes: Airplane Mode on both. A: change something, then Update by QR Code or File → Show QR Codes.
      B: same screen → Scan QR Codes → scan each code. B says "Update opened: N changes."
- [ ] 4.2 File: A → Make an Update File → send it to B (AirDrop with Wi-Fi back on, or Messages or Files). B →
      Open an Update File → pick it. B says "Update opened: N changes."
- [ ] 4.3 Opening the same file or codes again: 0 changes, nothing doubled.

### 5. Joining without Wi-Fi (QR codes both ways)
Only if you want to test it: Leave the Care Circle on B first (its records stay).
- [ ] 5.1 A: Add a Device → turn on "No Shared Wi-Fi". B: Join → scan A's code → PIN → "No Shared Wi-Fi: Use QR
      Codes" shows B's code.
- [ ] 5.2 A scans B's code and shows an answer code; B scans it. B is in the Care Circle.

### 6. Removing a device
- [ ] 6.1 A: Care Circle → tap Test B → Remove This Device → Remove. B moves to "Removed" on A.
- [ ] 6.2 Next time they meet (open B's app on the same Wi-Fi): B's Care Circle says it was removed; it keeps its
      records but gets nothing new. A new seizure on A does not reach B.
- [ ] 6.3 An update file made on A after the removal does not open on B.

### 7. Apple Watch
- [ ] 7.1 Watch face → edit → Complications: "Seizure Timer" is there (circular, corner, rectangular, inline). Tap:
      the Watch app opens at Start.
- [ ] 7.2 Control Centre on the Watch → edit → add "Start Seizure Timer". On an Apple Watch Ultra: Settings →
      Action Button → the same control. Pressing it opens the app and **starts the timer**.
- [ ] 7.3 Double Tap (Series 9 / Ultra 2 or later): on Start it starts; during a recording it presses the first
      phase button (End Aura, End Seizure or Back to Usual Self).
- [ ] 7.4 While a recording runs, the complication shows the running time; after the end (or 12 minutes) it goes back
      to the timer icon. With "Hide Sensitive Complications" on, it is hidden in Always On.
- [ ] 7.5 First recording on the Watch: it asks for Health (workouts to share, heart rate to read). Allow. Record about
      2 minutes, lower your wrist in between: the timer keeps running with the screen off.
- [ ] 7.6 On the iPhone, the seizure from the Watch has heart rate (check Health: **no workout** is saved; watchOS may
      show some energy). Tell me where you would like heart rate shown on the seizure screen: it is stored, not yet
      shown.
- [ ] 7.7 Monitoring (debug build only, by hand): Start screen → "Monitoring (Test)". Shake your arm rhythmically for
      about 30 seconds: a 20-second countdown with "I'm OK". Tap I'm OK once (a cancelled detection is kept), and
      once let it run out (a recording starts a little before the shaking began).
- [ ] 7.8 A Release (TestFlight) build has no Monitoring switch.

### 8. Memory of the Watch extension (while doing 7)
- [ ] 8.1 Optional: in Xcode, Debug → Attach to Process → `AuraTrack7WatchWidgetsExtension` on the Watch, and look at
      the memory gauge while the complication updates. It should stay well under 10 MB.

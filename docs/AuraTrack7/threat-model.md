# Threat model v1 (AuraTrack7 for Apple)

**Version 1, 2026-12-26.** A design-stage model: the app is a skeleton, so almost
nothing below is built yet. Each row says in which milestone the defence arrives.
It is rechecked against the code in N21 and whenever a design decision changes.
Sources: `ROADMAP.md` (A3, A5, A6, A9), decisions D-4, D-5, D-6, D-8, D-12, D-13,
D-18, D-19, D-20, `extras.md`, `docs/decisions/locked-start.md`.

Items marked **(proposed)** are my additions, not yet decided by you.

## 1. What we protect

**Privacy**
| # | Asset | Notes |
|---|---|---|
| P1 | Seizure records | times, type, symptoms, notes, triggers, body map |
| P2 | Medicine and dose records | names, doses, times, reminders |
| P3 | Who the patient is | names, emergency contacts, clinician details |
| P4 | Video of a seizure | stays on the recording device (N13) |
| P5 | Health-store reads | heart rate, sleep and so on, read only (N18) |
| P6 | Keys | device key, Care Circle keys, backup password |
| P7 | Alerts and push addresses | sealed; the relay holds no records |
| P8 | Backup and export files | encrypted backup, CSV, PDF reports |

**Safety**
| # | Asset | Notes |
|---|---|---|
| S1 | Alerts get to the people who must act | 5-minute alert, one-minute warning, 12-minute stop, cluster alert |
| S2 | A recording is never lost | every tap is one write; crash recovery (N6) |
| S3 | A record is never lost or silently changed | D-18 |
| S4 | A seizure can be started fast, also when locked | F-1003 (N7) |

Safety outranks privacy where they conflict at the moment of a seizure
(for example the lock-screen start): the defence is to show neutral text, not to
block the start.

## 2. Who or what could cause harm

| Actor | Example |
|---|---|
| Someone with a lost or stolen locked phone | tries to read records |
| Someone with the unlocked phone | a curious person, a child, a colleague |
| A Care Circle member | curious, or an ex-member after a falling-out |
| Someone on the same Wi-Fi | listens or tries to join the Care Circle |
| The relay operator, or an attacker who takes over the relay | reads, forges, drops or replays alerts |
| Apple, Google and the push path | sees metadata |
| A malicious file | a backup, CSV or update file |
| Supply chain | a poisoned dependency, tool or CI action |
| A counterfeit or forked app | borrows the name |
| Ourselves (Grey-Matter AS) | we must hold no data we could leak |
| The environment | a dead battery, Focus mode, a permission switched off, a crash |

## 3. Trust boundaries
1. **The device:** Secure Enclave and Keychain (`ThisDeviceOnly`), file protection
   `.complete`, per-record AES-GCM on top (N5).
2. **The app and its extensions** (widgets, notification service, Live Activity,
   push provider) sharing the app group `group.eu.greymatter.auratrack7` (N3, N7).
3. **Phone and Watch** (WatchConnectivity; a cellular Watch can record standalone, N9).
4. **Care Circle devices** meeting on the same Wi-Fi (Bonjour and TLS with the
   Care Circle keys), or by QR code or file (N16; no hub, D-26). From N16b each device gets only
   what the person's keeper allows (D-32).
5. **The relay and the push services** (APNs now; FCM and UnifiedPush with Android).
6. **Files in and out:** backup, CSV, PDF, video.
7. **The build and release chain:** Xcode, GitHub Actions, signing keys.

## 4. Threats, defences and what is left

### Privacy
| # | Threat | What we do | When | What is left |
|---|---|---|---|---|
| T1 | Lost or stolen locked phone: records read from storage | File protection `.complete`; each record sealed with AES-GCM; keys in the Secure Enclave and Keychain, `ThisDeviceOnly` | N5 | Locked Start (`docs/decisions/locked-start.md`, the PWA design the native app follows in N7): events posted while locked are sealed to a public key, so the locked app can only append, never read. Four things are readable without unlocking, by design: a recovery marker (recording id and timestamps), the alert card (rescue medicine and emergency contacts by default; `lockedAlertContent` can reduce it to nothing personal), the last patient's random id (no name; a setting can show the name, `lockedShowName`), and the seizure start times used for the cluster warning. Someone holding a locked phone can learn that seizures happened, when, and the emergency contacts by default. **Decided (D-24): this default stays**, so a helper can see what to give and who to call |
| T2 | Someone uses the unlocked phone | App lock (PIN plus Face ID or Touch ID), locks after the time away you set, never during a recording; the OS limits attempts; the app-switcher snapshot is covered | N5 | While a recording runs there is no lock (safety); a person who knows the PIN |
| T3 | Data leaves in iCloud Backup or a device transfer | Keys are `ThisDeviceOnly`, so anything backed up is unreadable without them; a new phone gets its data through the Care Circle or our backup file | N5 | Sealed records still exist in an iCloud backup, unreadable; users must be told that moving phones needs the Care Circle or a backup file |
| T4 | System services learn the content | No Siri, Spotlight or suggestion donations with content; third-party keyboards refused; widgets and lock-screen surfaces show neutral text, no names by default | N5, N7 | Anything the user types into the OS elsewhere |
| T5 | Video escapes | File protection, never in iCloud, device backups or our backup file; **from N16b (D-32):** moves only to the person's home devices and carers with the `videos` grant, sealed, over the same Wi-Fi; deleted from a carer device when its grant ends; exported only from a home device or with `export`, after a warning | N13, N16b | A user who shares a video themselves; a carer who saved a copy elsewhere |
| T6 | Health-store data misused | Read only, never write (a test proves it); one permission per type; denial and partial data tested | N18 | The OS shows which app reads what |
| T7 | Someone on the Wi-Fi reads or joins the Care Circle | TLS with Care Circle keys; pairing by QR and PIN; devices removed get their key replaced | N16 | Bonjour reveals that a service exists. **Decided (D-24):** service names are random or generic (for example `AuraTrack7-3f9a`), never a patient or family name |
| T8 | A Care Circle member (or ex-member) reads more than intended | **D-32 (`sharing.md`):** a carer device holds only what the person's keeper granted, per category, signed by a keeper device and checked by the receiver; nothing before the keeper chooses; sync filtered per device; withdrawal, expiry or removal deletes confirmed copies; grant changes need the app lock; a watch measures only its wearer. Until N16b is built: every member sees every record | N16, N16b | What a device already showed, or a backup made before a withdrawal; a withdrawal missed in a chain of devices until they meet |
| T9 | The relay is compromised or malicious | Sealed addresses (a push token sealed to the relay's key plus a per-recipient secret); alerts signed by a member and sealed to the receiving device; constant size; no database, no logs; least-privilege keys; budget alert; maximum instances. Forged, replayed and unsigned alerts must be shown nowhere (tested). The relay's code is in its own public repository, `AuraTrack7-Relay`, with its own CI and deploy keys (D-24) | N17 | The relay sees timing, sizes and that an alert was sent; it can drop alerts, so alerts have other routes and the phone's own alarms never depend on it |
| T10 | Apple or Google as a data path | Payload is sealed; the push envelope carries only generic fields. Apple can see that a push went to a device, and when | N17, N24 | The visible envelope fields (sound, interruption level) cannot be sealed; the store privacy-label wording ("data not collected") must be checked word for word |
| T11 | The hub exposes data | **No hub (D-26):** this threat no longer applies; kept for its number | – | – |
| T12 | A malicious backup, CSV or update file | Parse defensively; nothing is written until you confirm; every problem is listed, never dropped; a record of an unknown type is kept and counted; backups are PBKDF2-SHA256 (600,000 rounds) plus AES-GCM | N5, N15 | A weak backup password |
| T13 | Logs or crash reports leak records | No analytics or crash SDKs. **Decided (D-24):** record content may be logged in debug builds only, with fake data; a release build logs no record content and a check proves it; system logging that could hold content is marked private | N5, N21 | A debug build run with real data could write content to a log that a user later shares; developers must never use real medical data (`CONTRIBUTING.md`). Apple's own crash reports if a user shares them |
| T14 | The Local Push extension is abused | **Dropped with the hub (D-26):** no Local Push Connectivity extension; kept for its number | – | – |
| T15 | Extensions and the app group widen access | Each extension gets only what it needs; the group container holds sealed data | N3, N7 | Review in N21 |

### Safety
| # | Threat | What we do | When | What is left |
|---|---|---|---|---|
| T16 | A record is lost in a crash | Every tap is one write; the seizure is written at Start; `recover()` finds unfinished recordings, also past 12 minutes | N6 | Hardware failure |
| T17 | A record is lost or changed in sync or merge | Field-level merge, dose rank, tombstones, a change log; shared test vectors | N2, N5 | Bugs: the vectors and property tests are the defence |
| T18 | A record is silently dropped or hidden | Unknown types and values are kept, synced, backed up and counted on Home; nothing is hidden without a notice (D-18) | N5 | A user who ignores the notice |
| T19 | Data from before 7.0.8 (no `dataVersion`) is brought in | **Decided (D-24):** the native app does not take in data older than 7.0.8. A file or backup holding such records is refused with a clear message before anything is written, and the native app never deletes records on load. (The PWA's deletion at load, D-18, is unchanged.) | N5, N15 | A user with only old data cannot move it over; the message says why and what to do |
| T20 | An alert never arrives | The alerts are scheduled as local notifications at Start so they fire with the app closed; time-sensitive, Critical if granted, AlarmKit where available; the app keeps the alert notifications first within iOS's 64-notification limit; Set-up shows every missing permission and what happens without it (D-20); routes are layered (the phone's own alarms, the relay, SMS; no hub, D-26) | N6, N17 | The phone is off, in Low Power or silenced with no entitlement; a permission the user turned off. Critical Alerts approval is pending (requested 2026-12-26) |
| T21 | A wrong or false alert | Clinical rules are settled and tested: alert at 5 minutes counted from Start, cluster of 3 inside one 8-minute window (D-19), 12-minute auto-stop. **Automatic Recording (D-30)** is opt-in, off by default, with a "not a medical device" notice; a 20-second countdown with I'm OK, then a recording from the estimated onset; cancelled ones are kept and counted; only on the patient's own watch, for its owner (D-35) | N4, N9, part 0, N16d | Missed or false starts: the rules are checked on synthetic traces only (not clinical validation, N25); the regulatory adviser confirms the wording (D-8) |
| T22 | The wrong person is recorded | Clear "Recording for" and patient colour on the recording screen | N6, N12 | User error; check in usability testing (N22) |
| T23 | A start is too slow or blocked | Start under 100 ms; the lock-screen start must not need an unlock (F-1003) | N6, N7 | Platform limits on lock-screen surfaces |
| T24 | A wrong date or time | Times to the second; local-date helpers, never `toISOString()` for a calendar day; HLC for ordering | N4, N5 | A user who sets the phone clock wrong |

### Supply chain and distribution
| # | Threat | What we do | When | What is left |
|---|---|---|---|---|
| T25 | A poisoned dependency | No third-party code in the shipped app; an SBOM with every release | N21 | The Apple toolchain itself |
| T26 | The build or CI is hijacked | CI has no secrets in pull requests; every GitHub Action is pinned by full commit hash, with the version in a comment (D-24; done for `apple.yml`); release signing uses an App Store Connect API key in a protected GitHub environment limited to release tags with you as approver | N0, N24 | GitHub as a platform |
| T27 | A counterfeit app under our name | Name policy (`TRADEMARKS.md`); official listing only; the source is public | N1, N24 | We cannot stop all copies |
| T28 | A malicious fork asks users for data | The licence cannot prevent it; the About screen points to the official source | N24 | Users who install a copy |
| T29 | The keeper role is misused or lost: a co-keeper, a teenager's handover, all keeper devices lost | Co-keepers can't remove each other, the more private choice wins for carers; handover shows what each device gets, alerts apart; at 18 the app asks, never automatic; the person's backup or the recovery kit restores the keeper role (D-32) | N16b | Family disputes (courts, not the app); a keeper who withdraws alerts against advice |
| T30 | A watch's data goes the wrong way: a carer's wrist, an unexported Family Setup watch | **D-35 (N16d):** a watch belongs to its iPhone's owner; a Caregiver's watch shows Start for [name] per person and never reads heart rate; heart rate and Automatic Recording only on the patient's own watch, for its owner; a seizure's heart rate is refused on receipt unless stamped by the patient's own device (`SharingPolicy.refusal`), and the refused record is listed, the sender keeping it; a paired watch sends only to its own iPhone, as the keeper chose; a Family Setup watch exports a sealed file by hand and reminds after 7 days (D-32) | Part 0, N16b, N16d | A patient's own watch worn by someone else reads their heart rate as the owner's (watchOS gives no wrist signal); a changed app on a patient's own device could still stamp a false heart rate; a watch lost before export loses those records; Mail or Messages see that a sealed file was sent |

## 5. Residual risks you are asked to accept
1. A person who knows the PIN, or who holds an unlocked phone during a recording, can read records.
2. The relay sees that an alert was sent, and when; it can drop alerts. The phone's own alarms are the guaranteed route.
3. Apple (and later Google) see push metadata, not content.
4. A removed Care Circle member, or a carer whose grant ended, keeps what their device already showed and any backup made before (D-32 deletes the synced copies where the device cooperates).
5. If Critical Alerts is refused, an alert may be silenced by a Focus or silent switch; the app says so in Set-up.
6. A weak backup password weakens the backup file.
7. **No route for an Android parent in the first release (D-24).** The PWA is deprecated and Android is skipped for now, so Care Circle alerts reach iPhone, iPad and Apple Watch members only. People without the app can get the SMS that the iPhone prepares and the user sends. The app, Set-up and the store listing say so plainly. This is a safety limit, not a privacy one: a family with an Android parent must know before they rely on it.

## 6. Questions, answered 2026-12-26 (decision D-24)
| # | Question | Your answer |
|---|---|---|
| 1 | Alert card on a locked phone (T1) | Keep the PWA default: rescue medicine and emergency contacts, reducible in settings |
| 2 | What the hub sees (T11) | Sealed data only |
| 3 | Data from before 7.0.8 (T19) | The native app does not take it in: refuse, never delete |
| 4 | Where the relay lives (T9) | Its own public repository, `AuraTrack7-Relay` |
| 5 | Logging record content (T13) | Allowed in debug builds only; release builds log none |
| 6 | Bonjour service names (T7) | Random or generic, never a name |
| 7 | CI actions (T26) | Keep GitHub Actions; pin by commit hash |
| 8 | Mixed Care Circles (residual 7) | PWA deprecated; Android skipped for now; no route for an Android parent in the first release |

**Still open** (the hub question is settled: no hub, D-26): whether the T13 debug-logging allowance needs a technical guard (for example a compile-time switch) in N5 **(proposed)**.

## 7. Changes
| Date | Change |
|---|---|
| 2026-12-26 | Version 1, written in N1 |
| 2026-12-26 | Version 1.1: your eight answers recorded (D-24); T1, T7, T9, T11, T13, T19, T26 and residual risk 7 updated; section 6 replaced by the answers |
| 2026-12-31 | Version 1.2: D-32 (whose data, grants, the watch's wearer, videos); T5 and T8 rewritten, T29 and T30 added, residual risk 4 updated; T11 and T14 marked dropped with the hub (D-26), T20's routes and T21 (Automatic Recording, D-30) brought up to date |
| 2027-01-02 | Version 1.3: D-35 (N16d): T21 and T30 for Belongs To (own devices and Caregiver devices), the heart-rate refusal on receipt |

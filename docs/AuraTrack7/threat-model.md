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
| P6 | Keys | device key, household keys, backup password |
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
| A household member | curious, or an ex-member after a falling-out |
| Someone on the same Wi-Fi | listens or tries to join the household |
| The relay or hub operator, or an attacker who takes over the relay | reads, forges, drops or replays alerts |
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
4. **Household devices** meeting on the same Wi-Fi (Bonjour and TLS with the
   household keys) or through the hub (N16).
5. **The relay and the push services** (APNs now; FCM and UnifiedPush with Android).
6. **Files in and out:** backup, CSV, PDF, video.
7. **The build and release chain:** Xcode, GitHub Actions, signing keys.

## 4. Threats, defences and what is left

### Privacy
| # | Threat | What we do | When | What is left |
|---|---|---|---|---|
| T1 | Lost or stolen locked phone: records read from storage | File protection `.complete`; each record sealed with AES-GCM; keys in the Secure Enclave and Keychain, `ThisDeviceOnly` | N5 | Locked Start (`docs/decisions/locked-start.md`, the PWA design the native app follows in N7): events posted while locked are sealed to a public key, so the locked app can only append, never read. Four things are readable without unlocking, by design: a recovery marker (recording id and timestamps), the alert card (rescue medicine and emergency contacts by default; `lockedAlertContent` can reduce it to nothing personal), the last patient's random id (no name; a setting can show the name, `lockedShowName`), and the seizure start times used for the cluster warning. Someone holding a locked phone can learn that seizures happened, when, and the emergency contacts by default. **Decided (D-24): this default stays**, so a helper can see what to give and who to call |
| T2 | Someone uses the unlocked phone | App lock (PIN plus Face ID or Touch ID), locks after the time away you set, never during a recording; the OS limits attempts; the app-switcher snapshot is covered | N5 | While a recording runs there is no lock (safety); a person who knows the PIN |
| T3 | Data leaves in iCloud Backup or a device transfer | Keys are `ThisDeviceOnly`, so anything backed up is unreadable without them; a new phone gets its data through the household or our backup file | N5 | Sealed records still exist in an iCloud backup, unreadable; users must be told that moving phones needs the household or a backup file |
| T4 | System services learn the content | No Siri, Spotlight or suggestion donations with content; third-party keyboards refused; widgets and lock-screen surfaces show neutral text, no names by default | N5, N7 | Anything the user types into the OS elsewhere |
| T5 | Video escapes | Stays on the recording device, file protection, never in the cloud backup | N13 | A user who shares a video themselves |
| T6 | Health-store data misused | Read only, never write (a test proves it); one permission per type; denial and partial data tested | N18 | The OS shows which app reads what |
| T7 | Someone on the Wi-Fi reads or joins the household | TLS with household keys; pairing by QR and PIN; devices removed get their key replaced | N16 | Bonjour reveals that a service exists. **Decided (D-24):** service names are random or generic (for example `AuraTrack7-3f9a`), never a patient or family name |
| T8 | A household member (or ex-member) reads more than intended | By design every member sees the household's followed patients; removing a device replaces the key and stops future sync | N16 | A removed member keeps what they already synced |
| T9 | The relay is compromised or malicious | Sealed addresses (a push token sealed to the relay's key plus a per-recipient secret); alerts signed by a member and sealed to the receiving device; constant size; no database, no logs; least-privilege keys; budget alert; maximum instances. Forged, replayed and unsigned alerts must be shown nowhere (tested). The relay's code is in its own public repository, `AuraTrack7-Relay`, with its own CI and deploy keys (D-24) | N17 | The relay sees timing, sizes and that an alert was sent; it can drop alerts, so alerts have other routes and the phone's own alarms never depend on it |
| T10 | Apple or Google as a data path | Payload is sealed; the push envelope carries only generic fields. Apple can see that a push went to a device, and when | N17, N24 | The visible envelope fields (sound, interruption level) cannot be sealed; the store privacy-label wording ("data not collected") must be checked word for word |
| T11 | The hub exposes data | One generic hub that the household runs; spoken to over TLS with household keys; **the hub sees sealed data only (D-24):** it stores and forwards what it cannot read, and the hub protocol (N2) is written that way | N2, N16 | A hub computer that is taken over can drop or delay data, and learn timing and sizes, but cannot read records |
| T12 | A malicious backup, CSV or update file | Parse defensively; nothing is written until you confirm; every problem is listed, never dropped; a record of an unknown type is kept and counted; backups are PBKDF2-SHA256 (600,000 rounds) plus AES-GCM | N5, N15 | A weak backup password |
| T13 | Logs or crash reports leak records | No analytics or crash SDKs. **Decided (D-24):** record content may be logged in debug builds only, with fake data; a release build logs no record content and a check proves it; system logging that could hold content is marked private | N5, N21 | A debug build run with real data could write content to a log that a user later shares; developers must never use real medical data (`CONTRIBUTING.md`). Apple's own crash reports if a user shares them |
| T14 | The Local Push extension is abused | It connects only to the household's own hub, only on Wi-Fi names the user chose, and only turns a sealed alert into a local notification; it sends nothing to anyone else | N17 | Not requested from Apple yet; may be refused or dropped |
| T15 | Extensions and the app group widen access | Each extension gets only what it needs; the group container holds sealed data | N3, N7 | Review in N21 |

### Safety
| # | Threat | What we do | When | What is left |
|---|---|---|---|---|
| T16 | A record is lost in a crash | Every tap is one write; the seizure is written at Start; `recover()` finds unfinished recordings, also past 12 minutes | N6 | Hardware failure |
| T17 | A record is lost or changed in sync or merge | Field-level merge, dose rank, tombstones, a change log; shared test vectors | N2, N5 | Bugs: the vectors and property tests are the defence |
| T18 | A record is silently dropped or hidden | Unknown types and values are kept, synced, backed up and counted on Home; nothing is hidden without a notice (D-18) | N5 | A user who ignores the notice |
| T19 | Data from before 7.0.8 (no `dataVersion`) is brought in | **Decided (D-24):** the native app does not take in data older than 7.0.8. A file or backup holding such records is refused with a clear message before anything is written, and the native app never deletes records on load. (The PWA's deletion at load, D-18, is unchanged.) | N5, N15 | A user with only old data cannot move it over; the message says why and what to do |
| T20 | An alert never arrives | The alerts are scheduled as local notifications at Start so they fire with the app closed; time-sensitive, Critical if granted, AlarmKit where available; the app keeps the alert notifications first within iOS's 64-notification limit; Set-up shows every missing permission and what happens without it (D-20); routes are layered (the phone, the hub, the relay, SMS) | N6, N17 | The phone is off, in Low Power or silenced with no entitlement; a permission the user turned off. Critical Alerts approval is pending (requested 2026-12-26) |
| T21 | A wrong or false alert | Clinical rules are settled and tested: alert at 5 minutes counted from Start, cluster of 3 inside one 8-minute window (D-19), 12-minute auto-stop. A detected seizure (hidden until approval) shows a countdown, then starts a recording from the estimated onset; cancelled detections are kept and counted | N4, N9 | Detection cannot ship before regulatory approval (D-8, D-12) |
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

## 5. Residual risks you are asked to accept
1. A person who knows the PIN, or who holds an unlocked phone during a recording, can read records.
2. The relay sees that an alert was sent, and when; it can drop alerts. The phone's own alarms are the guaranteed route.
3. Apple (and later Google) see push metadata, not content.
4. A removed household member keeps what they already synced.
5. If Critical Alerts is refused, an alert may be silenced by a Focus or silent switch; the app says so in Set-up.
6. A weak backup password weakens the backup file.
7. **No route for an Android parent in the first release (D-24).** The PWA is deprecated and Android is skipped for now, so household alerts reach iPhone, iPad and Apple Watch members only. People without the app can get the SMS that the iPhone prepares and the user sends. The app, Set-up and the store listing say so plainly. This is a safety limit, not a privacy one: a family with an Android parent must know before they rely on it.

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
| 8 | Mixed households (residual 7) | PWA deprecated; Android skipped for now; no route for an Android parent in the first release |

**Still open:** whether the hub is needed at all with no PWA and no Android (see D-24); and whether the T13 debug-logging allowance needs a technical guard (for example a compile-time switch) in N5 **(proposed)**.

## 7. Changes
| Date | Change |
|---|---|
| 2026-12-26 | Version 1, written in N1 |
| 2026-12-26 | Version 1.1: your eight answers recorded (D-24); T1, T7, T9, T11, T13, T19, T26 and residual risk 7 updated; section 6 replaced by the answers |

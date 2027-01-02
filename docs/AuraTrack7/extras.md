# AuraTrack7 platform extras

What each platform adds beyond parity. Every extra must pass the privacy rules in `ROADMAP.md` A3 (no content to Siri, Spotlight or suggestions; neutral text on the lock screen and watch face; nothing written to HealthKit or Health Connect). Clinical rules are unchanged: no extra buttons on the recording screen; extra ways to *start* a recording are allowed.

**D-20 applies to every row:** an extra states what it **needs** (minimum OS, hardware, permission or entitlement) and what the user gets **otherwise**. An extra without a fallback is not built, and safety (the alert, the warning, the 12-minute stop) never depends on one. Data an extra creates has a shared code in the spec first, so every other device can show it or at least count it (D-18).

**Checked against the vendors' documentation: not yet.** The "Needs" and "Otherwise" columns were written on 2026-11-06 from what was known then; each is checked before the milestone that builds it (permissions and entitlements in N0 Part B). Rows marked ⚠ have a known risk.

Columns: **ID · extra · N · needs · otherwise · privacy note · state**

## iPhone (minimum iOS 26)
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-101 | Live Activity and Dynamic Island (timer, phase) | N7 | Dynamic Island: iPhone 14 Pro or later (every iPhone 15); the user can switch Live Activities off | Live Activity on the Lock Screen only; with Live Activities off, the scheduled notifications still fire | No name unless `lockedShowName` | built N7, needs device check |
| X-102 | Control Center control "Start recording" | N7 | The user adds it | Lock Screen widget, Siri, the app | Starts the locked-start dropbox | built N7, needs device check |
| X-103 | Lock Screen widget and Lock Screen control | N7 | The user adds it | Control Center | Neutral text | built N7, needs device check |
| X-104 | Action Button | N7 | iPhone 15 Pro, 16 or later (hardware) | Control Center, Lock Screen control, Back Tap through Shortcuts | | built N7, needs device check |
| X-105 | Siri and Shortcuts (App Intents: start recording only) | N7 | Nothing extra | The app | No content donated | built N7, needs device check |
| X-106 | Critical Alerts | N6, N17 | Apple's entitlement (may be refused) and the user's permission ⚠ | Time-sensitive notifications plus the full-screen alert in the app; X-109 on iOS 26 | | app side built (N6, N17); Apple's entitlement requested 2026-12-26, waiting |
| X-107 | Home Screen widgets (last seizure, today's doses) | N10, N11 | The user adds it | Read-only widget | Neutral text; shown only when unlocked if set | last-seizure widget built N10; a doses widget not built |
| X-108 | Alerts through Focus | N17 | Time-sensitive notifications (on by default; the user can turn them off per Focus) | Critical Alerts if granted; otherwise the alert waits for Focus to end ⚠ (stated at setup) | | time-sensitive notifications built N6; needs device check |
| X-109 | AlarmKit alarms for the alert, warning and 12-minute stop (new, D-20) | N6, N17 | The user's permission | Time-sensitive or Critical (X-106) | Neutral text | built N6–N7, needs device check |
| X-111 | Set-up wizard on first launch, and again from Settings (change this person's set-up or add a person) | N12 (12.9) | Nothing extra | Settings and People hold every value; the wizard can be put off | Writes details and settings only, never a record; closes when a recording starts | built N12; UI tests ran in the N12d run |
| X-112 | First aid on the Lock Screen during a recording (the person's emergency plan on the Live Activity, the emergency screen and the Watch) | N12.13 | Live Activities allowed; the plan entered | The plan inside the unlocked app; the alerts are unchanged | **Off by default (D-26)**; whoever turns it on sees exactly what will show; no name unless chosen | built N12b (Live Activity card from Start, the plan in the alert notification; Watch with N9 part 1), needs device check |
| X-113 | Travel card: first aid and the plan in the local language, the local emergency number; **trips** (N12.15): several per person with country and dates, prepared before leaving, a Home card and the local number during the trip, a reminder 3 days before | N12.14, N12.15 | Translation framework languages downloaded on the device; notifications for the reminder | The plan in the app's language; the number from the plan or the country list; no reminder without notifications | On the device only; machine translation marked as such, kept with the trip so it opens offline. The country from the location (when in use, asked when the card opens; Apple Maps names the country, nothing kept), else the current trip, else picked | N12b built; N12.15 built 2026-12-28, needs device check |
| X-119 | One Permissions page (`AuraPermission`): every permission the app asks for, with what it is for and what happens without it; the set-up wizard's Permissions step and Settings → Permissions are the same page | N12b | Nothing (each row states its own needs) | Each permission can be allowed later in Settings; a unit test keeps the list and Info.plist's reasons in step | Neutral text | built N12b |
| X-120 | 3D body map: finer parts with the side from the tap, where it started and how it spread, the body heat map in History and R-1 | N8c | Nothing (RealityKit on every iOS 26 device) | The labelled list of parts | Model from MakeHuman (CC0); no sex or gender asked | built N8c (2026-12-30), needs your look at the running app |
| X-114 | Scanning a medication box or label to fill in the form and add a new box to the supply | N11b | Camera permission; VisionKit text recognition | Typing, as now | On the device only; the person checks before saving; the dose check still applies | built N11b (VisionKit live text; name picked from the lines read), needs device check |
| X-115 | Automatic encrypted backup on a schedule to a folder you choose | N15 | BackgroundTasks (iOS decides when); a folder chosen in Files or iCloud Drive | The manual backup and its reminder (N12) | The file is encrypted; the cloud holds unreadable data only | built N15; tests pass (2026-12-28 run) |
| X-116 | Hands-free phases by voice (End Aura, End Seizure, Back to Usual Self) | N9 part 1 | Siri on; the phrases set up | The buttons, as now | No content donated; no buttons added to the recording screen | built N9 part 1 (iPhone and Watch phrases), needs device check |
| X-117 | Assistive Access: the app optimised for Apple's simplified mode | N12 (key), N20 | A trusted supporter adds the app to Assistive Access | Without the key the system shows the app in a reduced frame | Nothing extra | key added N12, needs device check |
| X-118 | Where it happened: location sealed in the Care Circle alert and saved on the seizure | N17 | Location permission (when in use); the Care Circle turns it on | Alerts and records without a location | **Opt-in, off by default (D-26)**; sealed end to end; a new code in the spec | app side built N17: the place sealed in the alert; not yet saved on the seizure; off until the relay is deployed |
| X-110 | Rolling notification schedule | N6, N11 | iOS keeps at most 64 pending local notifications per app ⚠ (alerts, dose reminders for every patient, wellbeing, backup) | Schedule the nearest ones first; refill on opening the app and in background refresh; recording alerts always come first | | not started |

## iPad (minimum iPadOS 26)
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-201 | Split view everywhere it helps | N10, N19 | Regular width | One column, like the iPhone | | built (N10, N19); audits in N19b |
| X-202 | Multiple windows and Stage Manager | N19 | Stage Manager on supported iPads; the newer window system on iPadOS 26 | Split View and Slide Over | App-switcher cover per window | built (N19); device check in N19b |
| X-203 | Keyboard shortcuts and menu commands | N19 | A hardware keyboard; the menu bar on iPadOS 26 | Touch | | built (N19); device check in N19b |
| X-204 | Apple Pencil on the body map | N8, N19 | An Apple Pencil | Finger | | built (N19: tap, hover highlight); Pencil hover device check in N19b |
| X-205 | Drag and drop of reports | N19 | | Share sheet | Only when the user drags | built (N19: reports, CSV out; video in); device check in N19b |

## Apple Watch (minimum watchOS 26)
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-301 | Recording on the wrist (Start, phases, Stop, haptics) | N9 | watchOS 26 (Series 6 or later) | The phone | | built N9 part 1, needs device check |
| X-302 | Complications and Smart Stack | N9 | The user adds it | Open the app | Neutral text | built N9 (2026-12-29), needs device check |
| X-303 | Double Tap | N9 | Series 9, Ultra 2 or later (hardware) | Tap the screen | | built N9 (2026-12-29), needs device check |
| X-304 | Action Button (Ultra) | N9 | Apple Watch Ultra; it starts workouts or intents, so it depends on the App Review answer (B1.3) ⚠ | Complication, the app | | the Watch control written (N9, `AuraWatchControl`); needs device check on an Ultra |
| X-305 | Standalone recording on a cellular watch | N9 | A cellular watch with a plan, or a known Wi-Fi | Without a connection the recording is saved on the watch and synced later; its alerts to others wait (stated in the watch app) ⚠ | | not started: a Watch away from its iPhone sends through the relay itself (waits for the relay); a Family Setup watch after N16b (D-32) |
| X-306 | Heart rate during a recording | N9 | HealthKit read permission; a high rate needs a workout session | No heart rate shown | Read only, stays on device; other platforms do not see it | built N9 (workout session, D-28); only on the patient's own watch, for its owner (D-35, N16d); a Caregiver device never reads Health |
| X-307 | Automatic Recording (strong, rhythmic movement noticed; starts from the estimated onset; never called detection on screen, D-30) | N9, N25 | Workout session (App Review); regulatory approval | Hidden; manual recording | Hidden until regulatory approval; off by default; start source `detected` in the spec (D-18, D-20) | built as **Automatic Recording** (D-30): opt-in in every build, off by default, with a notice; only on the patient's own watch, for its owner (D-35, N16d); clinical validation N25 |

## Android phone (minimum Android 12, API 31)
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-401 | Quick Settings tile "Start recording" | N7 | The user adds the tile; on Android 14+ a tile opens the app only through a `PendingIntent` | Ongoing notification, app shortcut, the app | | not started |
| X-402 | Ongoing timer notification; Live Updates on Android 16 | N7 | Notification permission (Android 13+); Live Updates: Android 16 | A normal ongoing notification; with notifications denied the recording still runs and the app says alerts are off | No name unless `lockedShowName` | not started |
| X-403 | Lock-screen shortcut | N7 | ⚠ No known public API for an app's own lock-screen shortcut on phones: to check, likely dropped | The QS tile (usable from the lock screen) and the activity shown over the lock screen | | not started |
| X-404 | Glance home-screen widgets | N7, N10, N11 | Home screen on all versions; lock-screen widgets only on some devices and newer versions (to check) | Read-only widget | Neutral text | not started |
| X-405 | Automatic SMS to chosen contacts | N17 | `SEND_SMS`; Google Play allows it only for listed uses ⚠ (declaration needed, may be refused); F-Droid unrestricted | A prepared message the user sends (as on iPhone) | Plain text, wording chosen by the Care Circle, explained at setup | not started |
| X-406 | Alert through Do Not Disturb and over the lock screen | N6, N17 | Alarm sound (`USAGE_ALARM`); bypassing Do Not Disturb needs the user's consent; full-screen alerts: on Android 14+ only granted by default to calling and alarm apps ⚠ | A high-priority notification with alarm sound; the app asks for full-screen permission in Set-up and says when it is missing | | not started |
| X-407 | App shortcuts | N7 | Launcher support | The app | | not started |
| X-408 | Timing that survives a closed app (new, D-20) | N6 | Foreground service of a type Play accepts for this use (`health` needs a body-sensor or activity permission on Android 14+; `specialUse` needs a Play declaration) ⚠; exact alarms: denied by default on Android 14+ for new installs | The foreground service keeps its own clock while recording; without exact alarms, dose reminders may be a few minutes late (stated) | | not started |

## Android tablets and foldables
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-501 | Adaptive list-detail layouts | N10, N19 | Medium or expanded width | One column | | not started |
| X-502 | Foldable postures | N19 | A foldable | Normal layout | | not started |
| X-503 | Keyboard, mouse, drag and drop | N19 | The hardware | Touch, share sheet | | not started |

## Wear OS (Play build; minimum Wear OS 4, API 33)
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-601 | Recording on the wrist | N9 | Play build (Wearable Data Layer) | The phone; F-Droid builds have no watch app | | not started |
| X-602 | Tiles and complications | N9 | | Open the app | Neutral text | not started |
| X-603 | Heart rate during a recording | N9 | Health Services and the body-sensor permission (renamed on newer Wear OS: to check) | No heart rate shown | Read only, stays on device; other platforms do not see it | not started |
| X-604 | Seizure detection | N9, N25 | Foreground health service; regulatory approval | Hidden; manual recording | Hidden until regulatory approval; off by default; start source `detected` in the spec | not started |

## Both platforms
| ID | Extra | N | Needs | Otherwise | Privacy note | State |
|---|---|---|---|---|---|---|
| X-701 | Health data views and simple statistics (HR, HRV, sleep, activity, SpO2, breathing, temperature, cycle) | N18 (deferred) | HealthKit read permissions per type. Health Connect: built in from Android 14, a separate app on 12–13 (often missing on F-Droid phones) ⚠; data older than 30 days and reading in the background need extra permissions ⚠; skin temperature only on newer versions | Each missing type is left out with a note ("no heart-rate data for this time"); never a guess | Read only; cycle opt-in; neutral wording; stays on the device that read it | not started |
| X-702 | Dose reminders with "Taken" from the notification | N11 | Notification permission; exact alarms on Android (X-408); the 64-notification limit on iOS (X-110) | Reminders shown in the app's dose panel | Neutral text | built N11 (Taken and Snooze actions), needs device check |
| X-703 | Real background alerts (closed app) | N6, N17 | X-106/X-109 (iOS), X-406/X-408 (Android) | In-app alert only when the app is open (stated) | Sealed end to end | local alerts scheduled at Start built N6; the relay route built N17, off until deployed |
| X-704 | Medications and logged doses read from Apple Health | N18 (deferred) | HealthKit Medications API read permission (iOS 26) | Medications typed in or scanned | Read only, never written | not started |

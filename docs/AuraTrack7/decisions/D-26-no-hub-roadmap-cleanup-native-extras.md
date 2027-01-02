# D-26: No home hub; the roadmap cleaned of its history; ten native additions

**Decided:** 2026-12-28, by you, one question at a time, after the review of the milestone list.
Supersedes D-6 (generic hub) and D-11 (native and PWA through the hub). Settles the open point in
D-24 ("whether the hub still serves any purpose"). Narrows D-8 (Class I is pending the
classification check, decision 15 of the terminology review, `../glossary.md`).

## 1. No home hub
Care Circle devices sync when they meet on the same Wi-Fi (Bonjour + TLS, random service names, D-24)
or by QR code or file. Alerts go through each device's own alarms and the sealed relay (D-5). Nothing
for a family to install or run. **Accepted limit:** two phones apart for days sync only when they
meet again; alerts still reach them through the relay.

What goes with it: the hub client, the hub protocol, the Local Push Connectivity extension and its
entitlement request, the "at home through the hub" alert route, native ↔ PWA sync (D-11), and the
Mac app hosting a hub (N28). `AuraTrack7-Server` stays in the web repository as the PWA's, untouched.

## 2. The roadmap without its history
One pass over `ROADMAP.md`: built milestones point to their sign-off files; PWA leftovers out (N15's
PWA backup restore and "Moving to the app" guide, D-25; N27 "the PWA's new role" removed; A8's
PWA-parity rule replaced by "the PWA is a reference, not a limit"); the TypeScript-reference lines
(N0, N2, B3), the old spec paths (N2), Kotlin and three-platform lines (N4, N14) and the PIN (N5, K1)
corrected; every Android, Wear OS, F-Droid, Firebase, FCM, UnifiedPush and TalkBack line moved into
Phase A, where the settled Android design is kept whole; Class I stated as pending the check.

## 3. Ten native additions, and where they go
| # | Addition | Where |
|---|---|---|
| 1 | Automatic encrypted backup on a schedule to a folder you choose (iCloud Drive or Files); the cloud holds an unreadable file only | N15, with restore |
| 2 | First aid on the Lock Screen during a recording: the person's own emergency plan on the Live Activity, the emergency screen and the Watch. **Off by default**; whoever turns it on sees exactly what will show | N12.13 |
| 3 | Hands-free phases by voice (Siri: End Aura, End Seizure, Back to Usual Self); no buttons added | N9 part 1, phone and Watch |
| 4 | Assistive Access: the app marked as optimised (`UISupportsFullScreenInAssistiveAccess`) now, with a device check; refined in N20 | N12 now, N20 |
| 5 | Medications read from Apple Health (HealthKit Medications API, read only) | N18 |
| 6 | Scanning a medication box or label to fill in the form (VisionKit, on the device); the person checks and saves | N11b, right after N12 |
| 7 | Emergency card when travelling: first aid and the plan in the local language (Translation framework, on the device, marked as machine translation; the 9 app languages reviewed) and the local emergency number | N12.14, after N12.13 |
| 8 | Questions for the doctor: a list kept between visits, printed at the top of the report | N14 |
| 9 | Medication supply: amount left, counted down by doses taken, "About N days left", a reminder before it runs out; a new box adds to it | N11b, with the box scan |
| 10 | Where it happened: location sent sealed with the Care Circle alert **and** saved on the seizure for the diary. **Opt-in, off by default**; a new code in the spec, a clear permission text | N17 |

Each gets its spec section and `proposed` cases before it is built where it stores something new
(9, 10, and 2 and 7 through the emergency plan), and its `extras.md` row (D-20).

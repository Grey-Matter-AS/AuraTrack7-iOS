# N7 sign-off: lock screen and system entry points

**Built 2026-12-26 (Mac).** Plan and scope: `N7.md`. The widget extension builds with the control, the Lock Screen widget and the Live Activity, and is embedded in the app.

## What was checked (all run today)
| Check | Result |
|---|---|
| `swift test` AuraStore: drop box (15 new cases, including taps from the Lock Screen building the whole seizure at merge and taps merged in two rounds: unavailable, switched off, merge as locked seizure, sealed at rest, no double start, merge twice, tampered entry kept apart, wrong name, key made once, wrong key never replaced, resumes without question) | pass |
| `swift test` AuraRules, AuraCrypto, AuraModel, AuraVectors, AuraReports | pass |
| iPhone app builds (with the app group, Live Activities key and the Siri phrase), Watch app builds | pass |
| Layout and accessibility audit of Home, recording, emergency screen, iPhone 18 Pro | pass |
| `swift-format lint --strict` | clean |

## Not checked
- **Everything on a device.** The simulator has no Lock Screen, Control Center gallery, Action Button or Live Activity that behaves like the phone, and the app group needs your team's signing. Please check: add the control to Control Center and the Lock Screen; press it with the phone locked; the notifications at 4, 5 and 12 minutes; open the app and see the recording carry on; Siri phrase; Live Activity timer and phase.
- The widgets and the Live Activity have not been seen on screen, only built. The preview tool was not used for them.
- The drop box merge is tested with files on the Mac; the app group folder and file protection are tested on a device only.
- F-1003 "from every entry point" cannot be signed off until the above is done.

- The Live Activity buttons were built, not seen. A real device is the only honest check, including a tap after the app was ended by iOS.

- **Sound alarms** (AlarmKit) compile and the scheduler is unit-tested only as a combination; the alarm itself ringing, the permission prompt and the 26.0 versus 26.1 alert styles need a device. Please check: turn "Sound Alarms" on in Set-up, allow it, set the phone silent, start a recording and wait for the warning at 4 minutes.

## For you
1. The device check.
2. Confirm the four decisions in `N7.md`.
3. Read, commit. Then N8 (editor and logging) or the early "Add details" step.

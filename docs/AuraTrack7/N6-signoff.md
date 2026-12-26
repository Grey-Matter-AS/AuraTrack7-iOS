# N6 sign-off: recording engine, Home and recording screens

**Built 2026-12-26 (Mac).** Plan and scope: `N6.md`.

## What was checked (all run today)
| Check | Result |
|---|---|
| `swift test` AuraVectors, AuraModel, AuraRules (with alert schedule, digits), AuraCrypto, AuraStore (with recording controller), AuraReports | pass |
| Layout and accessibility audit of Home, recording and the emergency screen, 2 text sizes x light/dark, iPhone 18 Pro and iPhone 17e | pass |
| App unit tests (iPhone 17e) | pass |
| iPhone app and Watch app build | pass |
| `swift-format lint --strict` | clean |

## Found on the way
- The audit failed on the phase dot's contrast, the fixed 72 pt timer (now scales), clipped text in the emergency banner, and content behind the emergency screen (now hidden from VoiceOver while it shows). All fixed in the code, not exempted. Only "Save" stays exempted from before.

## Not checked or not built
- **On a device:** notifications and time-sensitive delivery, haptics, the screen staying awake, the app lock, and recovery after the app is killed.
- Start under 100 ms is not measured.
- "Log symptoms" is a placeholder sheet. Quick-note labels are placeholders. English strings are not yet in `Labels.xcstrings`.
- Not built: the symptom strip (F-215), the "Recording for" patient label (F-213), locked-recording cards, "Add details". Rescue medication and contacts on the emergency screen come with N11/N12. Widget and Lock Screen start is N7.
- Log past seizure takes seconds through a separate picker.

## For you
1. Read and commit.
2. Confirm the three decisions in `N6.md`.
3. Device check above, especially a 5-minute recording with the phone locked.
4. Approve N7.

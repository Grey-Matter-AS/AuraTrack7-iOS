# D-22: Scope, minimum OS, version and fallbacks of the first iOS release

**Decided:** 2026-12-24, by you (the seven questions of `ios-requirements.md`). Amends D-2 and D-20.

## Decision
1. **Care Circle sync and the hub client are in the first release** (N16, N17).
2. **The Apple Watch app is in the first release** (N9). Detection stays hidden (D-12).
3. **Minimum iOS 26, iPadOS 26, watchOS 26.** You need iPhone 15 and newer supported; the App Store limits by OS version, not model, so older devices that run iOS 26 can also install. iPhone 15 and newer are the iPhones we test and answer for first; small screens stay in the layout audit.
4. **Version 7.0.x**, continuing the PWA's numbering. The project stays at 7.0.8 until release.
5. **Fallbacks accepted:** the release does not wait for Critical Alerts or Local Push Connectivity. Without them: time-sensitive notifications, AlarmKit alarms (with the user's permission) and the in-app full-screen alert, and the app says plainly what may not sound.
6. **Separate iOS repository with copied shared files:** see D-23.
7. **Nothing added** to the first release beyond `ios-requirements.md`.

## Why it matters
D-20 point 4 ("audits on the oldest and newest OS") now means iOS 26 and the current release. An iOS 26 / watchOS 26 simulator runtime (or a device) is needed to run it.

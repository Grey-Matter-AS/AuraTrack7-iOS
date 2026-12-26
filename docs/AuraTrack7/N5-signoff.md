# N5 sign-off: secure store and app lock

**Built 2026-12-26 (Mac).** Plan and scope: `N5.md`.

## What was checked (all run today)
| Check | Result |
|---|---|
| `swift test` AuraCrypto: primitives (NIST, RFC 5869/7914/5903), recovery kit, backup file, drop box vectors (20 cases) and round trips | pass |
| `swift test` AuraStore: clock (16) and merge (18) vector cases, store, backup service, Keychain, app lock, property tests (merge commutative, associative, idempotent) | pass |
| `swift test` AuraModel, AuraRules (now with the lock policy), AuraVectors, AuraReports | pass |
| iPhone app and Watch app build with xcodebuild (no warnings in our code) | pass |
| Title UI test with the lock switched off by launch argument | pass |
| `swift-format lint --strict` | clean |

## Found on the way
- The backup spec lists `exportedAt` in the file header, but the approved vector has none; the file has none (`exportedAt` is inside the sealed payload).
- The Reports skeleton still used symbols removed in N4; fixed.
- Nothing from before 7.0.8 is read: such a record, in a backup or a merge, is refused with nothing written; loading never deletes.

## Not checked
- **The lock screen on a real device.** The simulator has no passcode, so it unlocks at once. Please run it on the iPhone: cold start asks for Face ID or the passcode; leave the app for over a minute and come back; cancel and use the Unlock button; the app switcher shows a plain screen.
- Disk behaviour on a device (file protection) and a Keychain run on a device. The Keychain test runs on this Mac only.
- No vectors yet for unknown record types and the data-version refusal; they are covered by Swift tests only. Proposed: add vectors to N2's files on your approval.
- Branch coverage is not measured by this toolchain.

## For you
1. Read and commit. Add `Packages/AuraStore`, `AuraCrypto` in Xcode only if you want to run their tests from Xcode (the app reaches them through AuraKit).
2. Device check above.
3. Decide: lock on by default, one minute (see `N5.md`).

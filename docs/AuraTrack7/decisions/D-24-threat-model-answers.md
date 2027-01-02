# D-24: Your answers to the threat-model questions (and the PWA)

**Decided:** 2026-12-26, by you, one question at a time, after reading `../threat-model.md` v1. Amends D-18 (point 4, for the native app), D-3 (where the relay lives), D-6 (what the hub sees), D-14 (how actions are pinned). Reaffirms D-21 (Android deferred).

## Decisions
1. **Locked-phone alert card (T1):** keep the PWA default. It shows rescue medicine and emergency contacts; a setting can reduce it (`lockedAlertContent`, `lockedShowName`; decision 5 in `docs/decisions/locked-start.md`).
2. **The hub sees sealed data only (T11):** it stores and forwards data it cannot read, like the relay. N2 writes the hub protocol that way.
3. **The native app does not take in data older than 7.0.8 (T19):** a file or backup with records that have no `dataVersion` is refused with a clear message, before anything is written. The native app never deletes records on load. (D-18 point 4, deleting such records at load with a notice on Home, stays true for the PWA.)
4. **The relay lives in its own public repository, `AuraTrack7-Relay` (T9),** with its own CI and deploy keys. It is not in this repository and not in the web repository.
5. **Logging (T13):** record content may be logged in **debug builds only**, with fake data. A **release build must log no record content**, and a check proves it (N5, N21). System logging that could hold content is marked private. Never use real medical data while developing (`CONTRIBUTING.md`).
6. **Bonjour service names are random or generic, never a patient or family name (T7).** Example: `AuraTrack7-3f9a`.
7. **GitHub Actions stay (D-14), run on pull requests and by hand, and every action is pinned by full commit hash** with the version in a comment (T26). `apple.yml` is pinned.
8. **The PWA is deprecated** ("consider PWA as deprecated"), and **Android is skipped completely for now** (D-21 stands; you considered bringing alerts forward and decided against it). The first release is for Care Circles of iPhone, iPad and Apple Watch.

## What follows from 8 (written down, not decided further)
- A parent on Android has **no route** to Care Circle alerts in the first release: the PWA no longer counts as one, and Android waits for Phase A. The only route left for people without the app is the SMS that the iPhone prepares and the user sends (A5, route 4). The app, the listing and Set-up must say plainly who the first release is for.
- D-11 (native to PWA through the hub or a file) and the roadmap lines about mixed Care Circles lose their purpose while the PWA is deprecated.
- The PWA's TypeScript packages remain the reference implementation for rules and test vectors (N2) until you say otherwise; "deprecated" is taken to mean no new users and no new features, not deleted.
- N15 (restore from a PWA backup) stays so that existing PWA data can move over; the "Moving to the app" guide in the PWA (N15) stays optional.
- **To decide later:** whether the hub still serves any purpose with no PWA and no Android (it still serves iPhone Care Circles for at-home alerts and sync, N16); and the shape of N27 ("the PWA's new role").

## Why
Each answer keeps data on the Care Circle's devices, keeps what a stranger or the network learns to a minimum, and keeps the first release small enough to finish and test properly.

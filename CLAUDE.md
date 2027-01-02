# AuraTrack7 for Apple: instructions for Claude

This repository (`AuraTrack7-iOS`) is the iPhone, iPad and Apple Watch app of AuraTrack7, a
privacy-first seizure-tracking app for people with epilepsy and their carers. The web app (the PWA,
deprecated since 2026-12-26, D-24), the server and the shared packages live in the web repository
(`Grey-Matter-AS/AuraTrack7`), which was also this app's home until 2026-12-24 (D-23). The push
relay will be its own public repository, `AuraTrack7-Relay` (D-24). Android is skipped for now: the
first release is for iPhone, iPad and Apple Watch Care Circles.

## Start of every session

1. Run `git branch --show-current` and `git status --short`. Say which branch you are on.
2. Read `docs/AuraTrack7/STATUS.md` (live state and next step; the source of truth), then
   `docs/AuraTrack7/ROADMAP.md` (Part A is binding) and the current milestone's `N<n>.md`.
3. Tell the user in two or three lines what the state is and what you propose. The user approves a
   milestone's plan before it starts.

In the plan documents, a path starting `AuraTrack7-Apple/` means the root of this repository.

## Where to find what

| Question | Look in |
|---|---|
| Live state, next step, open questions | `docs/AuraTrack7/STATUS.md` |
| Plan and milestones | `docs/AuraTrack7/ROADMAP.md` ("The iOS order") |
| Requirements and acceptance list | `docs/AuraTrack7/ios-requirements.md` |
| PWA feature to milestone map; platform extras | `docs/AuraTrack7/parity.md`, `extras.md` |
| Screen terms (one per meaning, en-GB base) | `docs/AuraTrack7/glossary.md` |
| Decisions (D-1 onwards) | `docs/AuraTrack7/decisions/` |
| Apple entitlement request drafts | `docs/AuraTrack7/apple-requests.md` |
| What we protect and from whom | `docs/AuraTrack7/threat-model.md` |
| Licence, names, contributing, security reports | `LICENSE`, `COPYING-EXCEPTION`, `TRADEMARKS.md`, `CONTRIBUTING.md`, `SECURITY.md` |

## The web repository is retired (2027-01-01)

The web repository and the PWA are retired: nothing is changed there and no fix waits on it. This
app has superseded it. `AuraTrack7-Shared/` and its sync script were removed on 2027-01-01; the
app owns its texts: `Packages/AuraKit/Sources/AuraKit/Resources/Labels.xcstrings` and
`Reports.xcstrings` (9 languages) and `AuraTrack7/Localizable.xcstrings`. `docs/plan/`,
`docs/decisions/locked-start.md` and `docs/brand/` are this repository's own documents now. A
retired term anywhere the app shows text is fixed here, at once.

The PWA is a reference, not a limit (2026-12-28): build the best app possible and use what the platform
does better than a web app. The web repository may still be read for inspiration (the clinical rules
and what the data means, in `AuraTrack7-PWA/` and its `packages/`), never changed.

## Working rules (binding)

- **Milestone by milestone.** The user approves a milestone's plan before it starts. The user commits.
- **Medical data integrity first.** Never lose or silently change a record.
- **No compatibility before 7.0.8; forward compatibility always** (D-18). Old shapes are not read or guessed at, and superseded items are removed, not kept: ILAE 2025 is the only classification (no ILAE 2017, no plain-language type), there is no 6.1 importer, and every record has one shape (no field may be missing because old records lacked it). Every record carries `dataVersion` (2). A record of an unknown type, or with a value this version doesn't know, is kept, synced, backed up and counted on Home; never dropped. A record without `dataVersion` is from before 7.0.8: **the native app does not take such data in** (a file or backup holding it is refused with a clear message before anything is written), and **the native app never deletes records on load** (D-24; the PWA's deletion at load stays as D-18 says). Nothing is ever hidden without a notice. A CSV value the import can't read is listed as a problem, never dropped.
- **Codes, not English text, in stored data.** Labels come from the app's own catalogues (`Labels.xcstrings`, `Reports.xcstrings` in AuraKit), in 9 languages: en, nb, nn, da, sv, fi, de, fr, es.
- **Clinical rules are settled.** Don't change them without asking:
  - emergency plan: alert 5 min (counted from Start, aura included), cluster 3 inside one 8-minute window (D-19), both settings
  - 12-minute auto-stop
  - no extra buttons on the recording screen, except Video (D-27, 2026-12-28)
  - Automatic Recording on the Watch (opt-in, off by default, never called detection on screen, D-30) starts a recording counted from the estimated onset
- **UI:** only SwiftUI's own components plus the small `AuraKit` package for what the platform lacks. The PWA's features are a starting point, not a ceiling; its look is not copied. Follow Apple's design guidelines and the system's own controls as far as possible: a button that is not a plain rectangle is still a system `Button` with a system style and border shape (for example `.borderedProminent` with `.buttonBorderShape(.circle)`), not a hand-drawn shape.
  - Nothing may overlap, clip or leave the screen on any device in the matrix; the layout audits enforce this.
- **Tests:** a feature isn't done until its unit, UI, audit and end-to-end tests pass, with the shared test vectors passing once they exist.
- **Wording:** careful and neutral, never tone-deaf about seizures. Never "detects", "predicts", "prevents" or "life-saving" in listings.
- **No third-party scripts, analytics, crash SDKs or ads.** Native apps ship only platform libraries (AndroidX on Android; Firebase Messaging only in the Play build).
- **No records on any hosted server.** The only hosted part is the push relay: opt-in at Care Circle setup, it passes on sealed alerts it cannot read and keeps nothing.
- **Health data:** read from HealthKit and Health Connect only; never write, except the Watch's workout session (D-28).
- **Platform-only features** state what they need and what happens without it (`docs/AuraTrack7/extras.md`, D-20); safety never depends on one.
- **Dates:** never use `toISOString()` for a calendar day; use the local-date helpers.
- **Licence headers:** every new source file starts with `// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception` (in `Package.swift`, after the tools-version line).
- **Logging (D-24):** record content may be logged in debug builds only, with fake data; a release build logs none. Never use real medical data. There is no home hub (D-26); the relay sees sealed data only. Bonjour service names are random or generic, never a name. Native apps never read or delete data from before 7.0.8.
- **CI (D-24):** GitHub Actions stay (`.github/workflows/apple.yml`, pull requests and by hand, no secrets); every action is pinned by full commit hash with the version in a comment.
- **Versions always have three parts** (`7.0.8`, never `7.2` or `7.0`). This app is 7.0.x, continuing the PWA's numbering (D-22).

## The project (facts)

- `AuraTrack7.xcodeproj`, shared scheme `AuraTrack7`. Targets:
  - `AuraTrack7`: iPhone/iPad app, `eu.greymatter.auratrack7`
  - `AuraTrack7Watch`: Apple Watch app, `eu.greymatter.auratrack7.watchkitapp`, embedded in the app
  - `AuraTrack7Tests`: Swift Testing unit tests
  - `AuraTrack7UITests`: XCUITest, includes `performAccessibilityAudit()`
- `Packages/AuraKit`: local Swift package, the UI both apps share (tokens, components, screens). The kitchen-sink screen was removed in N8; the audits run on the real screens.
  `Packages/AuraVectors` holds the test vectors. `AuraModel`, `AuraRules`, `AuraCrypto`, `AuraStore`, `AuraReports`
  exist as skeletons (N3); `AuraSync` (N16) and `AuraDetect` (N18) come later, as do the notification service and
  push provider extensions and the app group `group.eu.greymatter.auratrack7`. `AuraTrack7Widgets` is a placeholder widget.
  `scripts/audit-matrix.sh` runs the layout audit on every installed screen size.
- The source folders are synchronized with the project: a new `.swift` file in them is picked up
  without editing `project.pbxproj`. Do not edit `project.pbxproj` by hand; change build settings
  in Xcode. (It was first generated by a script, so Xcode may rewrite it slightly on first save.)
- Swift 6 language mode, strict concurrency complete, warnings are errors. Minimum iOS 26,
  watchOS 26. Versions always have three parts. SwiftUI, Observation, SwiftData, CryptoKit and
  other Apple frameworks only: **no third-party code in the shipped app**.
- UI: only SwiftUI components plus `AuraKit`. Text must pass the accessibility audit (contrast
  4.5:1, hit areas 44 pt); do not use `.secondary` for text that matters (the audit failed on it).
- Stored data uses codes, not English text; labels come from the shared i18n package.
- HealthKit: read only, never write, except the Watch's workout session (D-28: no workout saved).

## Build, test, lint (from the repository root)

`xcode-select` may still point at the Command Line Tools, so use the Xcode toolchain:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project AuraTrack7.xcodeproj -scheme AuraTrack7 \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
xcodebuild test -project AuraTrack7.xcodeproj -scheme AuraTrack7Watch \
  -destination 'platform=watchOS Simulator,name=<an installed watch>' \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-format lint --recursive --strict .
```

**Signed to run locally, never `CODE_SIGNING_ALLOWED=NO`** (2027-01-01). `CODE_SIGN_IDENTITY=-`
needs no certificate, Apple account or team (CI uses it too) and embeds each target's entitlements
(application identifier, app group, HealthKit) as the simulator expects. `CODE_SIGNING_ALLOWED=NO`
leaves them out, so tests ran against an app unlike the real one: the Watch simulator's Shortcuts
service refused the widget extension and WidgetKit stopped it ("Can't create CHSIntentReference
from WatchOpenAndStartIntent"), and the app group and Keychain were not what the app has.

Use a simulator that exists (`xcrun simctl list devices available`). Put build output (derived
data, logs) outside the repository.

## Git

- **The user commits.** Commit or push only when asked. Never switch branches while Xcode has the
  project open.
- New branch from `main`, commit, push, pull request, merge. The user uses GitHub Desktop; this
  Mac's shell may not be signed in to GitHub.
- Never commit Xcode user state (`xcuserdata/`, `*.xcuserstate`, `.DS_Store`) or real medical data.
- **At the end of every session, update `docs/AuraTrack7/STATUS.md`.** The roadmap changes only with
  the user's approval, logged at its bottom.

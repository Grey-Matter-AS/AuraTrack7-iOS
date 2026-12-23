# AuraTrack7 Apple: instructions for Claude (Xcode sessions)

You are working in `AuraTrack7-Apple`, the Xcode project of AuraTrack7: a privacy-first
seizure-tracking app (iPhone, iPad, Apple Watch) for people with epilepsy and their carers.
The repository root is one level up (`..`). Everything about the product, the rules and the plan
lives there, not here. Read it first; this file only says where things are and what is next.

@../CLAUDE.md

## 1. Start of every session (do this before anything else)

1. Run `git branch --show-current` and `git status --short`. Say which branch you are on.
2. Read `../docs/AuraTrack7/STATUS.md`: the live state, "Next step", open questions, session log.
   **It is the source of truth; the snapshot in section 3 below may be older.**
3. Read `../docs/AuraTrack7/ROADMAP.md` (Part A is binding; Part C lists every milestone) and the
   current milestone's file (`../docs/AuraTrack7/N0.md` today).
4. Only then look at code. Tell the user in two or three lines what the state is and what you
   propose to do. The user approves a milestone's plan before it starts.

## 2. Where to find what

All paths are from the repository root (`..` from this folder).

| Question | Look in |
|---|---|
| Live state, next step, open questions | `docs/AuraTrack7/STATUS.md` |
| The whole plan: platforms, tools, milestones N0-N30, parity map, extras | `docs/AuraTrack7/ROADMAP.md` |
| Current milestone's slices (accounts, ids, Mac checks, CI) | `docs/AuraTrack7/N0.md` |
| Which PWA feature maps to which native milestone (F-IDs) | `docs/AuraTrack7/parity.md` |
| Platform-only features, what each needs and its fallback (X-IDs) | `docs/AuraTrack7/extras.md` |
| Why something was decided (D-1 to D-20, one note each) | `docs/AuraTrack7/decisions/` |
| The PWA, the reference implementation (behaviour, wording, reports) | `AuraTrack7-PWA/`, `docs/plan/` (its STATUS is `docs/plan/STATUS.md`) |
| Data model, rules, crypto, merge, CSV (TypeScript reference; becomes the spec in N2) | `AuraTrack7-Shared/packages/{model,store,sync,i18n,reports}/src` |
| Design tokens (colours, accents) | `AuraTrack7-Shared/packages/ui/src/tokens.css` |
| Translations (9 languages: en nb nn da sv fi de fr es) | `AuraTrack7-Shared/packages/i18n` |
| Report layouts the PDFs must match | `docs/plan/report-inventory.md`, `docs/plan/reports-6.1/` |
| Locked-start (dropbox) design for the lock screen | `docs/decisions/locked-start.md` |
| Logo | `docs/brand/logo-mark.png` (has transparency: not usable as an App Store icon as is) |
| CI | `.github/workflows/` (`ci.yml` today; `apple.yml` is still to be written, N0 slice 7) |

The roadmap's **Part A is binding**; the rules in `../CLAUDE.md` are binding. If a request
conflicts with either, say so and ask. Clinical rules (5-minute alert, cluster 3 in 8 minutes,
12-minute auto-stop, no extra buttons on the recording screen) are settled: never change them
without asking. Never use the words "detects", "predicts", "prevents", "life-saving" in
user-facing text.

## 3. Where the project stands (snapshot 2026-12-24)

- **Direction:** iOS first (D-21). Android is deferred until after the App Store release. The
  acceptance list is `../docs/AuraTrack7/ios-requirements.md` (decisions answered in its section 23; full list awaiting review).
- **Milestone:** N0, Apple part. Order after it (ROADMAP "The iOS order"): N1, then N2 and N3 side
  by side, N4-N8, N10-N17, then N9 (Watch), N18-N24.
- **Done on the Mac:** Xcode 27.2 and Swift 6.4.2 installed; the Apple project exists (this
  folder), merged to `main`. It is the real project, not a throwaway hello app (the roadmap
  change log says so, 2026-12-15). It builds, its unit test and its UI test (with
  `performAccessibilityAudit()`) pass on the iPhone 17 simulator, the Watch app builds, and
  `swift-format lint --strict` is clean.
- **What the app does today:** it shows the title "AuraTrack7" and a subtitle. Nothing else. No
  data, no recording, no buttons. Home and the recording screen arrive in N6.
- **Apple accounts:** the organisation enrolment is reported done (Grey-Matter AS). Bundle ids,
  the app record in App Store Connect and the API key are not made yet. Entitlement requests
  (Critical Alerts, Local Push Connectivity) and the App Review question are not sent.
- **Machines:** this Mac does the Apple work and, with Node 24 and pnpm, the shared TypeScript
  and spec work. WSL is optional while Android is deferred.

## 4. What needs to be done next

**Yours (the user), needed before anything runs on a device:**
- The team is set in Xcode (in the working copy; commit it). Plug in the iPhone, pair the Watch and
  enable Developer Mode, so the team has devices to make a provisioning profile from.
- Run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer` (the command-line tools
  still point at the Command Line Tools folder).
- Provide an app icon source without transparency (App Store refuses an alpha channel).
- Slice 1 steps still open: register the bundle ids and the app group (1.4), App Store Connect
  API key (1.5, never send it to Claude), and send the entitlement requests (1.6), drafted in
  `docs/AuraTrack7/apple-requests.md`.
- Node 24 and pnpm on the Mac (`pnpm install && pnpm test`) so the TypeScript reference runs here.

**Claude on the Mac (in order; ask the user before starting each):**
1. Untrack the Xcode user-state files that are still in git (`.DS_Store`,
   `*.xcuserstate`, `xcuserdata/**/xcschememanagement.plist`; they are already in `.gitignore`):
   `git rm --cached` on a small branch.
2. N0 slice 6a finish: run the app on the user's iPhone and Apple Watch (needs the team).
3. N0 slice 7: write `.github/workflows/apple.yml` (macOS runner, Xcode, build for simulator, unit
   and UI tests on an iPhone simulator, Watch build, `swift-format lint`; no signing, no secrets,
   `permissions: contents: read`, actions pinned). Paths filter: `AuraTrack7-Apple/**`.
4. The repository split (D-23), once the current work is committed.
5. Check every ⚠ row in `docs/AuraTrack7/extras.md` against Apple's current documentation (D-20).
6. Then wait for the user to approve the next milestone's plan (N1, then N3 for the Apple side).

## 5. Decisions and open points (also in STATUS.md)

- D-22: household sync and Watch app are in the first release; minimum iOS, iPadOS and watchOS 26
  (iPhone 15 and newer must be supported); version 7.0.x; alert fallbacks accepted.
- D-23: this app is to move to its own repository `AuraTrack7-i` with **copied** shared files
  (never edit the copies). Not done yet; until then everything below is as written.
- Only the 27.2 simulator runtimes are installed; the iOS/watchOS 26 runtimes are needed for the
  oldest-OS audit.

## 6. The project (facts)

- `AuraTrack7.xcodeproj`, shared scheme `AuraTrack7`. Targets:
  - `AuraTrack7`: iPhone/iPad app, `eu.greymatter.auratrack7`
  - `AuraTrack7Watch`: Apple Watch app, `eu.greymatter.auratrack7.watchkitapp`, embedded in the app
  - `AuraTrack7Tests`: Swift Testing unit tests
  - `AuraTrack7UITests`: XCUITest, includes `performAccessibilityAudit()`
- `Packages/AuraKit`: local Swift package, the UI both apps share. N3 adds `AuraModel`, `AuraRules`,
  `AuraCrypto`, `AuraStore`, `AuraSync`, `AuraReports`, `AuraDetect`, plus extensions (widgets,
  notification service, push provider) and the app group `group.eu.greymatter.auratrack7`.
- The source folders are synchronized with the project: a new `.swift` file in them is picked up
  without editing `project.pbxproj`. Do not edit `project.pbxproj` by hand; change build settings
  in Xcode. (It was first generated by a script, so Xcode may rewrite it slightly on first save.)
- Swift 6 language mode, strict concurrency complete, warnings are errors. Minimum iOS 26,
  watchOS 26. Versions always have three parts. SwiftUI, Observation, SwiftData, CryptoKit and
  other Apple frameworks only: **no third-party code in the shipped app**.
- UI: only SwiftUI components plus `AuraKit`. Text must pass the accessibility audit (contrast
  4.5:1, hit areas 44 pt); do not use `.secondary` for text that matters (the audit failed on it).
- Stored data uses codes, not English text; labels come from the shared i18n package.
- HealthKit: read only, never write.

## 7. Build, test, lint (run from this folder)

`xcode-select` may still point at the Command Line Tools, so use the Xcode toolchain:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project AuraTrack7.xcodeproj -scheme AuraTrack7 \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project AuraTrack7.xcodeproj -scheme AuraTrack7Watch \
  -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO
$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-format lint --recursive --strict .
```

Use a simulator that exists (`xcrun simctl list devices available`). Put build output (derived
data, logs) outside the repository.

## 8. Working rules for sessions here

- **The user commits.** Commit or push only when asked. Work on the branch that is checked out
  unless told otherwise. Never switch branches while Xcode has the project open: the project
  lives only on branches that contain it, and switching away makes Xcode report that
  `project.pbxproj` is missing. If the user reports that error, check the branch first.
- Normal flow: new branch from `main` → build → commit → push → pull request on GitHub →
  merge → `main`. The user uses GitHub Desktop. This Mac may not be signed in to GitHub for the
  shell: if `git push` fails asking for a username, tell the user to push from GitHub Desktop.
- Never commit Xcode user state: `xcuserdata/`, `*.xcuserstate`, `.DS_Store`.
- A feature is not done until its unit, UI and audit tests pass (and, for native features, the
  shared test vectors once they exist). Medical data integrity comes first: never lose or silently
  change a record.
- **At the end of every session, update `../docs/AuraTrack7/STATUS.md`**: what was done, decisions,
  open questions, next step, and "Mac" as the machine. Update this file's section 3 and 4 when
  they stop being true. Record any change to the plan in the change log at the bottom of
  `ROADMAP.md` (only with the user's approval).

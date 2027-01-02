# Contributing to AuraTrack7 for Apple

Thank you for helping. AuraTrack7 is a seizure-tracking app for people with
epilepsy and their carers, so a few rules are stricter than in most projects.
Please read them before you start.

## Before you start
- Open an issue first for anything bigger than a small fix, so we can agree on it.
- The plan is in `docs/AuraTrack7/` (`STATUS.md` says where we are). Work is done
  milestone by milestone; a feature that is not in the current milestone may
  have to wait.
- By taking part you agree to the `CODE_OF_CONDUCT.md`.
- **Security problems:** do not open a public issue. See `SECURITY.md`.

## Licence and sign-off (DCO)
The code is GPL-3.0-or-later with the additional permission in
`COPYING-EXCEPTION`. Every contribution is accepted under that licence.

Sign off each commit to say you have the right to submit it, under the
[Developer Certificate of Origin](https://developercertificate.org/):

```bash
git commit -s -m "Your message"
```

This adds a `Signed-off-by:` line with your name and email. Pull requests with
unsigned commits cannot be merged. New source files start with the line
`// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception`.

## Rules that matter most
- **Never lose or silently change a record.** Medical data integrity comes first.
- **No third-party code in the shipped app**: no packages, SDKs, analytics, crash
  reporting or ads. Apple's own frameworks and the local `AuraKit` package only.
- **No records on any server.** Data stays on the Care Circle's devices.
- **Codes, not English text, in stored data.** Labels come from the shared
  translations (9 languages).
- **Careful, neutral wording** about seizures. Never "detects", "predicts",
  "prevents" or "life-saving".
- **Clinical rules are settled** (the emergency plan, the 12-minute stop, no extra
  buttons on the recording screen). Do not change them in a pull request; open an
  issue.
- **UI** uses SwiftUI's own components. Text must pass the accessibility audit
  (contrast 4.5:1, hit areas 44 pt); nothing may overlap or clip.
- Swift 6 language mode, strict concurrency, warnings are errors.

## Logging
Record content (times, names, notes, medicines) may be logged in **debug builds
only**, and only with made-up data. A release build must log none of it. Use
private logging for anything that could hold content, and never real medical data
(see "Real data" below).

## Build and test
You need Xcode 27 and a simulator runtime (iOS 27).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project AuraTrack7.xcodeproj -scheme AuraTrack7 \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
xcodebuild build -project AuraTrack7.xcodeproj -scheme AuraTrack7Watch \
  -destination 'generic/platform=watchOS Simulator' CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift-format lint --recursive --strict .
```

A change is done when its unit, UI and audit tests pass and the lint is clean.
Do not edit `AuraTrack7.xcodeproj/project.pbxproj` by hand; change build settings
in Xcode.

## Files you must not edit here
`AuraTrack7-Shared/`, `docs/plan/`, `docs/decisions/locked-start.md` and
`docs/brand/` are copies from another repository (see `SHARED_SOURCE`). Open an
issue instead.

## Names and logo
Forks must use their own name and icon. See `TRADEMARKS.md`.

## Real data
Never put real medical data, real names or real contact details in an issue, a
pull request, a test or a screenshot.

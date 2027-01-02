# AuraTrack7 for Apple

The iPhone, iPad and Apple Watch app of AuraTrack7: a privacy-first app for people
with epilepsy and their carers. It records and times seizures, reminds of the
emergency plan, logs medicines, and shares alerts within a Care Circle. Records stay
on the Care Circle's own devices; there are no ads, no analytics and no third-party
code in the app.

**Status: in development, no release yet.** Today the repository holds the Apple
project skeleton. `docs/AuraTrack7/STATUS.md` says where we are and what comes next.

AuraTrack7 is a record-keeping and reminder tool. It is not a replacement for
emergency services or medical care.

## Build and test
You need Xcode 27 and an iOS 27 simulator runtime. Open `AuraTrack7.xcodeproj`, or
from the repository root:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project AuraTrack7.xcodeproj -scheme AuraTrack7 \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
```

The minimum OS is iOS, iPadOS and watchOS 26.

## The plan
Everything is in `docs/AuraTrack7/`: `ROADMAP.md` (the plan; Part A is binding),
`STATUS.md` (live state), `ios-requirements.md` (what the app must do) and
`decisions/`. `threat-model.md` says what we protect and how.

## Licence
GPL-3.0-or-later with an additional permission for app-store distribution: see
`LICENSE` and `COPYING-EXCEPTION`. The names AuraTrack and AuraTrack7 and the logo
are not covered by the licence: see `TRADEMARKS.md`.

## Contributing and security
- `CONTRIBUTING.md`: how to contribute (commits are signed off, DCO).
- `CODE_OF_CONDUCT.md`: Contributor Covenant 2.1.
- `SECURITY.md`: how to report a security problem. Please do not use public issues.

## Parts that are copies
`AuraTrack7-Shared/`, `docs/plan/`, `docs/decisions/locked-start.md` and
`docs/brand/` are copied from the web repository of AuraTrack7 (see
`SHARED_SOURCE`). Do not edit them here.

Publisher: Grey-Matter AS, Norway. Contact: `post@grey-matter.eu`.

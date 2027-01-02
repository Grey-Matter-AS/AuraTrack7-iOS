# N1 sign-off: governance and rules (Apple part)

**Built 2026-12-26 (Mac). Waiting for your read-through and commit.** Plan: `N1.md`.
Your answers of 2026-12-26: SPDX headers on the existing files now; security
acknowledgement within 7 days; write the CI workflow; no lawyer review.

| Slice | Item | File | State |
|---|---|---|---|
| 1 | Licence exception (GPLv3 §7) | `COPYING-EXCEPTION` | written, to be read by you |
| 1 | SPDX header on every Swift file (7 files) | `// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception`; in `Package.swift` it follows the tools-version line | done; build and both tests pass |
| 2 | Name policy | `TRADEMARKS.md` | written, to be read by you |
| 3 | Contributing (DCO) | `CONTRIBUTING.md` | written, to be read by you |
| 3 | Code of conduct | `CODE_OF_CONDUCT.md` | Contributor Covenant 2.1 as published, contact `post@grey-matter.eu` |
| 4 | Security policy | `SECURITY.md` | written; 7-day acknowledgement; **yours:** switch on private vulnerability reporting in GitHub |
| 5 | Threat model v1 | `threat-model.md` | written; 28 threats, 7 residual risks, 8 open questions for you |
| 6 | README | `README.md` | rewritten |
| 6 | CLAUDE.md check | `CLAUDE.md` | updated after your D-24 answers (see below) |
| 5 | Your answers to the threat-model questions | `decisions/D-24-threat-model-answers.md`, `ROADMAP.md`, `threat-model.md` v1.1 | recorded 2026-12-26 |
| 7 | CI actions pinned by commit hash | `apple.yml` (`actions/checkout` at `3d3c42e5…`, v7.0.1) | done |
| 7 | CI skeleton | `.github/workflows/apple.yml` | written; **not run** (see below) |
| 8 | This file, STATUS.md | | done |

## What was and was not checked
- **Checked:** `BuildProject` succeeds and both tests pass (the unit test and the UI test with `performAccessibilityAudit`), after the SPDX headers were added.
- **Checked later the same day:** `swift-format lint --strict` over the whole repository passes (run during N2, after the headers were added).
- **Not checked:** The YAML syntax and the simulator-picking command of `apple.yml` were not run. The workflow has never run on GitHub: its first run is the real test, and it may need a fix (the runner's Xcode must support the iOS 27 SDK).

## CLAUDE.md: changed after your D-24 answers
- Intro: PWA deprecated, relay in its own repository, Android skipped for now.
- "Where to find what": the threat model and the licence, names, contributing and security files.
- D-18 rule: the native app refuses data older than 7.0.8 and never deletes on load.
- New rules: SPDX header on new source files; logging, hub, Bonjour and CI-pinning rules (D-24).

## Open after D-24 (see the decision note)
- Whether the hub is still needed with no PWA and no Android.
- What N11/N15/N16/N27 lines about the PWA and mixed Care Circles become; `parity.md`, `extras.md` and `ios-requirements.md` still mention the PWA and Android and have not been edited.
- A technical guard for debug-only logging (proposed, N5).

## Yours to do
- Read the licence exception, name policy, contributing guide, security policy and threat model (section 5 residual risks, section 6 questions).
- GitHub: private vulnerability reporting on; Actions spending limit $0.
- Push, then look at the first run of `apple.yml` (Actions tab, "Run workflow", or open a pull request).
- Commit (`git commit -s` is only for outside contributors; your own commits need no sign-off unless you want it).

## Done when (ROADMAP N1, Apple part)
You have approved the rules text, and the CI skeleton is green (or postponed in writing).

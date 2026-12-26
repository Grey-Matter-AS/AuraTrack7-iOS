# N4 sign-off: model, codes, rules

**Built 2026-12-26 (Mac).** Plan and scope: `N4.md`.

## What was checked (all run today)
| Check | Result |
|---|---|
| `swift test` in AuraRules: emergency (19), length (15), cluster (23), ILAE (16), dates (9), regimen (17), doses (21), recording (40) vector cases, plus 4 property tests | pass |
| `swift test` in AuraModel: codes (12 vector cases, including 325 labels x 9 languages) and 2 more | pass |
| `swift test` in AuraVectors (lint) | pass |
| A deliberate bug (alert at `>` instead of `>=`) made the vector tests fail; reverted | the tests do detect it |
| Line coverage of the rules sources | 94% to 100% per file (lowest: local dates, regimen rules). Branch coverage is not reported by this toolchain, so "close to 100%" is not shown |
| `swift-format lint --strict`, Xcode build of the app | clean, builds |

## Found on the way
- The catalogue has 340 strings, 325 codes plus the 15 ILAE generalized kinds. The kinds are answers, not labelled codes, so they are kept apart (`Catalogue.ilaeGeneralizedKinds`).
- Dose vectors name the regimen in force at each slot; a medication's slot times are the union of its current and past times, so a time that was dropped by a change is still scheduled before the change.

## For you
1. **Read and commit.** `Packages/AuraModel/.../Resources/catalogue.json` is a symbolic link to `docs/spec/catalogue.json`: check that it is committed as a link.
2. **Add the packages in Xcode** (File, Add Package Dependencies, Add Local: AuraModel, AuraRules) when N5/N6 link them to the app. Not linked yet.
3. The cases are as you approved them; none were changed.

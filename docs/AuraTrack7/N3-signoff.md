# N3 sign-off: project skeletons and design system

**Built 2026-12-26 (Mac). Waiting for your read-through and commit.** Plan and scope: `N3.md`.

## What was checked (all run today)
| Check | Result |
|---|---|
| `xcodebuild test`, iPhone 17: 5 tests (brand, tokens, title audit, kitchen-sink audit at 5 text sizes x light/dark, landscape, 2 self-tests) | pass |
| Default audit after the move to the system glass styles and the slate-blue accent | **not confirmed.** The last runs stopped (the Mac slept or was interrupted). Before the banner was darkened the audit reported only the banner text; after it, the run was not seen to finish. Run `scripts/audit-matrix.sh` again before relying on it |
| Audit matrix, run with `--all` before the accent picker was removed and the button styles were finished: iPhone 17e, 17, Air, 18 Pro Max, iPad mini, iPad Air 11", iPad Pro 13" | all 7 passed; **not rerun after the last changes**; the default run is now iPhone 18 Pro and 17e |
| Self-test: the audit reports overlapping text and an 18-point button on the two deliberately broken screens | pass |
| Watch app build | pass |
| `swift test` in AuraVectors (4 tests), AuraModel, AuraCrypto, AuraRules, AuraStore, AuraReports (1 each) | pass |
| `swift-format lint --strict` over the repository | clean |

## What the audit found, and what was changed (not loosened)
- **Accent colours were dropped** at your request (2026-12-26). Before that, the audit had shown the web app's dark accent text failing 4.5:1 for red and purple.
- **Native glass look, one calm accent (2026-12-26, at your request):** the app has one tint, the `AccentColor` asset: slate blue, light `#4A6A8A`, dark `#55799D` (also in the widget; the Watch has the dark value). Buttons are the system's own: Save is `.glassProminent`, round buttons are a `Button` with `.glassProminent` and the circle border shape. No per-button colours (Start is system red), phase dots use system colours, the emergency banner is the system red mixed 30% with black (white text on the plain system red was under 4.5:1). `AuraPalette`, `AuraAdaptive` and `AuraRGB` (hand-made colours and contrast maths) are deleted.
- **One audit exemption:** the platform's contrast check reports the Save label (white on the translucent glass) as low contrast, although by eye it reads clearly in light and dark. The audit skips that one issue, for the element named "Save" only (`AuraLayoutAuditTests.audit`), on your word that it looks fine. Every other issue still fails the test.
- **Round buttons on a dark screen (superseded by the line above):** the audit failed the hand-drawn circle against the black screen. They are now the system's `Button` (`.borderedProminent`, circle border shape) with a bright tint and black symbol on dark, dark tint and white symbol on light (`AuraPalette.round*`, unit-tested). `.glassProminent` was tried and failed the contrast audit in light mode.
- **Menu picker** was 31 points high; it went away with the accent picker. The caption under a round button is separate text, so VoiceOver reads the title twice (button, then caption).
- **A layout that switches by width** (`ViewThatFits`) made the Dynamic Type audit report "partially unsupported"; the row now switches on the text size.
- **Placeholder text** in a text field is the system grey; it did not trigger a failure after the other fixes, but note it for N6 (use visible labels).

## What the audit does not cover
- Overlap of an element lying wholly inside another; vertical position (scroll content runs off the bottom by design); a switch and its own label.
- Apple Watch screens, Split View, the pseudo-language, iOS 26, screenshot baselines.

## For you
1. **Read and commit.** The change set includes edits Xcode made to `project.pbxproj` when it added the widget extension target.
2. **Bundle id:** the widget extension is `eu.greymatter.auratrack7.AuraTrack7Widgets` (check Signing and Capabilities); automatic signing registers it with your team on your first device build. If a device build complains, that is the cause.
3. **Add the new packages in Xcode** when N4 starts (File, Add Package Dependencies, Add Local, then the app target).
4. **Decide later:** the Notification Service Extension, push provider and App Intents targets come with N6, N17 and N10; the app group with the first widget that reads data.

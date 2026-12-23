# D-21: iOS first; Android deferred

**Decided:** 2026-12-24, by you ("we are going full force into the iOS app"). Part of `../ROADMAP.md`. Replaces D-15.

## Decision
All native work goes into iPhone, iPad and Apple Watch until the first App Store release (N24). Android, Wear OS, F-Droid and the Google accounts are deferred to Phase A, not cancelled. Milestones close on Apple alone. The specification and test vectors (N2) are still written, and any change to shared data or rules goes into them.

## What stays
Every settled rule (clinical rules, privacy, D-18 to D-20), the folder layout of D-3 for everything except the iOS app (which moves out, D-23), the Android design in the roadmap, and the PWA as reference and as the Android users' app.

## Costs to know
Families with Android phones have only the PWA until Phase A. Decisions made while only iOS exists may not fit Android; the specification is the guard, and Phase A may change it, with vectors updated on both sides.

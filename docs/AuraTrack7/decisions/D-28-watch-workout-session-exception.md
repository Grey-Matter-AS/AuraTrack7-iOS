# D-28: A workout session on the Apple Watch, the one exception to "never write to Health"

**Decided:** 2026-12-29, by you, when N9 (the rest) started. Changes a binding rule ("HealthKit: read
only, never write", ROADMAP A3, CLAUDE.md). Your workout-session question to Apple (sent 2026-12-26) is
still open; if App Review refuses, this decision is reopened.

## What
- During a **recording on the Watch**, and while **detection monitoring** runs (hidden until regulatory
  approval), the Watch app runs a **workout session** (`HKWorkoutSession`, activity `other`, indoor).
  Only a workout session gives heart rate several times a minute and keeps the app running in the
  background all night.
- Apple requires permission to **share workouts** to start a session. The app asks for it (and to read
  heart rate) the first time a session is needed, with a text that says why.
- **What reaches Health:** while a session runs, watchOS itself saves energy samples (active and basal
  energy). The app saves **no workout** (no workout builder) and writes nothing else. Nothing medical is
  ever written to Health: no seizure, no heart-rate sample of ours, no medication.
- Heart rate is **read** (an anchored query on the Watch) and kept on the seizure, never written back.

## Without it
If the person declines the workout permission, recordings work as before; the seizure has no heart
rate and monitoring cannot start (it says so). Safety never depends on it (D-20).

## The rule now reads
"HealthKit: read only, never write, **except the workout session on the Watch (D-28)**."

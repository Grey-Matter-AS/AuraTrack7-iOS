# D-30: Automatic Recording switched on, opt-in, never called detection

**Decided:** 2026-12-31, by you ("switch it on, but dont call it detection.. say something more
legally acceptable"; then, asked: in the App Store build too, behind an opt-in setting with a notice;
the name "Automatic Recording").

- The Watch's movement-and-heart-rate feature (`docs/spec/detection.md`, built in N9, the rest) is in
  **every build**, including the App Store build. It replaces A6's "hidden in released apps until
  regulatory approval" and spec rule 11's debug-only flag; `scripts/check-detection-flag.sh` is removed.
- **Off by default.** The wearer turns it on under Start on the Watch. The first time, a notice says
  what it does, that it is **not a medical device**, that it can miss seizures and can start a
  recording when there is none, and that it does not replace supervision or the emergency plan; then
  Turn On or Not Now.
- **On screen it is "Automatic Recording"**: "Starts a recording when strong, rhythmic movement is
  noticed." The countdown reads "Strong, rhythmic movement noticed. A recording starts in…" with I'm OK.
  Never "detects", "predicts", "prevents" or "seizure detection" on screen or in listings. Stored codes
  (`detected`, `detectionEvent`, `detector`) are codes, not screen text, and stay as they are.
- **Raised when deciding, for your record:** a name does not by itself settle the medical-device
  question; under the EU MDR the intended purpose comes from the labelling and also from what the
  feature does. Synthetic traces are its only test so far. Your regulatory adviser should confirm the
  wording and classification (D-8) before the App Store release.

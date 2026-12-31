# Detection: generalised tonic-clonic seizures on the Apple Watch

**Draft, 2026-12-29; switched on 2026-12-31 (D-30).** N9, the rest. On screen it is **Automatic Recording**,
opt-in and off by default; "detection" stays an internal word only. Replay bench on synthetic traces in `AuraDetect`'s tests. Synthetic traces show
that the rules behave as written; they are **not clinical validation**. **From part 0 (D-32):** offered only on a
watch whose wearer is the person monitored (`sharing.md` rules 13–14).

## Monitoring
1. The wearer starts and stops monitoring. While it runs, the Watch runs a workout session (D-28) and reads
   movement (device motion, 50 per second) and heart rate.
2. Nothing is sent or stored while monitoring except a detection's outcome (rule 9).

## The detector (version 1, rule-based)
3. Movement is the magnitude of user acceleration in g. It is cut into **2-second windows every second**. Per
   window: `rms`, and `rhythm`: the highest normalised autocorrelation for lags of 1/8 to 1/2 second (2 to 8 Hz).
4. A window is **clonic-like** when `rms` ≥ 0.25 g and `rhythm` ≥ 0.5.
5. **Heart rate:** the baseline is the median of the samples in the 2 minutes before the first clonic-like
   window of a run. A rise is a sample at least 20 beats per minute above the baseline, within the run.
6. **A detection** when, in the last 15 seconds, at least 10 windows are clonic-like and there is a rise; with
   no heart rate at all (none in the last 2 minutes), at least 20 clonic-like windows in the last 25 seconds.
7. **Estimated onset:** the earliest window, at most 60 seconds before the run's first clonic-like window, from
   which `rms` stays at least 0.08 g up to the run (the stiffening before the jerking). It is **approximate**.
8. After a detection, nothing more for 5 minutes.

## After a detection
9. A **countdown on the wrist** (20 seconds, within the 15 to 30 of the plan), strong haptics, one large button
   **I'm OK**. Cancelled: a `detectionEvent` record with `outcome` `cancelled` (a false alarm, kept and counted).
   Not cancelled: a recording starts **from the estimated onset**, Start's source `detected` (approximate,
   `data-model.md`), carers are alerted (`relay.md`), and a `detectionEvent` with `outcome` `recorded` and the
   recording id is kept.
10. The 12-minute stop and the alert time count from the estimated onset, like any Start.
    The Start event of such a recording has an id beginning `detected:`, so every replay of its events marks
    Start's source `detected` the same way (`SeizureRecordMapper.detectedStartPrefix`).

## Opt-in (D-30)
11. Automatic Recording is in every build and **off by default**. The first time the wearer turns it on,
    a notice says what it does, that it is not a medical device, that it can miss seizures and can start
    a recording when there is none, and that it does not replace supervision or the emergency plan;
    Turn On or Not Now. Screen text never says "detect"; the countdown says "Strong, rhythmic movement
    noticed."

# Stories review of the whole app

**Approved 2026-12-30.** Scheduled after N12d and before TestFlight. Nothing run yet.

## Why
Tests so far prove that the code follows the spec, and much of the spec was ported from the PWA. Nobody checked
whether each feature works for real people in everyday and awkward moments. The check-in and the EEG diary showed
the gap (`N12d.md`).

## Method
For each area: write 5 to 10 stories (everyday, awkward, forgetful, stressed, a carer, a child, a VoiceOver user,
someone abroad, someone with no signal), walk through them on the simulator and on a device, note every point where
the app is slow, unclear, wrong or missing something, and compare with hospital forms or the best apps of the kind.
Clinical wording and content go to the clinical adviser. Each story that passes becomes a UI test; each that fails
becomes a fix or a plan item for your approval.

## Areas
1. Recording a seizure (iPhone, Lock Screen, Watch, Siri), the alerts and the emergency screen, cancelling.
2. Add Details and the seizure editor, Log a Past Seizure, the body place (and the 3D body question).
3. History, the timelines, the seizure detail.
4. Medications, doses, reminders, supply, box scan.
5. People, settings, permissions, the set-up wizard.
6. Wellbeing and the EEG diary (after N12d).
7. Emergency plan, travel card, trips.
8. Reports, questions for the doctor, export.
9. Backup, restore, automatic backup, CSV import, Clear All Data.
10. Care Circle sync, joining, alerts to the Care Circle.
11. Home and its cards; Help, About, What's New.
12. Accessibility throughout: VoiceOver, large text, Assistive Access.

## Output
`stories-review-findings.md`: one line per finding (area, story, what happened, severity, proposed fix), then a fix
plan for your approval. The UI tests run in batches with your permission, as now.

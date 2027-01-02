# N16d sign-off: one Care Circle page; every device belongs to someone (D-35)

**Stages 1 to 6 built 2027-01-02** (plan and stories in `N16d.md`, approved "for full onehot build"). Not
committed. **Stage 7 (the Family Setup watch) waits for your device tests** (`N16d-device-tests.md`): the
plan says their results decide what 7b builds, so nothing of 7b was built on guesses.

## What was built
- **Always a Care Circle** (rule 19b): the first launch makes a circle of this device alone, with no
  questions about sharing. A device alone in its circle can join another (its old circle's admin records
  are forgotten first); leaving a circle starts a new one of this device at once, keeping Belongs To and
  care.
- **Belongs To** (rule 15): a device is a patient's own device when it is in exactly one person's signed
  device list and that person has seizures; every other device is a Caregiver device. `recordedBy` is
  derived from it. Set in one place only: the Care Circle page.
- **The Care Circle page** (`AuraCareCircleView`): a summary; a section per person with seizures and per
  Caregiver with their devices (and each iPhone's paired watch); Shared devices; Belongs To Not Set;
  Syncing; Add (a person, a Caregiver, a device, or Join when alone); Alerts; Removed; Leave; How Syncing
  Works. A device's page holds Belongs To and this device's settings (Recording Mode, Read From Apple
  Health on an own device, First-Aid Card on the Lock Screen, widgets). A **Caregiver's page** holds their
  name and phone. **Removed:** the People screen, Who Uses This Device?, the wizard's Recorder step and
  "Myself / Someone I care for", the circle set-up screen, the person form's Main Caregiver and Emergency
  Contact, the settings `selfPatient`, `healthPersonId`, `carerName`, `carerPhone`, `carerIsContact`
  (replaced by the device setting `readsHealth`). Settings' top row opens the Care Circle page.
- **Health** (rule 19a): only the patient's own device reads Health, for its owner. A seizure's heart rate
  is **refused on receipt** unless it was stamped by the patient's own device (`SharingPolicy.refusal`);
  the refused record is listed and the sending device keeps it. Linked Caregivers see heart rate kept by
  the patient's own watch.
- **Watch** (rule 19): a watch belongs to its iPhone's owner. The context carries the owner and the
  people it records for, each with their own plan. A Caregiver's watch shows **Start for [name]** per
  person (and Start for Me); heart rate and Automatic Recording only on an own watch, for its owner.
  Who Wears This Watch? is removed.
- **Recorded Twice and Combine:** overlapping records of one person are marked Recorded Twice in History
  and on the seizure's page, with **Combine** (never automatic): both side by side, what is kept, then
  Combine. The kept record keeps the earlier Start, notes from both in order, quick notes from both; the
  other stays as a hidden tombstone with `combinedInto`, on every device.
- **Cluster rule** (rules.md cluster 6 and 7, D-19 clarified): overlapping records of one person count
  once; back-to-back seizures stay separate; counted per person, also in the warning at Start.
- **Emergency plan contacts:** at most 3, each a Caregiver chosen from the Care Circle (**Choose From Care
  Circle**) or a contact copied from Contacts. A Caregiver contact shows their current name and number;
  one who left the circle keeps the copy. Each contact says "In the Care Circle: alerted automatically." or
  "No app: no automatic alerts." The patient record's emergency contact fields are removed (D-18: one
  shape). Add a Caregiver has an optional phone.
- Docs: `care-circle.md` rules 15, 19, 19a, 19b, 19c, 22; `sharing.md` note; `rules.md` cluster rules 6
  and 7 and emergency plan contacts; `data-model.md` (patient, caregiver `phone`, `combinedInto`,
  heart rate); the glossary (Belongs To, Start for [name], Recorded Twice, Combine, "No app: no automatic
  alerts", all *proposed*); extras X-306 and X-307; ios-requirements X-307; threat model 1.3.

## Tests
- AuraSync 97 (new `BelongsToTests`: own device derived, who a device records for, the heart-rate
  refusal alone and in a sync between two devices, heart rate from the own device reaching a linked
  Caregiver, a circle of one joining another, a device with others not starting its own circle).
- AuraRules 101 (cluster vectors 024 to 030 and `RecordedTwiceTests`; settings vectors 048 and 049 for
  Caregiver contacts), AuraStore 155 (`SeizureCombineTests`), AuraModel 12, AuraCrypto 27, AuraReports 20,
  AuraVectors 4: all pass.
- App unit tests: all pass (new `AuraPlanContactTests`; Care Circle, people, watch sharing and watch link
  tests rewritten).
- iPhone and Watch builds pass; `swift-format lint --strict` clean on the whole repository.
- **Not run (your rule):** the UI tests and audits, updated for the new screens (Care Circle, people,
  plan and supply, layout audit, care, iPad audit, watch). They run in N19b.

## Found while testing (fixed)
- **A Caregiver without a phone got "iPhone" as their number.** The name tidy-up gives an empty name the
  device's name; phones now have their own, which keeps empty empty. Found by `AuraPlanContactTests`.
- A joined device counted as alone before its first sync; now it must have added itself.
- Tests that gave heart rate to seizures from Caregiver devices were refused by the new rule; they now
  say which device's record carries heart rate.

## Changes from the plan (yours to check)
- **No `role` field:** a device's role is derived from the signed device lists, so it can't disagree with
  them and needs no new record.
- **Combine keeps the record with heart rate** (else the earliest Start) and moves the earlier Start into
  it, so heart rate is never stamped again by a Caregiver device (which the refusal would reject).
- **A quick start on a Caregiver's watch with several people** (Action button, complication, Siri)
  starts at once with no person, and the iPhone fills in the one it records for: safety first (D-20). The
  in-app Start buttons name the person.
- Settings has a read-only **Recording** page pointing to the Care Circle page, where Recording Mode is
  changed.

## Open
- **Stage 7a, your device tests** (`N16d-device-tests.md`), then 7b, the Family Setup watch.
- The UI tests and audits of the new screens (N19b).
- Story tests: the stories' rules and model are covered by unit and rules tests (stories 1, 2, 9 and 11
  directly); each story's UI test runs with the UI tests in N19b.
- New screen strings are English until N20; the new vectors and glossary terms are `proposed`.
- **After N16d (your request):** the old word for the Care Circle is renamed everywhere in one mechanical
  step: types, files, tests, identifiers, stored codes, the sync format, vectors, spec and docs.

# D-35: One Care Circle page; every device belongs to someone; N18 dropped

**Decided:** 2027-01-01/02, by you, in the N18 discussion (`N18-discussion.md`). It started as a discussion
of health data around a seizure. Reading the code showed that the chain of devices was not reliable, so
the outcome is mainly about **who each device belongs to**. Builds on D-33 (the Care Circle); replaces
D-32's and Part 0's watch-wearer rules. Built in the new milestone **N16d** (`N16d.md`).

## Why
The app asked "whose is it?" in three places that were never compared (checked in the code, 2027-01-01):
- Who Uses This Device? (Care Circle);
- the Read From Apple Health switch (`healthPersonId`), offered on any device, a Caregiver's too;
- Who Wears This Watch?, kept on the watch only.

The watch also recorded for whoever was selected on its iPhone at that moment, so a Caregiver's watch
could save Sam's seizure as his sister's. People were kept twice (People and the Care Circle), "is this
device mine?" was asked twice ("Myself / Someone I care for" and Who Uses This Device?), and a
Caregiver's name and phone were typed per patient.

Apple already fixes part of the answer: **a watch's Health data belongs to the Apple ID of the iPhone it
is paired with.**

## The choices
1. **There is always a Care Circle**, even for one adult with one iPhone. Solo mode, the People screen
   and "Myself / Someone I care for" are removed.
2. **One Care Circle page holds all the admin data**: people and roles, links, "Can [name] consent?",
   every device with **Belongs To**, what it measures and where its data goes, the Emergency Phone,
   Recording Mode, what a device shows without unlocking, alerts through the relay, whether the place goes
   with alerts, Caregivers May Share Reports, the Care Log, adding and joining. **Set in one place only:**
   other screens lose the setting or show one read-only line linking to it, and superseded stored settings
   are deleted, not kept. Records are not changed.
3. **Every device belongs to someone**: a person with seizures' **own device**, or a **Caregiver device**
   (one or more Caregivers; shared iPads always). Everything else is derived and shown read-only.
4. **A watch belongs to whoever owns the iPhone it is paired with.** Who Wears This Watch? is removed. A
   patient's watch measures only when it is paired with the patient's own iPhone, or is a Family Setup
   watch. On a Caregiver's iPhone it is a Caregiver watch, and says: "To measure Sam's heart rate, pair
   this watch with Sam's own iPhone or use Family Setup."
5. **Caregiver devices never measure or read Health.** Read From Apple Health exists only on an own
   device, for its owner. **A linked Caregiver sees** the heart rate that the patient's own watch kept on a
   seizure (D-33: a link gives everything).
6. **A Caregiver's watch shows one Start per person** ("Start for Sam", "Start for Mia"), a single Start
   when there is one. An own watch always records for its owner.
7. **N18 is dropped** (options 1 to 4: live measuring, heart rate read from Health afterwards, the night
   before, general statistics; medications from Health with it). **Kept as built:** heart rate during
   recordings on the wearer's own watch (D-28) and Automatic Recording (D-30); State of Mind and Cycle
   Tracking in the check-in (N12d), now on own devices only.
8. **Two records of one seizure** (same person, overlapping times): both kept and marked **Recorded
   Twice**, with a way to combine them offered. Combining keeps the earliest Start and the watch's heart
   rate; the other record is kept as a tombstone. Nothing is combined or deleted automatically.
9. **Cluster rule (D-19 clarified):** records of the same person whose times overlap count as one seizure,
   before and after they are combined. Separate seizures still count separately.
10. **Emergency plan contacts** stay open to anyone, chosen from the iPhone's Contacts as today (Android
    users, landlines, a school nurse). Caregivers can also be chosen from the Care Circle, with their name
    and phone kept there. People without the app get no relay alerts, and the plan says so next to them.
11. **The Family Setup watch is built inside N16d**: it belongs to the child, measures only its own
    recordings, sends alerts through the relay, and its records leave by export by hand (D-32 rule 16):
    a file sealed with the Care Circle key through Messages or Mail, reminders after 7 days. The relay
    stays alerts-only. Device tests come first.
12. **Order:** N16d now, then N19b's full test round once, on the final screens.

## Without it
Nothing changes for safety: recordings, alarms and alerts work on every device whoever it belongs to
(D-20). A Caregiver watch records without heart rate, as Part 0 already did.

## Replaces
- D-32 rules 13 (Who Wears This Watch?), 14's wording (now: the watch's owner), 17 (a Caregiver's
  iPhone reading samples from a patient's watch).
- Part 0's wearer choice.
- care-circle.md rule 19 (a watch's person is its wearer).
- N18 and the "medications from Health" native addition (D-26).

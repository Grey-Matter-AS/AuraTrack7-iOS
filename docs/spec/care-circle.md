# Care Circle: people, roles, devices and who decides

**Approved 2026-12-31 for build** (D-33, N16c). Replaces `sharing.md` rules 1–12, 26 and 28–31 (keepers,
per-device grants, the ten categories, "someone in this Care Circle"). The rest of `sharing.md` stands:
the watch (13–17), moving data (18–24: filtered sync, flow home, videos, removal, exports), safety (25,
27). Vectors: `care-circle.json` (`proposed`). Points marked ⚖ go to the lawyer and the regulatory adviser
before beta.

**The promise (unchanged):** a person's data stays on their own devices and those of the caregivers they,
or whoever decides for them, have linked. Grey-Matter AS never receives a record.

## Terms
| Term | Meaning |
|---|---|
| **Care Circle** | The people and devices that share care (in code: Care Circle). On screen "Care Circle" |
| **Person** | Someone in the circle, with a name |
| **Has Seizures** | Role: a person whose seizures are recorded (in code and documents: patient) |
| **Caregiver** | Role: a person linked to one or more patients |
| **Linked** | A caregiver is linked to a patient: sees all of that patient's data, records for them, gets their alerts |
| **Decides** | Who decides about a patient's information (rule 7) |
| **Emergency phone** | A device that belongs to a patient and is kept with them for others to use |

## People and roles
1. Everyone in a circle **has seizures, is a caregiver, or both.** No one else is in it. Someone without a
   device (a grandparent without a smartphone) is an emergency contact on the plan; doctors, schools and
   babysitters get reports, the travel card or the patient's emergency phone, never access.
2. A circle has **at least one patient.**
3. A caregiver is **linked** to the patients they care for; a patient may have many caregivers and a
   caregiver many patients. **A link gives all of that patient's data**: history, medications, wellbeing,
   plan, videos, heart rate, alerts, and recording. **Without a link there is nothing:** no data, no
   alerts, no recording for that patient.
4. A caregiver has **at least one device** in the circle.
5. **Names:** a person sees themselves, the patients they are or are linked to, and those patients' other
   caregivers. A person who decides for any patient also sees the circle's caregivers, so they can link one.
   Nobody else's name is shown.

## Who decides
6. **Each patient has one setting: "Can [name] consent?"**
   - **Yes:** the patient alone decides. Caregivers are linked by the patient and decide nothing.
   - **No** (a child, or an adult who can't consent): **every linked caregiver decides, all equal.**
7. **Deciding means:** linking and unlinking caregivers; which devices are the patient's own (rule 15);
   exporting (rule 10); deleting the patient (rule 12); changing "Can [name] consent?" (rules 8, 9).
8. **Switching an adult to "can't consent"** (a caregiver, from Yes to No): it **counts at once**. The
   patient's own devices show "[caregiver] now decides about your information" with **Undo**; the patient
   may undo at any time on their own device, and then decides again and may unlink. Everything done while
   switched (links, unlinks, exports) is logged in the patient's records and shown to them. A patient set
   up as "can't consent" from the start (a child) has no Undo. ⚖ an export made under a false switch
   cannot be taken back.
9. **Handing over** (No to Yes, a teenager or regained capacity): a linked caregiver switches it; the
   patient's own device then decides. ⚖ The age of consent differs by country (13 in Norway); the app only
   suggests the handover from a date of birth, never on its own. A teenager taking over alone at majority is
   left to the lawyer and not built.
10. **Exports** (PDF, CSV, backup) are made by those who decide. For a patient who can consent, the patient
    may allow caregivers to export too ("Caregivers May Share Reports", one switch, off by default).
11. **Unlinking:**
    - a caregiver may always unlink themselves (step down);
    - a patient who can consent may unlink anyone;
    - for a patient who can't consent, **unlinking another caregiver needs a second caregiver to agree**
      (neither the one removed nor the one asking). With two caregivers, neither can remove the other
      (⚖ disputes go to a court, not the app); with three, two can remove one;
    - **the last caregiver of a patient who can't consent cannot step down** until someone else is linked.
12. **Deleting a patient** (all their records, everywhere): a patient who can consent, alone. Otherwise one
    caregiver when there is only one, else two caregivers agreeing. Never by a caregiver of a patient who
    can consent.
13. A patient who can consent but **has no device** (their caregiver records on their own phone): changes are
    made on the caregiver's device marked **"[name] agreed in person"**, logged and shown in the patient's
    page. A patient set up by a caregiver shows "Not yet confirmed by [name]" until the patient's own device,
    or an in-person agreement, confirms.
14. Every change (links, devices, consent, requests) is **signed** by the device of the person making it and
    checked by every device against the state it last accepted (trust on first use, as in N16b). A change
    that breaks rules 6–13 is kept (D-18) and ignored, with a notice. Changes are read one at a time, the
    earliest signed first; a removed device's change counts only when it was signed before its removal.

## Devices
15. **Belongs To (D-35, N16d; replaces "Who uses this device?"):** every device in the circle belongs to
    someone, and this is the one answer everything else follows from:
    - an **own device** of one person with the Has Seizures role (in the person's device list, alone:
      no one else's list holds it). It may read that person's Apple Health, and its watch measures them;
    - a **Caregiver device** of one or more Caregivers (in their device lists, and in no patient's). A
      shared iPad is always a Caregiver device. It never reads Health and its watch never measures.
    The device holds everything its people may see. Belongs To is changed only on the Care Circle page,
    by those who decide for the device's person (rule 16).
16. **Who may add a device for a person:**
    - that person, from a device they already use;
    - for a patient, those who decide for them;
    - a person's first device (a new person), anyone who decides for a patient in the circle.

    The device is chosen on **Add a Device** before the code is shown; the adding device signs the link.
17. A person who has **lost every device**: a new device is added under rule 16 by those who decide; a patient
    who can consent uses the recovery kit (only her own device changes her device list, never a caregiver).
18. **Emergency phone:** a device whose person is the patient, marked as an emergency phone. It holds the
    patient's data (said when setting it up), and is protected by the phone's passcode and
    the app lock.
19. **Watches (D-35):** a paired watch belongs to whoever owns the iPhone it is paired with (Apple keeps
    its Health data under that iPhone's Apple ID); it is listed under that iPhone and is not a member of
    its own. A watch paired with a patient's own iPhone is the patient's own watch: it records for them,
    keeps heart rate during their recordings and offers Automatic Recording. A watch paired with a
    Caregiver's iPhone is a Caregiver watch: **Start for [name]**, one button per person it may record
    for, no heart rate, no workout session, no Automatic Recording. A Family Setup watch is the patient's
    own device and a member of its own (joins by a join file and PIN, alerts through the relay, records
    leave by export, sharing.md rule 16).
19a. **Health (D-35):** Apple Health is read only on a patient's own device, for that patient, when Read
    From Apple Health is on for that device. Heart rate on a seizure is set only by the patient's own
    watch; a record arriving from a Caregiver device with heart rate is refused and listed. A linked
    Caregiver sees the heart rate kept on the patient's seizures (rule 3).
19b. **Always a Care Circle (D-35):** the first launch makes a circle of the first person and this device.
    There is no mode without one. A person alone sees a circle of themselves and their devices.
19c. **One page:** people, roles, links, who decides, every device with Belongs To, what it measures and
    where its data goes, the emergency phone, Recording Mode, what it shows without unlocking, and the
    circle's settings (relay, place in alerts, Caregivers May Share Reports, the Care Log) are on the Care
    Circle page and nowhere else.

## Recording
20. **Only linked people record:** a device records for the patients its people are or are linked to, chosen
    in the app's person switcher. There is no "someone in this Care Circle" Start.
21. **Recording Mode:** each device has **Simple** (one Stop) or **Advanced** (a button for each phase).
    Simple is the default on every device (2026-12-31); Advanced is chosen per device in the set-up
    wizard or Settings → Recording Mode, for example by a caregiver who notes the phases.
22. Each seizure stores `recordedBy`: `self` when the recording is for the device's own patient (rule
    15), else `carer`.
23. **Alerts** about a patient go to the devices of the patient and of their linked caregivers. They never
    wait for a decision: the recording device's own alarms always work.

## Before anyone links (upgrade)
24. A patient with no care state yet (data from before N16c) is shared with every device as before, with the
    Home notice "Set up who cares for [name]". Nothing is deleted on upgrade.

## Edge cases (each one a scenario test)
| # | Situation | Outcome |
|---|---|---|
| 1 | Adult alone, iPhone and Watch | Consents; both devices hers; Simple (the default) |
| 2 | Adult with a partner as caregiver | She links him; may unlink him any time (11) |
| 3 | Adult who consents but can't use the app | Consents; her phone, a caregiver operates it; changes confirmed on her phone or "agreed in person" (13); Advanced if set |
| 4 | Adult who can't consent | Can't consent; all linked caregivers decide (6) |
| 5 | Capacity fading | A caregiver switches it; counts at once; she sees it and can undo (8) |
| 6 | Capacity returning | A caregiver hands over (9) |
| 7 | Young child, two parents | Can't consent; both decide, equal; neither removes the other (11) |
| 8 | Child with own iPhone | Can't consent; the iPhone is the child's; Simple unless Advanced is chosen (21); no Undo (8) |
| 9 | Child's Family Setup watch | The child's own device (19) |
| 10 | Teen handover | A parent switches to Yes; the teen's device decides (9) |
| 11 | Separated parents | Both decide; neither removes the other; with a stepparent linked, two can remove one (11) |
| 12 | Two children, two parents | Each child linked to each parent explicitly |
| 13 | Mother with epilepsy caring for her son | Both roles; her data and her son's on her phone; one Recording Mode on her phone, Simple unless she chooses Advanced (21) |
| 14 | Adult couple, both with epilepsy | Each links the other |
| 15 | Two adult siblings, no caregivers | Each sees only their own; neither records for the other (20) |
| 16 | Babysitter | Not in the circle; uses the child's emergency phone (18) |
| 17 | Grandmother, no smartphone | Emergency contact only (1) |
| 18 | Grandmother caring for two families' children | One circle; she sees only the children she is linked to; the families see only their own (3, 5) |
| 19 | A caregiver of Kim is with Sam during a seizure | Can't record for Sam (20); helps, calls, uses Sam's plan; Sam's people log it afterwards |
| 20 | Shared family iPad | Holds everything its people see; said plainly (15) |
| 21 | Child loses phone | Parents add the new one (16) |
| 22 | Adult who consents loses her only phone | Recovery kit (17) |
| 23 | Caregiver loses every device | Those who decide for her patients add her new device (16, 17) |
| 24 | The only caregiver of a child dies | Another person is added and linked by the recovery kit's holder; ⚖ |
| 25 | The patient dies | Those who decide export or delete; nothing automatic; ⚖ next of kin for an adult who consented |
| 26 | Caregiver leaves | Steps down or is unlinked (11); copies removed when the device next meets the circle |
| 27 | Adult moves out | Unlinks the caregivers or deletes herself from the circle (12) after exporting |
| 28 | Controlling partner switches her to "can't consent" | Counts at once, shown on her devices, she undoes it and unlinks him; his exports are logged (8) |
| 29 | Parent deletes a child alone | Only when the only caregiver; else needs the other parent (12) |
| 30 | Last caregiver tries to step down | Refused until someone else is linked (11) |
| 31 | A caregiver set up the circle for an adult | "Not yet confirmed by [name]" until she confirms (13) |
| 32 | Android caregiver | Not in the circle; gets the SMS the iPhone prepares |
| 33 | Doctor, school nurse | Reports only |
| 34 | Someone diagnosed later | Gets the role Has Seizures |
| 35 | Data from before N16c | Shared as before with a notice until someone sets it up (24) |

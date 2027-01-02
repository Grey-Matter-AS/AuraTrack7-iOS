# Sharing: whose data it is, where it lives, who may see it

**Draft, 2026-12-31.** D-32. **Rules 1–12, 26 and 28–31 are replaced by `care-circle.md` (D-33, N16c);** the rest stands. Built in part 0 (the watch) and N16b (grants, filtered sync, videos). Vectors:
`sharing.json` (written in N16b, `proposed`). Builds on `sync.md` (sessions, digests), `crypto.md` (sealing,
signing), `recording.md#video` and `relay.md`. Not legal advice: points marked ⚖ go to the lawyer and the
regulatory adviser before beta.

**The promise:** a person's data stays on their own devices unless they, or whoever decides for them,
explicitly send it somewhere. Grey-Matter AS never receives a record.

## Legal frame (summary, ⚖)
- Seizure, medication, video and Health data are special-category data (GDPR Art. 9). Sharing between people
  rests on **explicit consent**: specific, recorded, never pre-ticked, as easy to withdraw as to give (Art. 7).
  A parent consents for a child (Art. 8; 13 in Norway, 13–16 elsewhere); a legal representative (verge in
  Norway) for an adult who can't decide.
- A family's own care at home is largely outside the GDPR (Art. 2(2)(c)); the app is built to the consent
  standard anyway (Apple App Review 5.1.3, and it holds if the exemption does not).
- Grey-Matter AS is not a controller of records; it controls only the relay's passing metadata (IP address,
  sealed token, timing) and keeps none of it.
- On the device itself the app makes possible: access and portability (export), rectification (edit),
  erasure (delete a person wherever their records went), withdrawal of consent.

## People, keepers, devices
1. **Every record belongs to one person** (`personId`) or is **circle-wide** (devices, keys, grants, the
   Care Circle itself). The person is the record's `patientId` (the person record's own id for `patient`); every
   person's record type carries it (`data-model.md`). Built in N16b: `customCode` stays circle-wide (a code
   and its label, never anyone's entry); a `setting` belongs to a person only with `scope` `patient`; a record
   whose `patientId` is empty is **unassigned** (rule 26) and goes only to devices that decide for someone; a
   tombstone keeps its fields, so it goes where the record went.
2. **Each person has a keeper**, stored in a circle-wide `keeper` record (its id is the person's id) whose
   one field `state` holds `keeper` = `self`, `parent`, `representative` or `selfAssisted` (the person decides,
   a carer enters it), `keeperDevices` (device ids allowed to decide), `homeDevices`, `signedBy`, `signedAt` and
   `signature` (ECDSA P-256 over `auratrack keeper v1|<personId>|` and the stable text of the rest, by a device
   in its own `keeperDevices`). Two parents are **co-keepers**: both their devices are keeper devices. Only a
   keeper device changes these. Each device **pins** the first state it accepts for a person (trust on first
   use) and takes a later one only when it is signed by a device in the pinned `keeperDevices` and is not
   older; otherwise it keeps the pinned state and shows a notice. A keeper device never signs itself out, so a
   handover is two steps (rule 29). A person no one has decided for yet is shared as before N16b, with a notice
   on Home.
3. **Home device** of a person: a keeper device, or a device the keeper marks as the person's own (their
   iPhone, iPad or watch). Home devices hold all the person's records.
4. **Body device** of a person: a watch whose `wearer` is that person (set on the watch, rule 13), or an
   iPhone or iPad whose `healthPersonId` is that person (built, device scope). An iPad shared by a family is
   never a body device.
5. **Carer device:** any other Care Circle device. It holds only what grants allow.

## Grants
6. A **grant** is a circle-wide record of three fields: `body` (`{ id, personId, deviceId, categories,
   from, until, givenBy, givenAt, signedBy }`), `signature` (over `auratrack grant v1|<id>|` and the body's
   stable text) and `withdrawal` (null, or `{at, by, signature}` over `auratrack withdraw v1|<id>|<at>|<by>`).
   The body never changes; a change is a withdrawal and a new grant. `from`/`until` bound which records (by the record's time) and
   how long (`until` null = until withdrawn). `givenBy` is the keeper kind. Withdrawal is a new version with
   `withdrawnAt`.
7. **Categories:**

   | Code | Gives the carer device |
   |---|---|
   | `alerts` | alerts about the person; the plan's alert time and cluster rule; the name only if `namesInAlerts` |
   | `record` | the person by name in Start, their plan and colour; keeping its own recordings and videos of them |
   | `seizures` | the person's seizure history, including others' recordings |
   | `heartRate` | heart rate kept on the person's seizures |
   | `medications` | medications, doses, supply |
   | `wellbeing` | check-ins, factors, EEG diary, between-seizure notes |
   | `healthSummaries` | short summaries from Apple Health, marked as such (N18) |
   | `plan` | emergency plan, first aid, travel card, trips |
   | `videos` | the person's videos, wherever filmed (rule 21) |
   | `export` | PDF, CSV and backup of what it holds about the person |

8. **A grant counts only when signed** (ECDSA P-256, the signing key of a device in the person's
   `keeperDevices`, over the grant's canonical JSON without `signature`). A receiver checks the signature
   before using it; an unsigned or wrongly signed grant is kept (D-18) and ignored, with a notice.
9. **Nothing is pre-ticked.** When a device joins, each keeper device is asked, per person, what it may see;
   Alerts and Record for [name] are offered first. Until then the device holds nothing about the person and
   shows "No alerts for anyone yet: ask [keeper] to allow them" on Home; the keeper device shows "1 device
   waiting for your choice".
10. **Changing a grant needs the app lock** (device passcode or biometrics).
11. **Co-keepers:** either may grant; a withdrawal by either wins over an earlier grant (the more private
    choice), and either may grant again later. Neither can remove the other's keeper role (⚖ disputes).
12. A time-limited grant (a babysitter, a weekend) ends by itself at `until`; it is handled as a withdrawal.

## Body devices and the watch
**Replaced by D-35 (2027-01-02):** rules 13, 14 and 17 below are superseded by `care-circle.md` rules 15,
19 and 19a (a watch belongs to its iPhone's owner; Health only on own devices). Rules 15 and 16 stand.

13. **Who Wears This Watch?** is offered from first launch (Set Up This Watch under Start, never in Start's
    way) and in the watch's settings: a person in the Care Circle, or "a caregiver". watchOS tells an app
    nothing when a watch is taken off or moved to another wrist, so the watch never asks again by itself
    (Part 0, 2026-12-31, your choice): the wearer's name is always shown under Start ("Worn by [name]"), and
    is changed in the watch's settings. A wearer who leaves the Care Circle is no longer the wearer, and the
    question comes back. The watch knows the Care Circle's people by id and name only (sent by its iPhone,
    kept in a protected file).
14. Heart rate is kept, and Automatic Recording offered, **only when the recording's person is the wearer**.
    A carer's watch records seizures for others without heart rate, and without a workout session: its
    alert and 12-minute stop come from the scheduled notifications (Part 0, your choice).
15. **A paired watch sends to its own iPhone only** (WatchConnectivity; watchOS gives apps no other local
    connection, Apple TN3135), and only as the keeper chose: "Send recordings to [iPhone]?" with **Send
    Automatically** or **Only When I Choose**, nothing pre-selected. With Only When I Choose, each recording
    offers Send to iPhone and the watch lists what hasn't been sent. Heart rate travels only inside a
    recording of the wearer. Alerts always go (rule 25): until rule 25 is built, the watch tells its
    iPhone only that a recording started or ended (its id, person, Start and end; no phases, notes or
    heart rate), and the iPhone alerts from that and saves nothing. Before anyone chooses, recordings wait
    on the watch; an Automatic Recording outcome waits with its recording.
16. **A Family Setup watch** (no iPhone of its own) joins by a join file from the keeper (sealed, the PIN typed
    on the watch), sends its own alerts through the relay, and its records leave only by **explicit export**:
    Share sends a file sealed with the Care Circle key; the keeper opens it in AuraTrack7. The watch shows
    "[n] recordings not exported yet"; the keeper's iPhone reminds after 7 days without an export.
17. **Apple Health** is read live on the device whose Health it is, only into its `healthPersonId`, never
    stored except granted summaries (`healthSummaries`). For a watch on the person paired with a carer's
    iPhone, only samples whose source is that watch may be read, and only if the carer also consents for
    their own Health store (N18).

## Moving data
18. **Two channels.** Alerts: the relay, sealed (`relay.md`). Data: only devices near each other: iPhone and
    iPad on the same Wi-Fi (`sync.md`), QR codes, a file, and a watch to its own iPhone (rule 15). No
    Bluetooth of our own; nothing about a person through a server. An alert is kept in the device's alert
    list; it is not a seizure record.
19. **Filtered sync (changes `sync.md` 17–18):** a session first exchanges circle-wide records (devices,
    grants), merges them, then each side computes **the subset the other may hold**: all records of persons
    it is home for, and for a carer device the granted categories within each grant's `from`–`until`.
    Digests and exchange run over that subset. Tombstones of a person go wherever that person's records may
    go. A newly granted category sends that history. Built as session protocol 2 (`sync.md` rules 16–18). An
   update file (QR or file) holds the circle-wide records and what every other device may hold, or what one
   chosen device may hold; opening one keeps only what this device may hold.
20. **Flow home:** a record about a person made on any device goes to that person's home devices at the next
    session, whatever the grants. Each record notes, on the device that made it, whether a home device has
    confirmed holding it.
21. **Videos (changes `recording.md#video` rule 2):** a video belongs to its seizure's person.
    - Filmed on a carer device: sent to the person's home devices on the same Wi-Fi, as a sealed, resumable
      file transfer beside the session; confirmed by a hash. The carer sees "Video waiting to reach [name]'s
      iPhone" until then.
    - The carer keeps her own film while she holds `record` for the person.
    - Home devices always get each other's videos; a carer device gets the person's other videos only with
      `videos`. Without it: "On another device".
    - Any device allowed to record may film (D-27). A watch never films.
    - A video is exported (to a doctor) only from a home device or with `export`, after a warning.
    - Videos are never in a backup (unchanged): a lost device loses its copies, which is said.
    - Built in N16b as the third part of a full session: each side offers `name:hash:size` for the videos the
      other may hold and lists the videos it holds as a home device; the other asks for what it lacks from
      the bytes it already has, and receives 256 KB pieces, checked by SHA-256 before the file is put in
      place. Once a home device holds a carer's own film, the carer's copy is removed (rule 22).
22. **Withdrawal, expiry or removal of a device:** copies a home device has confirmed are deleted at once;
    the carer's own unconfirmed records and videos are kept hidden until they reach home (at the next
    meeting, or sooner by QR or file), then deleted. The only copy is never deleted. Removing a device
    (`sync.md` rule 10) ends all its grants.
23. **Exports** (PDF, CSV, backup) are each a deliberate act per person. A carer device exports a person only
    with `export`. A backup holds only what the device may hold; a restore applies the current grants once the
    device meets the Care Circle. A report says whether Apple Health data is included.
24. **Doctors, nurses, schools** never sync: they get an exported report, CSV or travel card only.

## Safety
25. **Alerts never wait for a sharing decision.** Every watch sends `started` through the relay itself (Wi-Fi
    or cellular), not only through its iPhone, because an iPhone hears only the watch being worn.
26. Recording never needs a grant: any Care Circle device can Start for "someone in this Care Circle" (no name
    shown); the record goes home (rule 20). Until a plan is granted it uses its own plan's alert time.
27. Automatic Recording's countdown also shows on the iPhone the watch is paired with and on devices with
    `alerts` for the wearer, which can stop it (the wearer may be unable to).
28. At keeper handover the new keeper is shown what each device gets, with alerts listed apart and a plain
    warning before withdrawing them.

## Keeper changes
29. **Teen handover:** People → [person] → Keeper. Default suggested at 16; parents may hand over from 13; at
    18 the app asks: the person takes over, or a representative is recorded. Never automatic; no birth date,
    no prompt. ⚖ per country. Grants stay until the new keeper changes them. Built as two steps: a parent's device adds the teen's device as co-keeper, then the teen's device decides
    alone (a keeper device never signs itself out, rule 2).
30. **All keeper devices lost:** the person's own backup, or the Care Circle recovery kit with the PIN, restores
    the keeper role.
31. **After a death:** next of kin act as keeper to export or delete; nothing happens automatically ⚖.
32. Entries a carer makes for someone who can't (check-ins, wellbeing) are marked `observedBy: carer`.

## Screens
- People → [person] → **Who Can See What**: each device, its categories, since and until, who gave it;
  Change and Withdraw on keeper devices only.
- Adding a device: the per-person question of rule 9.
- Watch: **Who Wears This Watch?**, the send choice, Send to iPhone, "not sent yet" and "not exported yet".
- Every carer device shows per person "Shared with you by [keeper] on [date]" and "Last updated [date]".

## Residual risks (threat model T8, T29, T30)
- What a device has shown, or a backup made before a withdrawal, cannot be taken back.
- In a three-device chain, a withdrawal can be missed until the devices meet (rule 19 shortens it).
- A Family Setup watch lost before export loses those records; its export passes Apple's Mail or Messages
  as a sealed file.
- Devices that never meet never sync; alerts still arrive.
- Push timing tells the relay and Apple how often alerts happen (T9, T10).

## Scenarios the rules are tested against (N16b stories)
| # | Care Circle | Keeper | Home devices | What carers get |
|---|---|---|---|---|
| 1 | Adult alone, iPhone and Watch | self | own | — |
| 2 | Adult, own iPhone and Watch; a sister cares | self | own | what the person ticks |
| 3 | Adult, own iPhone; partner with iPhone and Watch | self | own iPhone | grants; the partner's watch is a carer watch |
| 4 | Constant care, the carer's iPhone the only phone; the person wears a watch paired with it | representative or selfAssisted | the carer's iPhone | — |
| 5 | Young child, no device; two parents | parent (co-keepers) | both parents' iPhones | — |
| 6 | A child's watch paired with a parent's iPhone; the parent wears another | parent | the parent's iPhone | — |
| 7 | Own cellular watch (Family Setup), no iPhone | parent or representative | the watch | alerts by grant; records by export |
| 8 | Separated parents, two homes | co-keepers | both homes' iPhones | QR or file between homes; a watch carries nothing |
| 9 | A teenager takes over | parent → self | the teen's iPhone | parents keep grants until the teen changes them |
| 10 | Several people with epilepsy at home | per person | per person | per person and category |
| 11 | Babysitter, grandparent, teacher on a trip | keeper | — | a time-limited grant |
| 12 | A carer leaves | keeper | — | device removed, grants end, copies deleted if it cooperates |
| 13 | Travelling alone with the Watch | self | iPhone and Watch | alerts via the relay; the recording reaches the iPhone later |
| 14 | Lost or new phone | keeper | the new device | restore; a carer device restores only its grants |
| 15 | The person dies | next of kin ⚖ | — | export or delete |
| 16 | Doctor, school nurse | — | — | exported reports only |
| 17 | Shared family iPad | per person | may be a home device | never a body device |
| 18 | Care home or agency | out of scope | | |
| 19 | Android carer | — | — | the SMS the iPhone prepares |

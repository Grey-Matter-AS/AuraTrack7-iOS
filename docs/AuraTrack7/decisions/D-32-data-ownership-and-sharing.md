# D-32: Whose data it is, where it lives and who may see it

**Decided:** 2026-12-31, by you, after walking real Care Circles (a sister who cares, a child's watch on a
parent's iPhone, a cellular watch with no iPhone, constant care where the carer has the only phone) and a
cross-check for failures. The rules are in `docs/spec/sharing.md`; this file records the choices.

**Why:** the promise is that **a person's data stays on their own devices unless they, or whoever decides
for them, explicitly send it somewhere.** The built app did not keep it: Care Circle sync sends every record
to every device (`sync.md` rule 18, threat model T8), a watch keeps heart rate and runs Automatic Recording
on any wrist, a Family Setup watch cannot work, and several record types name no person.

## The choices
1. **Every record belongs to one person; one keeper decides for that person**: the person (`self`), a
   parent (`parent`), a legal representative (`representative`) or the person with a carer entering it
   (`selfAssisted`). Two parents are **co-keepers**.
2. **Home devices** keep the person's records; any other device holds a copy only under a **grant**: the
   keeper's consent for one device, per category, explicit, never pre-ticked, logged, withdrawable,
   optionally time-limited. Categories: `alerts`, `record`, `seizures`, `heartRate`, `medications`,
   `wellbeing`, `healthSummaries`, `plan`, `videos`, `export`.
3. **A new carer device sees nothing about a person until the keeper chooses.** The keeper is asked at once,
   per person; Alerts and Record for [name] are offered first, never pre-ticked. Recording never waits for
   a grant: any Care Circle device can start for "someone in this Care Circle", and the record goes home.
4. **Two channels.** Alerts go through the relay, sealed (unchanged, D-31). Data moves only between devices
   near each other: iPhone and iPad on the same Wi-Fi (built), QR codes, a file. **No Bluetooth of our
   own.** Nothing about a person passes a server.
5. **A watch sends only to its own paired iPhone** (WatchConnectivity; watchOS blocks other local
   connections for apps, TN3135), and **only as the keeper chose**: at Who Wears This Watch? the watch asks
   "Send recordings to [iPhone]?", Send Automatically or Only When I Choose, nothing pre-selected. Alerts
   always go.
6. **A Family Setup watch** (no iPhone of its own) sends its own alerts through the relay; its records leave
   only by **explicit export** (Share on the watch, a file sealed with the Care Circle key, opened by the
   keeper in AuraTrack7). Until exported the watch is the only copy, and it says so.
7. **A body device measures only its wearer.** Each watch knows who wears it (a person, or a carer); heart
   rate and Automatic Recording only for the wearer. Apple Health is read live where it is the person's own,
   never copied, except granted summaries.
8. **Videos:** a video belongs to the seizure's person. One filmed on a carer's device goes to the person's
   home devices automatically on the same Wi-Fi (sealed, resumable, confirmed). The carer keeps her own copy
   while she may record for the person. Any device allowed to record may film (as D-27). The person's
   videos reach a carer only with the separate `videos` grant; withdrawing it deletes them there.
9. **Co-keepers:** the more private choice wins; either parent can withdraw a carer's grant, one parent can
   grant again; neither can remove the other.
10. **Teen handover:** default 16; parents may hand over from 13; at 18 the app asks (the person takes over,
    or a representative is recorded); never automatic. ⚖ per country.
11. **Withdrawal deletes copies** from cooperating devices once a home device has confirmed them, never the
    only copy. What a device has shown cannot be unseen; this is stated.

## Changes it brings
- **Part 0** (first): the wearer per watch and the explicit send choice (N9).
- **N16b** (new, before N18): grants, signed by a keeper device; per-peer filtered sync and digests; flow
  home; purge on withdrawal; the video transfer; a person id on every record.
- **Family Setup watch** after N16b; then **N18** built on these rules.
- Specs: `sharing.md` (new); `sync.md` rule 18 and `recording.md#video` rule 2 change in N16b.
- Threat model: T5, T8 rewritten; T29, T30 added.

## For your lawyer and regulatory adviser (⚖)
Consent for children (age per country; 13 in Norway) and for adults who can't decide; the Care Circle
exemption; Grey-Matter AS as controller of relay metadata only; the privacy label ("Data Not Collected");
who is keeper after a death; care homes (out of scope); the consent texts; a short DPIA; whether these
rules change the classification (D-8).

# Seizure editor: the draft, what is saved, profiles and symptoms

Written 2026-12-26 for N8 (decision 3 of `N8.md`), from the PWA after M8
(`AuraTrack7-PWA/src/editor/draft.ts`, `packages/model/src/rules/{recording,ilae2025}.ts` and
`schemas/{seizure,logging}.ts` in the web repository). Vectors: `editor.json`. Every case starts `proposed`.

The editor works on a **draft**: a working copy made from the saved seizure. When the person saves, only
what they changed is written (**the patch**). Nothing is saved while they edit, and leaving without saving
changes nothing.

Times in the vectors are seconds from Start (Start is 0) unless a case says otherwise.

## Seizure fields
The full `seizure` shape is in `data-model.md`. The editor reads and writes these fields:

| Field | Shape |
|---|---|
| `phases` | `start`, `auraEnd`, `seizureEnd`, `recoveryEnd`: each `{at, source}` or `null` (only `start` always exists) |
| `status` | `in_progress`, `recorded`, `complete` |
| `ilae2025` | the answers (`rules.md#ilae-2025-classification`) or `null` |
| `profile` | `{id, name}` as they were when chosen, or `null` |
| `symptoms` | entries `{id, code, places, direction, moment, order, sincePrevious: {kind, ms}, isFirst, phase}` |
| `spread` | where it started and how it spread: `{steps: [{part, side, signId}], toWholeBody}` (*proposed 2026-12-30, N8c*) |
| `afterFindings` | `{code, customLabel, places}`; `customLabel` only for `after.custom` (at most 120 characters) |
| `prodromeSecondsBefore` | 1 to 604 800, or `null` when no warning was entered |
| `triggerCodes` | codes |
| `notes` | text, at most 5 000 characters |
| `recoveryOngoing` | `true` while the person is not back to usual self |

A **place** is `{part, side}` (*proposed 2026-12-30, N8c*): `part` from the catalogue's `bodyParts`, `side` `left`,
`right` or `null` (a part with no side, or the side was not seen). See [Places](#places). Phases of a symptom: `prodrome` (warning signs, before the seizure and not part of it), `aura`,
`seizure`, `recovery`.

## Gaps
1. Between two symptoms the person chooses a **gap**: `unknown` (not known), `same` (same time), `few` (a few
   seconds, 3 s), `s10` (about 10 s), `s30` (about 30 s), `m1` (about a minute), or `custom` (a time typed as
   HH:MM:SS).
2. A new symptom starts at `unknown`. **No gap is ever assumed** for the person.
3. Stored as `sincePrevious`: `same` is `exact` 0 ms; the presets are `approximate` with their ms; `custom` is
   `approximate` with the typed ms (typed from memory is never exact); `unknown`, or `custom` with nothing typed, is
   `unknown` with `ms` null.
4. A gap that was **saved** (for example tapped live during a recording, `exact`) is kept as it was until the person
   changes that gap, or the symptom before it changes (5).
5. **A gap is the time from the symptom before it** in seizure order, leaving out warning signs; the first sign's is
   from Start. When a symptom is removed, moved to another phase or moved up or down, every symptom that now follows
   a different one gets the time that is still true (changed 2026-12-27 after review; the PWA kept the old gap of the
   symptom after the change, which was then measured from the wrong symptom):
   - its new predecessor (or Start) came before it in the old order: the gaps in between are **added up**, `exact`
     only if all were exact, `unknown` if any was unknown;
   - otherwise (it now follows one that came after it, as in a swap): `unknown`. No gap is ever assumed.
   A symptom moved into or out of the warning signs has gap `unknown` (warning signs have none).
   The new gap shows as in Draft 2.

## Entries
1. The draft's symptoms are put in **seizure order**: phase by phase (`prodrome`, `aura`, `seizure`, `recovery`),
   keeping the person's order inside each phase. `order` is the place in that list, from 0.
2. The **first sign** is the first symptom that is not a warning sign. It has `isFirst` true and `sincePrevious`
   unknown, unless it keeps a saved one (a live tap is timed from Start, Gaps 4). Warning signs are never the first
   sign.
3. **Warning signs have no gap**: their `sincePrevious` is always unknown (they come minutes or hours before Start).
4. **Moments:** symptoms with gap `same` share the moment of the symptom before them (one leader line on the
   timeline). Every warning sign, the first sign and every symptom whose gap is not `same` starts a new moment.
   Moments count from 0.

## Draft
1. Symptoms are read in their saved `order`.
2. Each symptom's gap is shown from its saved `sincePrevious`: the first in the list, the first sign and warning
   signs show `unknown`; `unknown` or no `ms` shows `unknown`; `exact` up to 500 ms shows `same`; `approximate` with
   exactly a preset's ms shows that preset; anything else shows `custom` with its ms (a live tap is exact to the
   second).
3. Findings: catalogue findings by code; `after.custom` entries as their own words.
4. "Stopped by the timer" is `isEmergencyStop` with no `seizureEnd`: the editor asks "When did it end?".

## Patch
1. A field is written only when the draft's value differs from the value when the draft was opened. Editing the notes
   never rewrites the symptoms.
2. `ilae2025` is compared and saved in its saved form (`rules.md`, answers to questions that do not apply removed;
   nothing answered is `null`).
3. `symptoms` are written as entries (above) when the list, places, a direction, a phase, the order or a gap changed.
   `spread` is written when it changed; a step's `signId` that names no symptom of the draft is written as `null`.
4. `afterFindings`: when the codes or own words changed, catalogue findings that stay keep their saved `places`;
   new ones get no places; own words are trimmed of empty entries and cut to 120 characters.
5. `prodromeSecondsBefore`: written when the whole seconds changed; 0 is saved as `null`.
6. **Phase marks.** When any of the four times changed, all four are written. A time that did not change keeps its
   source; a time that changed becomes `edited`; a time that was absent and is now set becomes `entered-later`.
   A time removed is `null`.
7. `status` is written when it changed. Saving the details sets `complete`; **Save timing only** keeps `recorded`.
8. Every field this version does not know stays as it is (forward compatibility, D-18). Inside the fields it
   writes, too (`phases`, `ilae2025`, `profile` when it is the same profile, each symptom by `id`, each catalogue
   finding by `code`):
   - an object holding only plain values (one mark, one gap, the answers, a place) keeps the stored keys this version
     does not set only while none of its own values changed; once one changed, it is written as this version knows
     it (the extras may describe the old value);
   - an object holding other objects (a symptom entry, the four marks) keeps the stored keys it does not set, and
     each part follows these rules;
   - entries of `symptoms`, `afterFindings`, `triggerCodes`, a profile's `signs` and a set's `items` this version
     cannot read stay at the end of their list; an own finding whose words did not change is kept as stored (with
     its places).
   Renaming a profile or a saved set writes only the fields whose value changed.
9. **An edit never overwrites what arrived while the editor was open.** The fields are checked against the record as
   it was when the editor opened, in the same step as the write; if a field the edit writes changed meanwhile (a
   replay merged), nothing is saved and the person is told to open the seizure again.
10. **What a newer version wrote about is not changed here.** A value holds details a newer version wrote when it has
   keys (not `null`) or list entries this version does not read: an ILAE answer set, the profile, a phase mark, a
   symptom entry, a finding, a profile's sign or a set's item. An edit that would change or remove such a value is
   not saved at all (nothing is written) and the person is told: "This was recorded by a newer version of the app.
   Update the app to edit it." A symptom with such details may move in the list, but its code, phase, places, direction and gap
   may not change. Edits that leave those values alone are saved as usual (Patch 8), and the editor says when a
   seizure holds such values.

## Replay
A recording is saved again whenever more of its events arrive (a Lock Screen merge in several rounds, recovery after
the app was closed). A replay never undoes what the person changed:
1. Once the details are saved (`status` `complete`), a replay adds its events (`recordingEvents`) and nothing else.
2. Otherwise a field is written only while it still holds what the previous replay wrote, worked out again from the
   events the record keeps. A field the person changed (times fixed with Save timing only, `cancelled` after
   Discard) stays as they left it; a field they did not touch takes the new taps.
3. If the previous replay cannot be worked out from the stored events, only the events are added.
4. Stored events this version cannot read (a newer version's) stay in `recordingEvents`, after the ones it can.

## Recovery
1. Recovery is from the end of the seizure to back to usual self, in whole seconds (`rules.md#lengths`).
2. It is unknown when either mark is missing, or when it is 0 or less (the recovery mark sits on the seizure's end:
   End Seizure was missed, which says nothing about the recovery).
3. Typing a recovery length moves the recovery mark to seizure end + that length; 0 removes it. Without a seizure
   end there is nothing to count from, and the recovery mark is not changed.

## Profiles
1. A person has at most **12** profiles; the first **3** (by `position`, lowest first) are in the row, the rest under
   "More". More than 12 can arrive by sync: all are kept and shown, with a note.
2. Choosing a profile (or "Something different", none) sets the answers by `rules.md` (switching profile), and
   saves a snapshot `{id, name}` on the seizure. Editing or removing a profile never changes past seizures.
3. **Signs:** the symptoms the old profile added are taken away again if nobody changed them (no saved gap, places
   and direction still the profile's); the new profile's signs are added after what is there, without a second copy of a sign
   already there (same code and phase), and without doubling a sign listed twice in the profile. A sign brings its
   saved `places` and `direction` (the profile's usual pattern, N8c).
4. **Path:** the profile's `spread` replaces the draft's when the draft's is empty or still the old profile's; a path
   entered by hand stays.

## Move
A symptom moved to another phase goes to the end of that phase. Its gap, and the gap of the symptom that followed
it, follow Gaps 5 (moved to a later phase it now follows one that came after it: `unknown`). Moving it to the phase
it is in changes nothing.

## Places
*Proposed 2026-12-30, N8c.*
1. Each symptom and finding in the catalogue says what it **asks** (`asks`): `place` (places on the body), `direction`
   (which way: `left` or `right`, towards the person's own left or right), `tongue` (the tip, `body.tongue_tip`, or
   one side, `body.tongue` with `left` or `right`), or `nothing`. An own symptom (`custom.…`) and a code this version
   does not know ask for places, so nothing is lost.
2. Each part has a **side kind**: `paired` (a left and a right one: eye, hand, knee), `split` (one part split down the
   middle: lips, chest, back), or `single` (no side: nose, tip of the tongue, whole body). The side comes from where
   the part is chosen; no side question follows. A paired part may be chosen with no side ("Side Not Seen").
3. **Two levels.** The nine clinical areas (`bodyAreas`: upper face, lower face and mouth, tongue, head and neck,
   hand, arm, trunk, leg, foot) are places themselves (`body.area.hand` with `left`): marking an area is a full
   answer. Each of the 48 finer parts belongs to one area (`area`; the whole body to none) and is a more precise
   answer:
   - marking a finer part replaces its area on the same side;
   - an area is not added while a finer part of it on that side is marked; it counts as marked;
   - unmarking an area also unmarks its finer parts on that side;
   - a place already marked is not added twice.
4. **Counting in areas.** Reports, the heat map, the side summary and the PDF count each place in its area, each area
   once per side (`BodyMarking.areas`). The whole body and codes this version does not know are counted as they are.
5. "Both sides" and "whole" are not stored: a place chosen on both sides reads once as "both sides".
6. **Groups** (`bodyGroups`: Whole Arm, Whole Leg, Whole Side of the Face, Whole Side of the Body) mark their areas
   on one side at once; each can be changed afterwards.
7. A side or direction this version does not know is kept as written and shown with its code (D-18).
8. **Spread:** the first step is where it started; steps follow in order; `toWholeBody` says it spread to the whole
   body. Each step may name one of the seizure's symptoms (`signId`). Empty steps and `false`: not given.
9. **The map** (N8c.3, `BodyMap` in AuraRules). The model's pieces are finer parts on one side. On the whole figure a
   tap means the piece's area on that side; zoomed into that area it means the finer part (without a side for a
   `single` part). A tap on an unmarked area marks it and zooms in; on a marked one it unmarks it.
10. **Same as Last Time** takes the places and direction of the same symptom in the latest other seizure (not
    cancelled) that gave any. **This type's usual pattern** is the chosen profile's sign with the same code and phase;
    saving it sets that sign's places and direction, and adds the sign when the profile lacks it.
11. **Spread steps** (N8c.4) are areas tapped in order; a second tap on the last step adds nothing; Undo takes back
    Spread to Whole Body first, then the last step. The chosen profile's usual path can be saved from the editor.

## Timeline phases
The timeline shows the bands Warning signs, Aura, Seizure and Recovery. For an aura-like seizure (focal, preserved
consciousness, nothing others could see, `rules.md`) the Seizure band is hidden, unless symptoms are already in it.

## Usual
The "usual" row of the symptom sheet lists the symptoms this patient has had most often in that phase (at most 6;
most common first; equal counts by code). With a profile chosen it counts that profile's seizures first; if that
gives fewer than 3 it adds the others after them.

## Sets
1. A **saved set** (`symptomSet`): a `name` (may be empty) and 1 to 40 items `{code, phase}`. Filling the timeline from
   a set adds its items like a profile's signs (no second copy of a sign already there). Not tied to a profile.
2. An **own symptom or finding** (`customCode`, kind `symptom` or `finding`): code `custom.<id>`, the person's
   label (at most 120 characters), shown as "added by you". Labels are never put into a seizure; the code is.
3. A **between-seizures entry** (`interictalEvent`): `occurredAt`, `timeZone`, `symptomCode`, `places`, `direction`, `notes`,
   `recordedBy`. It may not be in the future.

## Open points
- The 3D body map (N8c.3, built 2026-12-30) sets the same `{part, side}` places as the labelled list; how the model is divided is a
  screen matter, checked by the model's coverage test (every part and side has one piece), not by vectors.

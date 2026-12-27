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
| `symptoms` | entries `{id, code, area, moment, order, sincePrevious: {kind, ms}, isFirst, phase}` |
| `afterFindings` | `{code, customLabel, areas}`; `customLabel` only for `after.custom` (at most 120 characters) |
| `prodromeSecondsBefore` | 1 to 604 800, or `null` when no warning was entered |
| `triggerCodes` | codes |
| `notes` | text, at most 5 000 characters |
| `recoveryOngoing` | `true` while the person is not back to usual self |

A **body area** is `{region, subRegion, part}`: codes from the catalogue's `bodyRegions`, `subRegion` and `part`
may be `null`. Phases of a symptom: `prodrome` (warning signs, before the seizure and not part of it), `aura`,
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
   changes that gap, moves the symptom to another phase, or the symptom is new.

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
3. `symptoms` are written as entries (above) when the list, an area, a phase, the order or a gap changed.
4. `afterFindings`: when the codes or own words changed, catalogue findings that stay keep their saved `areas`;
   new ones get no areas; own words are trimmed of empty entries and cut to 120 characters.
5. `prodromeSecondsBefore`: written when the whole seconds changed; 0 is saved as `null`.
6. **Phase marks.** When any of the four times changed, all four are written. A time that did not change keeps its
   source; a time that changed becomes `edited`; a time that was absent and is now set becomes `entered-later`.
   A time removed is `null`.
7. `status` is written when it changed. Saving the details sets `complete`; **Save timing only** keeps `recorded`.
8. Every field this version does not know stays as it is (forward compatibility, D-18).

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
3. **Signs:** the symptoms the old profile added are taken away again if nobody changed them (no saved gap, area
   still the starting area); the new profile's signs are added after what is there, without a second copy of a sign
   already there (same code and phase), and without doubling a sign listed twice in the profile.

## Move
A symptom moved to another phase goes to the end of that phase, and its gap becomes `unknown` (it now follows a
different symptom). Moving it to the phase it is in changes nothing.

## Area
1. A symptom in a group with `skipRegion` has **no area**; nothing is asked.
2. A symptom with `forceRegion` is always there (tongue biting is the mouth): its area is set to
   `{forceRegion, forceSubRegion, null}` when added, and nothing is asked.
3. Any other symptom, and any own symptom (`custom.…`), asks.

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
3. A **between-seizures entry** (`interictalEvent`): `occurredAt`, `timeZone`, `symptomCode`, `area`, `notes`,
   `recordedBy`. It may not be in the future.

## Open points
- The drawn body map (N8 decision 2) sets the same `{region, subRegion, part}` codes as the labelled steps; how the
  drawing is divided is a screen matter and has no vectors.

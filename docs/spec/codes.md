# Codes: what is stored, and how labels are found

**Draft, 2026-12-26.** N2 slice 2. Data: `catalogue.json` (this folder, version 3). Vectors: `codes.json`.
Labels: `Packages/AuraKit/Sources/AuraKit/Resources/Labels.xcstrings` (9 languages). Settled rule
(`CLAUDE.md`): **stored data holds codes, never English text.** A label is only ever looked up.

## Code form
1. A code is 1 to 120 characters: lower-case letters, digits, `.`, `_`, `:` and `-`, and it starts with a
   letter or digit (`^[a-z0-9][a-z0-9_.:-]*$`).
2. A Care Circle's own code starts with `custom.` and has the same form. It carries its own label (a `customCode` record).
3. **A code the app does not know is kept, synced, backed up and shown as it is. Never dropped, never hidden** (D-18).
   A code is *known* if it is in the catalogue or starts with `custom.`.
4. **Codes are never renamed or reused.** New ones are added and the catalogue version goes up.

## The catalogue
`catalogue.json` is version 4 (Version 4, N8c, 2026-12-30: the nine clinical areas and the body parts in them, with their side kind, groups, sides, directions, patterns and figures replace the three-level regions; symptoms and findings say what they ask. Before that, version 3 (converted once from the PWA's catalogue as version 2, D-25; edited here since. Version 3, N12d, 2026-12-30: the check-in's scale and feelings, the grouped factors and the EEG diary's list; the earlier 12 moods, 10 factors and 105 activities removed, allowed until the public release)).

| List | Entries | What it holds |
|---|---|---|
| `symptomGroups` | 15 | group code and its `category` |
| `symptoms` | 61 | code, `group`, `medicalTerm`, `asks` (`place`, `direction`, `tongue`, `nothing`; `editor.md#places`) |
| `bodyAreas` | 9 | the clinical areas, each a place itself: code, `sides`, `onModel`, its `parts` (`editor.md#places`) |
| `bodyParts` | 49 | code, `area` (none for the whole body), `sides` (`paired`, `split`, `single`), `onModel` (the tongue is not on the 3D model) |
| `bodyGroups` | 4 | Whole Arm, Whole Leg, Whole Side of the Face, Whole Side of the Body, with their `areas` |
| `bodySides` / `directions` | 3 / 2 | labels only: `body.side.left`, `.right`, `.both` (with `{part}`), `direction.left`, `.right` |
| `bodyPatterns` | 2 | Both Sides Equally, Alternating Sides (labels; not yet stored on a record) |
| `bodyFigures` | 2 | the two body figures' labels (`body_figure.figure_1`, `_2`); never a sex or gender |
| `triggers` | 11 | code and the wellbeing `factor` it matches |
| `findingGroups` / `findings` | 8 / 26 | what was seen after a seizure; `asks` as for symptoms |
| `moods` | 7 | the check-in's scale, Very Unpleasant to Very Pleasant, with `value` −3 to 3 (as Health's State of Mind) |
| `feelings` | 9 | single feelings, more than one may be chosen |
| `wellbeingFactorGroups` / `wellbeingFactors` | 6 / 16 | factors with `group`, `type`, `unit`; `extra` ones are off until the person turns them on; the menstrual cycle group is asked only when the person tracks it |
| `eegActivityGroups` / `eegActivities` | 5 / 21 | EEG diary entries with `group`; `moment` ones (Went to Bed, Woke Up, …) have no length |
| `medicationForms` | 10 | tablet, capsule, liquid, … |
| `ilae2025Generalized` | 15 | the kinds of generalized seizure (`rules.md`) |

Symptom phases are the four fixed words `prodrome`, `aura`, `seizure`, `recovery`. They are part of the
record format, not catalogue entries. There are **271** codes in the lists above (groups, categories, clinical
areas, parts, groups, sides, directions, patterns and figures included). A stored side is the word `left` or
`right`, not a code.

## Labels
1. Each of the 262 codes has a label in `en`, `nb`, `nn`, `da`, `sv`, `fi`, `de`, `fr`, `es`, in `Labels.xcstrings`
   (the string key is the code).
2. A code with no label in the chosen language shows the English one; a code with no label at all (an unknown or
   future code) is **shown as the code itself**, never hidden.
3. **203 of the 262 labels in each language other than English were drafted by a model and have not been
   checked by a native speaker.** In the catalogue they have the state `needs_review`; the rest were ported from
   the earlier app and are `translated`. Medical wording must be checked before release (open point C1).
4. A Care Circle's own labels come from its `customCode` records and win over the catalogue.

## Open points
**C1. Decided 2026-12-26:** the drafted labels per language (203 since catalogue version 3) stay `needs_review` for now; native-speaker checks, clinical terms first (seizure types, findings, symptoms), are arranged before beta (N23).

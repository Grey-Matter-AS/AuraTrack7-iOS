# Codes: what is stored, and how labels are found

**Draft, 2026-12-26.** N2 slice 2. Data: `catalogue.json` (this folder, version 2). Vectors: `codes.json`.
Labels: `Packages/AuraKit/Sources/AuraKit/Resources/Labels.xcstrings` (9 languages). Settled rule
(`CLAUDE.md`): **stored data holds codes, never English text.** A label is only ever looked up.

## Code form
1. A code is 1 to 120 characters: lower-case letters, digits, `.`, `_`, `:` and `-`, and it starts with a
   letter or digit (`^[a-z0-9][a-z0-9_.:-]*$`).
2. A household's own code starts with `custom.` and has the same form. It carries its own label (a `customCode` record).
3. **A code the app does not know is kept, synced, backed up and shown as it is. Never dropped, never hidden** (D-18).
   A code is *known* if it is in the catalogue or starts with `custom.`.
4. **Codes are never renamed or reused.** New ones are added and the catalogue version goes up.

## The catalogue
`catalogue.json` is version 2 (converted once from the PWA's catalogue, D-25; from now on it is edited here).

| List | Entries | What it holds |
|---|---|---|
| `symptomGroups` | 15 | group code, its `category`, `skipRegion` (no body area asked) |
| `symptoms` | 61 | code, `group`, `medicalTerm`, forced region / sub-region |
| `bodyRegions` | 5 | region → sub-regions → parts (three levels, all codes) |
| `triggers` | 11 | code and the wellbeing `factor` it matches |
| `findingGroups` / `findings` | 8 / 26 | what was seen after a seizure; `location` says if a place is asked |
| `moods` | 12 | wellbeing moods |
| `wellbeingFactors` | 10 | factors behind a mood |
| `eegActivities` | 105 | activities in the EEG diary |
| `medicationForms` | 10 | tablet, capsule, liquid, … |
| `ilae2025Generalized` | 15 | the kinds of generalized seizure (`rules.md`) |

Symptom phases are the four fixed words `prodrome`, `aura`, `seizure`, `recovery`. They are part of the
record format, not catalogue entries. There are **325** codes in the lists above (groups, categories, body
regions, sub-regions and parts included).

## Labels
1. Each of the 325 codes has a label in `en`, `nb`, `nn`, `da`, `sv`, `fi`, `de`, `fr`, `es`, in `Labels.xcstrings`
   (the string key is the code).
2. A code with no label in the chosen language shows the English one; a code with no label at all (an unknown or
   future code) is **shown as the code itself**, never hidden.
3. **248 of the 325 labels in each language other than English were drafted by a model and have not been
   checked by a native speaker.** In the catalogue they have the state `needs_review`; the rest were ported from
   the earlier app and are `translated`. Medical wording must be checked before release (open point C1).
4. A household's own labels come from its `customCode` records and win over the catalogue.

## Open points
**C1. Decided 2026-12-26:** the 248 drafted labels per language stay `needs_review` for now; native-speaker checks, clinical terms first (seizure types, findings, symptoms), are arranged before beta (N23).

# N8c sign-off (built; for your look)

Plan: `N8c.md`, approved 2026-12-30 ("go"). Built so far: **N8c.1**, the body codes and the data shape, and
**N8c.2**, the model pipeline and the two figures (waiting for your look at the pictures), both on 2026-12-30.
Committed (`a8d8258`).

## N8c.1: built
- **Catalogue version 4** (`docs/spec/catalogue.json`, the same file in `AuraModel`):
  - 49 body parts, each with its clinical area and side kind: 31 paired, 15 split, 3 single (nose, tip of the
    tongue, whole body). The tongue's two parts are marked as not on the 3D model.
  - **9 clinical areas** (added the same day with you): Upper Face; Lower Face and Mouth; Tongue; Head and Neck;
    Hand; Arm; Chest, Stomach and Back; Leg; Foot. Each is a place itself ("Left Hand"); its finer parts are a
    more precise answer. They replace the 5 list regions.
  - 4 groups, by areas: Whole Arm (arm and hand), Whole Leg (leg and foot), Whole Side of the Face, Whole Side of
    the Body. Whole Hand went: the Hand area is it.
  - Labels for sides (`Left {part}`), directions (Towards Their Left or Right), the two patterns and the two figures.
  - Every symptom and finding says what it **asks**: 14 symptoms ask for places, 3 for a direction (eyes pulled
    to the side, face pulling to the side, slumping to one side), 1 for the tongue (tongue biting), the rest
    nothing. Findings: 8 ask for places; Tongue Bitten now asks for the tongue.
  - The old three-level codes (`body.arms.left_arm.wrist` and so on), `forceRegion`, `forceSubRegion`,
    `skipRegion` and `location` are gone.
- **Labels:** 67 added, 61 old ones removed; then 9 area labels added and the 5 region labels and Whole Hand
  removed; in 9 languages in `Labels.xcstrings`. Non-English ones are model-drafted and marked `needs_review`.
  271 catalogue codes, none missing.
- **Data shape:**
  - `BodyPlace {part, side}` replaces `BodyArea`. The side is `left`, `right` or `null`; an unknown side is kept
    and shown with its code.
  - Symptoms (`SymptomEntry`, `DraftItem`, `SignItem`), between-seizure entries and findings have `places` (a list)
    and, where asked, `direction`.
  - `spread` (`{steps: [{part, side, signId}], toWholeBody}`) on every seizure and every profile.
  - `bodyFigure` (`figure_1`, `figure_2`) on the person; an unknown value is kept and shown as `figure_1`.
- **Marking in two levels** (`BodyMarking` in AuraRules, used by the list now and the 3D map later): a finer part
  replaces its area on that side; an area is not added over a finer part; unmarking an area clears its parts on that
  side; `areas` rolls places up to areas for reports, the heat map and the PDF.
- **Editor rules:**
  - What a symptom asks comes from the catalogue (own symptoms and unknown codes ask for places).
  - A profile's signs bring their places and direction. The profile's path fills an empty path or replaces the old
    profile's, but never one entered by hand.
  - The patch writes `spread`; a link to a symptom that was removed becomes `null` (the step stays).
- **CSV:** place tokens `part:side` joined by `+`; symptom `code@places~direction#phase`; new columns
  `afterFindingPlaces`, `spread`, `spreadCodes`, `spreadToWholeBody`; Between Seizures `places`, `placeCodes`,
  `direction`. Import reads all of them.
- **Reports:** the first sign's side comes from the marked places and direction (`left`, `right`, new `both`,
  `notGiven`), never from text in a code. "Both sides" was added to `Reports.xcstrings` (English, like the other
  native report texts).
- **Screens (interim until N8c.3):**
  - The flat drawing (`AuraBodyMap.swift`) is removed (your answer A4).
  - A new labelled list (`AuraPlacePicker`) asks the way the symptom needs:
    - places by clinical area, with Left, Right and (for pairs) Side Not Seen, and "More Precise" under each
      area for its finer parts
    - the quick groups and Whole Body
    - Which Way for a direction
    - Tip, Left Side or Right Side for the tongue
  - Every choice is a system `Toggle` with a button style, so VoiceOver reads its state.
  - The editor, the seizure timeline, Home's Between Seizures, the between-seizures sheet and the report text all
    show places in words ("Left Wrist", "Eye, Both Sides").
- **Specs:** `editor.md` (new "Places" section), `codes.md`, `data-model.md`, `csv.md`, `reports.md`.

## Checks (2026-12-30, Mac)
| Check | Result |
|---|---|
| Package tests: `AuraModel` 12, `AuraRules` 60, `AuraReports` 11 suites, `AuraStore` 128, `AuraVectors` 4 | pass |
| App unit tests (`AuraTrack7Tests`, iPhone 17, iOS 27.3) | 78 of 78 pass |
| iPhone build, build-for-testing (UI test targets compile), Watch build | pass |
| `swift-format lint --strict` | clean |
| UI tests and audits | **not run** (your rule: ask first) |

New tests: `BodyPlaceTests` (8: side labels, both sides read once, unknown side kept, spread round trip, empty
spread on new seizures, unknown figure kept, catalogue areas, parts and groups sound, what each symptom asks),
`SpreadEditingTests` (4: places and direction saved, path in the patch with a broken link dropped, a profile brings
places and path, a hand-entered path stays) and `BodyMarkingTests` (6: a finer part replaces its area, the other
side is untouched, no area over a finer part, unmarking an area, groups, roll-up to areas).

## Vector cases changed (all `proposed`, for your approval)
- `csv-tokens-001` to `015`: rewritten for places, direction and the new token form. **These were approved on
  2026-12-26; their meaning changed, so they are proposed again.**
- `codes-011`, `codes-012`: catalogue version 4, the new counts (9 areas, 49 parts, 4 groups), 271
  codes, 212 labels per language to review.
  **Were approved; proposed again.**
- `editor-016`, `026`, `027`, `028` (places instead of areas; tongue biting no longer gets a fixed place),
  `editor-032` (now "what each symptom asks").
- `csv-writing-014` to `017` (new columns, place tokens; `016` now round-trips a spread path).
- `reports-034` (the side as `left`, `right`, `both`, `notGiven`).

## N8c.2: built, for your approval of the pictures
- **Tool:** `tools/body-model/` (Swift package, run by hand, not in the app). Apple only: Foundation, Model I/O,
  Core Graphics, Core Text, ImageIO, and macOS's own `usdcat`, `usdzip` and `usdchecker`. No Blender.
- **Sources:** MakeHuman's CC0 base mesh, skinning weights and six body-shape targets, from commit `a8bc2d54`,
  downloaded into their own folder outside the repository and read as plain text. Files, SHA-256 and the CC0
  text: `tools/body-model/SOURCES.md`, `MAKEHUMAN-CC0.md`. MakeHuman's AGPL program code is not used.
- **Two figures:** each mixes three MakeHuman targets equally (its default), in one plain grey, no hair, no
  detail beyond the body's form. Only ever "Figure 1" and "Figure 2".
- **Cut into parts:** every face goes to the bone with the most weight (fingers, toes, lips, eyelids, brows,
  jaw…), then rules measured from each figure's own joints decide the rest (palm or back of the hand, shin or
  calf, chest, abdomen or back, forehead, temple, ear, nose…). The side comes from the middle line. All 46
  parts on the model are there on both sides in both figures (the tongue is not on the model, as planned).
- **Output in its own library, `AuraBodyModel`** (`Packages/AuraKit/Sources/AuraBodyModel/Resources/`), linked
  only to the iPhone and iPad app (your decision, 2026-12-30), so the Watch app and the widgets do not carry the
  figures. AuraKit does not depend on it; the app passes the figures in (`.environment(\.auraBodyFigures,
  AuraBodyModel.figures)`), and without them the screens show the labelled list.
  - `figure_1.usdz`, `figure_2.usdz`: about 2.2 MB each. They pass Apple's `usdchecker`. At your request
    (more resolution, nothing amateurish) the skin is subdivided once (four times the faces, smooth surface)
    and cut along smooth curves between parts instead of along face edges; that took the files from 0.5 MB
    past the plan's 2 MB target, so the size check is now under 3 MB. In metres, one node per clinical area and side, one mesh per part and side, so N8c.3 can
    take the tap on the area first and the finer part after zooming in.
  - `figure_N-outline.json`: flat shapes of every part and area for the Front, Back and Face views, and the
    silhouette, for the heat map and the PDF page (N8c.6). About 280 KB each. (The plan said AuraKit and
    AuraReports; the PDF is drawn in AuraKit, so AuraKit alone is enough.)
- **Tests** (`swift test --package-path tools/body-model`, 7): every part on both sides in its area in both
  figures, nothing extra, names read back exactly, sizes, the outlines have every area and the face's parts,
  plus the readers.
- **Preview colours:** one hand-picked soft colour per area (coral, honey, lavender, teal, sky, sage,
  periwinkle, dusty rose; rose red for the tongue), areas that touch never in the same colour family; parts
  in alternating lighter and deeper shades of their area's colour. These are for checking the cut; the app's
  own colours (marked, heat map) are N8c.3 and N8c.6.
- **Pictures to look at** (made by `body-model build`, not in the repository): `figures.png` (both figures
  plain: front, back, side, face), `figure_N-areas.png` (the nine areas in colour), `figure_N-parts.png`
  (every part, face, hands and feet close up), `figure_N-flat.png` (the flat outlines as the heat map will
  draw them).

### Checks (N8c.2)
| Check | Result |
|---|---|
| Tool tests (7) | pass |
| `usdchecker` on both USDZ files | pass |
| iPhone and Watch builds with the new resources | pass |
| `swift-format lint --strict` | clean |

### Found on the way (N8c.2)
- AuraKit's resources are copied into every target that links AuraKit, so the figures were also in the Watch app
  and the widget extension. Fixed: they moved to the `AuraBodyModel` library (above). A tool test checks they
  never go back into AuraKit. **Linking `AuraBodyModel` to the `AuraTrack7` target is a step in Xcode (yours).**

### Colours (decided 2026-12-30)
Measured with CIEDE2000 on the parts that really touch, a palette of about 47 pleasant colours cannot also keep
every touching pair clearly apart (the palm alone touches seven parts). So the app does not colour every part:
- whole body: a soft neutral figure; marked areas take the app's one accent colour;
- zoomed into an area: only its finer parts can be tapped, in three or four calm alternating tones chosen so no
  two touching parts share one, with a thin dividing line;
- heat map and PDF: one colour scale for how often an area is involved.
The multicolour pictures stay as the tool's check of the cut only (`body-model contrast` measures them).

## N8c.3 to N8c.6: built 2026-12-30, for your look on the simulator
`AuraBodyModel` is linked and wired (`AuraTrack7App`: `.environment(\.auraBodyFigures, AuraBodyModel.figures)`).
The built app carries `figure_1.usdz`, `figure_2.usdz` and their outlines in `AuraTrack7.app` only; the Watch app
and the widget extension carry none.

**Rules (AuraRules `BodyMap`, 7 tests):** what a tap means (area on the whole figure, finer part when zoomed in, no
side for a single part), the paint of each piece, spread steps (add, undo, link), Same as Last Time, the usual pattern
on a profile, and the counts for History and the report.

**N8c.3, the 3D picker (`AuraBodyMapView`, `AuraPlacePicker`):**
- RealityKit `RealityView` with the person's figure; drag to turn, pinch to zoom; Front, Back, Their Left, Their
  Right; a round Reset button; the camera moves are instant with Reduce Motion.
- Tap an area: it is marked in the accent colour and the view zooms to it; its finer parts show in four calm tones
  (table from `body-model tones`: no two touching parts alike); the rest fades. A bar names the area, marks the whole
  area, and goes back to the whole body. Tap a marked area to unmark it.
- "3D Map | List" at the top; the list (unchanged) gives every choice the map gives and is what VoiceOver uses.
- Fill In: Same as Last Time, This Type's Usual Pattern, Save as Usual Pattern for the chosen type.
- Taps land on each piece's own mesh (static collision meshes made when the figure loads).

**N8c.4:** the editor's timeline has "Where It Started and How It Spread": Mark Where It Started opens the map (or a
list) to tap areas in order, with Undo, Spread to Whole Body and Remove All; each step can be linked to a symptom; the
path can be saved as the type's usual path. The seizure's page shows the steps in words and a still picture (front)
with numbered dots and arrows.

**N8c.5:** Figure 1 and Figure 2 as pictures (drawn from the outlines) in the wizard's person page and on the person's
page. A stored figure this version does not know stays until another is chosen.

**N8c.6:** History has a fourth view, Body Map (a menu instead of the segmented control when the four do not fit):
where signs were noted or where it started, front and back, on one scale with its key; sides; a table by area; "Turn
It in 3D". It follows the List's filters. R-1 has the same as a section after the charts (vectors), left out when no
seizure noted a place. Its 9 texts are `rep.n.*` in `scripts/report-strings.py` (English until the shared package has
them, as the script's rule says).

**Charts (your request, 2026-12-30):** every chart on screen zooms by pinching (Trend, Timeline, EEG timeline): it
scrolls when zoomed in, has Show All, and offers zoom to VoiceOver. The Trend chart starts at the latest bars, the
timeline's labels get closer together as it zooms. Keys wrap onto more lines instead of clipping (`AuraFlowLayout`):
the EEG timeline's (screen and R-4) replaces the built-in legend, and the heat map's. The Trend key was already words
in a list and wraps.

### Checks (N8c.3 to N8c.6)
- Packages: AuraModel 12, AuraRules 73, AuraReports 11, AuraStore 128, body-model 8: pass.
- iPhone and Watch builds, lint: pass.
- App unit tests: all pass but `AuraMedicationModelTests/aDoseNotYetLoggedGetsOneLog`, which failed three times at
  23:30; it takes the first dose row without a log, late in the evening a dose still to come. Clock-dependent, not
  touched here (like the late-evening N11 test before).
- **Not run (your rule):** UI tests and the layout audits. The 3D map has not been seen running yet; I could not
  look at it on the simulator in this session.

### Found on the way (N8c.3 to N8c.6)
- I ran `scripts/report-strings.py` to add the body texts, and it deleted the 15 N12d report keys that are not in it
  yet (noted above). I restored all 15 from the last commit unchanged; the catalogue now only adds to it. Its
  `--check` will report a difference until those keys are added to the script.
- The detail screen's still picture draws the front only; a step on an area seen only from the back still has its
  number in the words.

## Found on the way (not N8c)
- `scripts/report-strings.py` is behind `Reports.xcstrings`. N12d added 16 report strings (EEG diary and wellbeing)
  directly to the catalogue, so running the script deletes them. I did not run it in the end; I added "Both sides"
  by hand and added it to the script's list. The script needs those 16 keys before it is run again.

## Not in N8c.1 (by the plan's order; built since, see N8c.3 to N8c.6)
- The 3D map, the Front, Back, Face and Hands views, Same as Last Time and Save as This Type's Usual Pattern
  (N8c.3).
- Recording where it started and how it spread on screen (N8c.4). The data and rules for it are ready.
- Choosing the figure in the wizard and on the person's page (N8c.5).
- Heat map and the PDF body page (N8c.6).
- The two patterns (Both Sides Equally, Alternating Sides) have codes and labels but are not stored on a record
  yet. Both sides is already shown when both sides are marked. Whether Alternating Sides needs a field is a
  question for N8c.3.

## Needs you
- **N8c.3 to N8c.6:** run the app and try the map (an editor symptom with a place, Where It Started, History →
  Body Map, a person's figure, an R-1 PDF); tell me what to change. Then your go for the UI tests and audits.
0. **Look at the pictures** (I will show you where they are) and say whether the two figures and the way they
   are cut are right. Rough edges I already know of: the corners of the mouth are generous, the ear includes a
   little skin behind it, and the temple runs back above the ear (the temporal region, clinically fair).
1. Look at the vector cases listed above and approve them, or tell me what to change.
2. Your go for the UI tests and audits of the new labelled list (the editor and the between-seizures sheet), or
   wait and run them with N8c.3.
3. Native check of the 67 new labels, with the N12d labels.
4. Commit when ready. `AuraBodyMap.swift` is deleted in the working tree; GitHub Desktop will show it.

# N8c: the 3D body map, where it started and how it spread, the body heat map

**Planned 2026-12-30 with you (answers below); approved the same day ("go"). N8c.1 built (`N8c-signoff.md`).** Asked for on
2026-12-30: a 3D body instead of the flat drawing, as a feature that sets the app apart. Finer parts (fingers,
palm, wrist), left and right on every part, a saved usual pattern, where it started and the path it spread,
a heat map over a person's seizures, and that heat map as a picture in the PDF report.

## Your answers (2026-12-30)
| # | Question | Answer |
|---|---|---|
| A1 | Who checks the new part list before the codes are fixed | Build as drafted; no separate review step |
| A2 | Where the Body Figure is chosen | In the set-up wizard when adding the person, and changeable any time on the person's page |
| A3 | What each spread step records | The place, in order; optionally linked to one of the seizure's symptoms |
| A4 | The flat drawing (`AuraBodyMap`, 6 shapes) | Removed; the labelled list stays as the accessible way (D-18: superseded items are removed) |
| A5 | When | N8c is the next milestone |

Also settled in the conversation:
- **The side comes from where you tap.** No "Left, Right or Not Sure?" after tapping the left eye.
- **Two body figures, no child figure.** Never named by sex or gender (as N12d's cycle tracking): shown as two
  pictures, stored as a neutral code.
- **The model:** MakeHuman's base mesh (CC0), a smooth neutral mannequin with no anatomical detail. Not
  open-anatomy-3d (1M triangles, muscles and organs, CC BY 4.0) and not BodyParts3D (internal anatomy, no outer
  surface; its licence is not stated on its page).

## What is wrong now
| Today | Problem |
|---|---|
| A flat drawing of 6 shapes, front only | No back, no hands, no face; nothing finer than "left arm" |
| The side is part of the code (`body.arms.left_arm.wrist`) | Tongue, lips, chest and back have no side; the report finds the side by searching the code for "left" (`ReportNumbers.side`) |
| One place per symptom | Jerking of both arms needs two symptoms |
| "Starts on one side and spreads" is a body part | It is a pattern over time, and it does not say where it started or where it went |
| Nothing over many seizures | The neurologist cannot see where this person's seizures usually show, or start |

## Stories (the check is against these; each becomes a UI test)
1. **Ten minutes after a seizure, one hand free.** A carer opens Add Details, picks "Jerking", taps the left
   hand and the left forearm on the front view, Done. No rotating, no side question. Saved as two places, both
   left.
2. **The usual seizure.** The person's profile "Left-Sided Focal" has its body pattern saved. The carer picks the
   profile; the left hand, forearm and left side of the face are already marked; she taps the face once to unmark
   it (it did not happen today), Done.
3. **A Jacksonian march, logged the next morning.** The person remembers it started in the left thumb, then the
   hand, the forearm, the face. Where It Started → tap the thumb (1); How It Spread → hand (2), forearm (3), left
   side of the face (4); step 1 linked to "Tingling", step 3 to "Jerking". Play shows it in order.
4. **It became a tonic-clonic seizure.** After step 2 the carer taps Spread to Whole Body. The path ends there.
5. **A sore tongue the next day.** "Tongue Bitten" goes straight to Tip / Left Side / Right Side; no model.
6. **Eyes pulled to the side, seen from across the room.** "Eyes Pulled to the Side" asks Towards Their Left /
   Towards Their Right; the carer did not see which way, so she leaves it unanswered. Stored with no direction;
   counted nowhere as left or right.
7. **Both eyes.** Tapping the left eye then the right eye reads "Both Eyes" in the list and on the detail.
8. **VoiceOver.** A blind parent marks "left wrist" by the labelled list, and can also move through the 3D
   parts one by one ("Left Wrist, not marked"); the spread path is read as a numbered list.
9. **The neurologist appointment.** The parent makes report R-1 for the last 6 months; it has a front and back
   picture coloured by how often each part was marked, a second picture for where seizures started, and "Left
   side: 14 of 18 seizures with a side marked".
10. **A second person in the Care Circle.** Their figure was picked in the set-up wizard; it can be changed on
    their page, and every earlier seizure shows the same places on the new figure.

## What the person gets

### 1. The 3D body map (in the editor, for every symptom that asks where)
- Opens on the front view of the person's figure. Drag to turn, pinch to zoom; buttons **Front, Back, Their
  Left, Their Right**, and close-ups **Face** and **Hands**. "Their Left" and "Their Right" stay on screen.
- **Two levels (added 2026-12-30 with you).** The model is first shown in the nine **clinical areas** (upper
  face, lower face and mouth, tongue (list only), head and neck, hand, arm, trunk, leg, foot), each with its side.
  - One tap on an area marks it ("Left Hand"): a full answer. Another tap unmarks it.
  - The view then zooms in on that area and shows its **finer parts** as extra selection points (palm, thumb,
    wrist…). Tapping one is a more precise answer and replaces the area; unmarking the area clears them.
  - Reports, the heat map and the PDF count in areas; the finer parts are kept on the record and shown in the
    seizure's own detail.
- The marked area or part takes the accent colour; the rest of the figure is a soft neutral. Zoomed into an
  area, its finer parts show in three or four calm alternating tones (no two touching parts alike) with a thin
  dividing line, and the rest of the body fades (decided 2026-12-30, `N8c-signoff.md`).
- Drag to turn, pinch to zoom, on the whole figure and on a zoomed area alike (RealityKit's own orbit camera
  controls; checked on the simulator first in N8c.3, with a SwiftUI gesture as the fallback).
- The figures are in the `AuraBodyModel` library, linked only to the iPhone and iPad app (not the Watch app or
  widgets); the app passes them to AuraKit's screens.
- **Group taps** beside the model: Whole Arm, Whole Leg, Whole Side of the Face, **Whole Left Side**, **Whole
  Right Side**, Whole Body. They mark the areas, so a group can be adjusted afterwards.
- **Same as Last Time** (this person's last seizure with places) and the profile's saved pattern.
- **Reduce Motion:** no spin; views change without animation.
- The labelled list (area, then "More Precise" with its parts, with the side where one is needed) stays beside it for VoiceOver,
  Switch Control and anyone who prefers it.

### 2. The side, decided by the part
Every part in the catalogue has a **side kind**:

| Kind | Parts | On the model | Asked |
|---|---|---|---|
| Paired | eyebrow, eyelid, eye, ear, cheek, temple, corner of mouth, shoulder, upper arm, elbow, forearm, wrist, palm, back of hand, thumb, each finger, hip, thigh, knee, shin, calf, ankle, heel, sole, top of foot, big toe, other toes, side of trunk, buttock | A left and a right piece | Nothing: the tapped piece is the side |
| Split midline | forehead, top of head, back of head, upper lip, lower lip, jaw and chin, throat, back of neck, chest, abdomen, upper back, lower back, pelvis | Split down the middle into two halves | Nothing: one half is that side; both halves read as the whole part |
| Single midline | nose, whole body | One piece | Nothing; no side stored |
| Hidden | tongue | Not on the model | Tip / Left Side / Right Side |

"Both" and "whole" are never stored: they are worked out from the two sides, so a place cannot mean two things.
"Side not seen" exists only in the labelled list, only for paired parts.

### 3. The symptom decides what is asked
The catalogue's `forceRegion` / `forceSubRegion` (today) become one **`asks`** value per symptom and finding:

| `asks` | Examples | What is shown |
|---|---|---|
| `place` (optional `focus`: `face`, `hands`) | jerking, stiffening, twitching, tingling, numbness, weakness, injury | The 3D map, opened at the focus |
| `direction` | Eyes Pulled to the Side, Face Pulling to the Side, head turning | Towards Their Left / Towards Their Right (may stay unanswered) |
| `tongue` | Tongue Bitten | Tip / Left Side / Right Side |
| `nothing` | staring blankly, eyes rolling up, dilated pupils, feelings, déjà vu, speech | No place |

### 4. Where it started and how it spread (optional, per seizure)
- Below the map: **Where It Started** (tap one part: marker 1), then **How It Spread** (tap parts in order:
  2, 3, 4, joined by arrows on the body). **Undo** removes the last step. **Spread to Whole Body** ends the path.
- Each step can be linked to one of the seizure's symptoms (a menu on the step in the list under the map).
- **Play** shows the steps one by one; with Reduce Motion, all at once.
- The list under the map is the accessible form: "1. Left Thumb (Tingling), 2. Left Hand, …".
- Shown on the seizure detail (still picture with numbers and arrows) and in reports.

### 5. The usual pattern on profiles
- **Save as This Type's Usual Pattern** under the map: stores the places (and, if set, the start and path) in the
  chosen profile (`SeizureProfile`, which already carries signs with places).
- Picking the profile in the editor marks them on the model; every change after that is this seizure's only.
- A copy is saved: changing a profile never changes a past seizure.

### 6. Two body figures
- `bodyFigure` on the person: `figure_1` or `figure_2`, picked as two pictures in the set-up wizard (when adding
  the person) and on the person's page. Default `figure_1`. A value this version does not know is kept and shown
  as `figure_1` (forward compatibility).
- Both figures carry the same part codes, so changing the figure changes nothing in the data.

### 7. The body heat map
- **History → Body Map** (per person, the History filters: period, seizure type, profile):
  - **Where signs were noted:** each part coloured by the number of seizures it was marked in (one hue, light to
    dark; 0 stays the plain figure), with the number on the part when selected.
  - **Where it started:** the same for the first step of the path.
  - **Side summary:** "Left side: 14 of 18 seizures with a side marked; right: 3; both: 1". Seizures with no
    side marked are counted apart, never as left or right.
  - A table with every part and its counts is the VoiceOver and Assistive Access alternative.
- Wording: "where signs were noted", never a finding or diagnosis.

### 8. In the PDF
- R-1 (and the neurologist's section) gets a **body page**: front and back, coloured as in the app, a legend with
  the counts, the "where it started" picture, the most common first two steps of the path drawn as arrows, the
  side summary, and the table of the 10 most marked parts. In the report's language.
- Drawn as **vectors** from 2D outlines exported with the model (not a 3D render), by Core Graphics in
  `AuraReportRenderer`: sharp when printed, small, and the same every time. The seizure detail uses the same
  outlines for its still picture.

## Data (breaking changes approved until the public release)
- **`BodyPlace`** replaces `BodyArea`: `{ "part": "body.palm", "side": "left" | "right" | null }`. The side must
  match the part's side kind; a side on a single-midline part, or a missing side on a paired part, is kept as
  given (never dropped) and shown with its code.
- **`SignItem.places: [BodyPlace]`** replaces `area`; findings keep `areas` renamed `places`. A symptom with
  `asks: direction` stores `direction: "left" | "right" | null` (towards their left or right).
- **`SeizureRecord.spread`**: `{ "steps": [{ "part", "side", "signId": null }], "toWholeBody": false }`;
  empty steps when not given. Step 1 is where it started.
- **Profiles:** `SeizureProfile.signs` already hold places; `spread` added.
- **Person:** `bodyFigure`.
- **Catalogue v4** (`docs/spec/catalogue.json`): `bodyAreas` (the nine clinical areas, each a place
  itself) and `bodyParts` (code, its area, side kind, on the model or not); `bodyGroups` by areas; `asks` on symptoms and findings, replacing
  `forceRegion`, `forceSubRegion`, `skipRegion` and `location` (`focus` dropped: no symptom needed it); `body.pattern.both_sides_equally` and `body.pattern.alternating_sides` as an optional
  `pattern` on a symptom (the old "starts on one side and spreads" codes are gone: the path says it).
- **Labels:** about 70 new and changed labels in `Packages/AuraKit/Sources/AuraKit/Resources/Labels.xcstrings`, edited
  in this repository (D-25), in 9 languages; the non-English ones are model-drafted and marked `needs_review`.
- **CSV:** the place token becomes `part:side` (`body.palm:left`); the path gets its own column
  (`docs/spec/csv.md`). **Reports:** `ReportNumbers.side` reads the field.
- `docs/spec/editor.md`, `codes.md`, `data-model.md`, `csv.md`, `reports.md` and the vectors in
  `Packages/AuraVectors` updated, `proposed`.

## The model pipeline (Apple tools only; built and run by Claude, never shipped)
No Blender and nothing to install (your request, 2026-12-30). A Swift command-line package in `tools/body-model/`,
run on the Mac with Xcode's toolchain:
1. **Input:** MakeHuman's base mesh (`base.obj`), its two body-shape targets (vertex offsets) and the default
   skeleton (joint positions), all **CC0 1.0** (`LICENSE.ASSETS.md` in `makehumancommunity/makehuman`, checked
   2026-12-30). Downloaded once into their own folder outside the repository, read as plain text (OBJ, JSON),
   never run; the exact files and their SHA-256 are recorded in `tools/body-model/SOURCES.md` with the CC0 text.
2. **Two figures:** the base mesh with each target applied (simple vertex sums).
3. **Splitting:** each triangle goes to the nearest bone of the skeleton (fingers, hand, forearm, …), then to a
   part code by a table in the tool; the side from which side of the middle it lies; front and back of the trunk
   by depth. The face (lips, eyelids, eyebrows, cheeks, nose, ears) by landmark rules in the same table, tuned by
   looking at rendered previews.
4. **Output:**
   - `figure_1.usdz`, `figure_2.usdz` (target under 2 MB each; raised to 3 MB on 2026-12-30 for the higher resolution you asked for) through **Model I/O** (`MDLAsset` export), one
     named mesh per part and side (`body.palm.left`), grouped under one node per clinical area and side
     (`body.area.hand.left`), so a tap can pick the area first and the finer part after zooming in; into AuraKit's
     resources
   - 2D vector pieces per part and per area for the views Front, Back and Face (the heat map and the PDF draw areas) (orthographic projection, hidden faces removed,
     small triangles merged), as JSON into AuraKit and AuraReports
   - a contact sheet of PNG previews of every view, for you to look at
   *(As built: Model I/O cannot write USDZ, so it writes text USD; the tool adds the unit and converts and packs
   it with macOS's `usdcat` and `usdzip`, then checks it with `usdchecker`. Faces are given parts by MakeHuman's
   CC0 skinning weights first, then the rules. The outlines live in AuraKit only, where the PDF is drawn.)*
5. **Checks:** the coverage and size tests of N8c.2 run on the output. Reality Composer Pro and Xcode's USDZ
   preview (both free, with Xcode) can open the files; neither is needed to build.

You are involved only to approve how the two figures look (from the previews) and, as always, to commit.

## Slices
| Slice | What | Done when |
|---|---|---|
| N8c.1 | Catalogue v4 and the data shape: `BodyPlace`, `places`, `direction`, `spread`, `bodyFigure`; labels in `Labels.xcstrings` (D-25); CSV, reports, specs, vectors | Package tests and vectors pass; every `asks: place` symptom has a place kind; no `BodyArea` left |
| N8c.2 | Model pipeline (Swift and Model I/O, no Blender): both figures, USDZ and 2D outlines, previews | **Coverage test:** every part and side in the catalogue has exactly one piece in each figure and each outline set, and every piece has a code; size budget test |
| N8c.3 | The 3D map in the editor: tap, views, close-ups, group taps, Same as Last Time, the profile's pattern, symptom-aware asking, the labelled list, VoiceOver per part; `AuraBodyMap` removed | Stories 1, 2, 5, 6, 7, 8 as UI tests; layout audit on iPhone 18 Pro, 17e and iPad mini |
| N8c.4 | Where it started and how it spread: path, arrows, symptom links, Play; on the detail | Stories 3, 4 as UI tests |
| N8c.5 | Body Figure in the wizard and on the person's page | Story 10 as a UI test |
| N8c.6 | Heat map in History, the side summary, the table; the body page in R-1 | Story 9; report tests (counts, sides, "no side" apart, every language) |

## Platforms
- **iPhone and iPad:** all of it. RealityKit `RealityView` (iOS 26); taps on pieces by collision and input
  target components; APIs checked against Apple's documentation before N8c.3.
- **Apple Watch:** no map (the editor is not on the Watch); a Watch recording's places are added on the iPhone.
- **No camera, no network, no permission** needed. Safety does not depend on it.

## Not in N8c
- A child figure (your answer: two figures instead).
- Per-step times on the spread path (your answer A3: symptom link only).
- Muscles, bones or organs on the model.

## Proposed for the roadmap (your approval)
- **The iOS order:** a new row before N16/N17's device checks:
  `| 7b | **N8c** | The 3D body map, where it started and how it spread, the body heat map in History and R-1 | not started |`
- **Part D (native additions):** X-205b "3D body map with spread path and heat map" (iPhone, iPad; needs nothing;
  without it: the labelled list).
- **Log:** `| 2026-12-30 | **At your answers (N8c):** 3D body map from MakeHuman (CC0), two figures picked as
  pictures, finer parts with the side from the tap, where it started and how it spread, usual pattern on
  profiles, heat map in History and R-1; the flat drawing removed; N8c next |`

## Needs you
1. Approve this plan (and the roadmap rows above). Then, in N8c.2, approve the figures' look from the previews.
2. Later: a native check of the new labels (with N12d's).

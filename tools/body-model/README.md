# body-model (N8c.2)

Builds the two figures of the 3D body map and their flat outlines from MakeHuman's CC0 assets, with Apple's
frameworks and tools only: Foundation, Model I/O, Core Graphics, Core Text, ImageIO, and macOS's `usdcat`,
`usdzip` and `usdchecker`. No Blender, no third-party code. Not part of the app.

## Run it
1. Download the files listed in `SOURCES.md` into an empty folder of their own, outside the repository, and
   check their SHA-256 against the table (`shasum -a 256 *`).
2. From the repository root:
   ```bash
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
   swift build -c release --package-path tools/body-model --scratch-path /tmp/body-model-build
   /tmp/body-model-build/release/body-model build <download folder> /tmp/body-model-out
   ```
3. Look at the pictures in `/tmp/body-model-out` (`figures.png`, `figure_N-areas.png`,
   `figure_N-flat.png`; `parts` and `bones` commands draw finer checks). When they are right, copy
   `figure_N.usdz` and `figure_N-outline.json` into `Packages/AuraKit/Sources/AuraBodyModel/Resources/` (the `AuraBodyModel` library, linked only to the iPhone and iPad app).
4. `swift test --package-path tools/body-model --scratch-path /tmp/body-model-build` checks the shipped files
   against `docs/spec/catalogue.json`.

## What it makes
- **`figure_N.usdz`** (about 2.2 MB): in metres, standing on y = 0, facing +z, the person's left at +x.
  `body` → one node per clinical area and side (`body__area__hand__left`) → one mesh per part and side
  (`body__palm__left`). Dots in codes are written as `__` (USD names cannot hold dots); no code has `__`, so
  names read back exactly. A part with no side (the nose) is still cut down the middle, so the half tapped
  tells which side's area was meant; the app stores the nose without a side. The tongue is not on the model.
  No material: the app colours pieces.
- **`figure_N-outline.json`**: for the views `front`, `back` and `face`, the visible shape of every part and
  side (`parts`), of every area and side (`areas`) and the `silhouette`, as closed paths in 0…1 with y down,
  filled even-odd. For the heat map and the PDF body page (N8c.6).

## How faces are given a part
The skin is first subdivided once (Catmull–Clark, `Subdivide.swift`) so the figure is smooth, the eyeballs
twice. Each fine face then goes to the MakeHuman bone with the most weight on it (fingers, toes, lips, eyelids, brows, jaw…).
Rules in `Labeller.swift`, measured from each figure's own joints and landmarks, then decide what bones do not:
palm or back of the hand, shin or calf, chest, abdomen or back, hip, buttock, knee, elbow, wrist, ankle,
heel and sole, and on the head the forehead, temple, ear, nose, top and back of the head. The side comes
from which side of the middle the face lies. A few smoothing passes remove spikes, and the skin is then cut
along smooth curves between parts (`SmoothCut.swift`), so borders look drawn rather than stepped. Tuned by
looking at the pictures. Preview colours: one hand-picked soft colour per area, parts in alternating lighter
and deeper shades of it (`BodyCatalogue.swift`).

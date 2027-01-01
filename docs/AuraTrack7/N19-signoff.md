# N19 sign-off: the full iPad experience

**Built 2027-01-01** (plan, stages and the **(D)** choices in `N19.md`). Not committed. S1 to S3 are
described in `N19.md` Progress; this page adds S4 to S6 and the checks for N19b.

## What was built in S4 to S6
- **One window's place (S4):** `AuraWindowState` (new, `Screens/AuraWindowState.swift`) holds what one
  window shows: its tab, History's view, filters, page and chosen seizure, the open editor, the set-up
  wizard, Home's Log a Past Seizure and Between-Seizure Note sheets, and a restore screen opened from a
  file. It moved out of `AuraAppModel`, which every window shares (records, settings, **the one
  recording**). The tab and History view are kept with the window (`@SceneStorage`) when the system
  closes and restores it.
- **One recording across windows:** the recording controller is one per app and ignores a second Start
  while one runs, so Start in one window is Start everywhere and every window switches to the recording.
  What the model asks of a window (the first-launch wizard, a dose notification's Medications tab) goes
  to one window only (`windowRequests`), so the wizard never opens twice. A load asked for by several
  windows at once runs once.
- **Multiple windows** were already on: the generated scene manifest has
  `UIApplicationSupportsMultipleScenes = true` (checked in the built app). No Xcode change was needed;
  the note "turn it on in Xcode" in S4's preparation was wrong.
- **Menu bar and shortcuts (X-203, `Screens/AuraCommands.swift`):** File: Log a Past Seizure (⌘N), Add
  Between-Seizure Note, New Window (⌥⌘N, **(D)**: ⌘N is Log a Past Seizure as planned); View: Home,
  History, Medications, More (⌘1 to ⌘4), Show Sidebar (the system's); History: Filter (⌘F, scrolls to
  the filters), Previous Seizure (⌘↑), Next Seizure (⌘↓) **(D)**; Recording: Start Timer (⌘⇧S), then
  End Aura, End Seizure, Back to Usual Self (Advanced) or Stop (Simple), **with no shortcuts**. Every item
  is also a button on screen. Menu items act on the window in front.
- **Keyboard:** Return is Save (or Done, Next) and Escape is Cancel on all 61 sheet and form toolbars
  (`.keyboardShortcut(.defaultAction/.cancelAction)`). **Not** on the recording screen's "When did
  recovery end? → Save": during a recording no key answers anything. Tab order is the system's (forms in
  reading order); not changed.
- **Pointer:** the system's own buttons already have the pointer's hover effect (the round buttons use
  `.glassProminent`); the body map has one since S3. New: History's timeline circles grow under the
  pointer (and a hovering Pencil), so what a click opens is clear. **Not done, on purpose:** status
  pills (labels, not controls: a hover would suggest they can be clicked) and the trend chart (an
  overlay for hover would take its scrolling; a click selects a bar as a tap does).
- **Drag and drop (S5, X-205):** on iPad, a made report shows its file above the pages, to drag to
  Files, Mail or another app; the CSV export drags from its page (iPhone too). The receiver gets a copy
  (`AuraMadeFile`, `Reports/AuraMadeFile.swift`). A video **dragged onto a seizure's Video section** is
  taken in as From Files does, only while the seizure has none; a photo of a written plan is not taken.
- **Checks (S6), written, to run in N19b:**
  - `AuraIPadAuditTests.swift` (extends the layout audit): N19's eight screens in portrait and landscape,
    light and dark; at the largest text size; at a third, a half and two thirds of the screen in both
    orientations; and `recording-plan` on every device (iPhone too).
  - The window sizes: a test cannot resize an iPad window, so a debug-only launch argument
    `-aura-window third|half|two-thirds` lays the app out that wide with the size class such a window
    gets (compact below 678 points). **An emulation**: real Split View and Stage Manager are on your
    device checklist.
  - `AuraIPadUITests.swift`: the five stories (kitchen table, appointment, evening catch-up, Split View,
    a child's own iPad), two windows sharing one recording (⌘⇧S, ⌥⌘N, ⌘⇧S again), the place shortcuts
    and ⌘F, ⌘N with Escape saving nothing, and no key ending a recording.
  - `AuraWindowTests.swift` (unit): two windows cannot start two recordings; each window keeps its own
    place; a request goes to one window; no wizard over a recording; Previous and Next; no menu sheets
    over a recording.

## Results (2027-01-01)
- App unit tests **101 of 101** pass (95 before, plus 6 window tests; the History filter test now checks
  the window). Lint clean. iPhone, iPad and Watch builds pass, UI and unit test targets compile.
- **Not run (N19b, your decision):** the UI tests and audits above, and S1 to S3's.

## To look at in N19b and on your iPad
- The audits on iPad mini, Air 11-inch and Pro 13-inch (`scripts/audit-matrix.sh --all` runs them, with
  the iPhones); `recording-plan` on iPhone.
- Two real windows side by side (Stage Manager, Split View): Start in one, the other shows the recording;
  each window keeps its own tab after the app is closed and reopened.
- The menu bar (swipe down from the top with a keyboard, or hold ⌘ for the shortcut list).
- Dragging a report to Files and to Mail; dragging a video from Files onto a seizure.
- Pencil hover on the body map and the timeline (iPad Pro with Pencil hover).
- Whether the UI tests' guesses hold: the preview's Recording Mode (the child's-iPad story skips itself
  if the preview records in Advanced), and the menu's key handling in the simulator.

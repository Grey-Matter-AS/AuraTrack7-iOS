# N10 sign-off: History and graphical timelines

**Built 2026-12-27 (Mac).** Plan, scope and the four decisions: `N10.md`. Slices 10.0 to 10.9 were built in order, each ending with its tests passing, as approved.

## What was built
- **10.0 Specification and test cases.**
  - `docs/spec/history.md` covers: kind, counted, list, bars, average and upper limit, period, timeline.
  - `AuraVectors/.../history.json` has **58 cases, all `proposed`**. They cover kind, kinds, list, page, bar size, bars, lines, period, zoom, timeline, circles, lanes and danger flags.
- **10.1 Rules.** `History` in AuraRules, pure Swift, passes all 58 cases. It covers:
  - filters on local days and pages;
  - bars per day, week (starting Monday) or month, counting whole bars, with the long seizures in each;
  - the average, and the upper limit (average + 3√average, from 7 bars);
  - period steps and zoom;
  - timeline items, same-day circles and lanes;
  - danger flags.
- **10.2 App shell (F-409).**
  - A `TabView` with Home, History and More, as a sidebar on iPad.
  - Medications stays hidden until N11.
  - More holds Set-Up.
  - A recording brings Home to the front.
  - The widget link `auratrack7://history` opens History.
- **10.3 History list (F-401, F-404).**
  - Filters: kind (its own chooser list, with "Not Classified"), From, To, Needs Details, Clear. They are kept while the app runs.
  - Pages of 20, with a page-size setting of 5 to 100 in Set-Up.
  - Each row shows the name, the date to the second, the length and the badges.
  - Swipe actions: Edit and Delete.
  - Delete asks first, then writes a tombstone.
  - Seizures this version cannot read are counted, with a notice (D-18).
- **10.4 Detail (F-403).** Danger flags (long, cluster per D-19), badges and Delete.
- **10.5 Trend chart (F-402).**
  - Swift Charts: stacked bars (seizures and long ones), whole-number scale.
  - Average line and upper limit, each switched on and off, with their values in the legend.
  - Tap a bar to read it.
  - − + ◀ ▶ Today, and a From–To period.
  - "Show as Table" with the same numbers, and the VoiceOver audio graph (`accessibilityChartDescriptor`).
- **10.6 Timeline (F-315).**
  - Day, week, month or three months.
  - Circles sized by length and coloured by kind; one circle per day with the count; neighbours step down a lane.
  - Markers for entries between seizures.
  - Tap a circle to open the seizure.
  - An "In This Period" list under the chart.
- **10.7 Home and iPad (F-103, X-201).**
  - Home shows the last 5 seizures, with badges, and View, Edit and Delete.
  - On iPad, History's list and detail show side by side, also in portrait.
- **10.8 Last-entry widget (X-107).**
  - Small and medium sizes, worded "Last Entry".
  - The app writes only the start, the length and "stopped itself" to the app group. The file is protected until the first unlock after a restart.
  - Hidden while the phone is locked (`privacySensitive`).
  - "Show the Last Entry in Widgets" in Set-Up, off by default. With it off, the file is removed.
  - Tapping it opens History.
- **Busy preview data (your request).** Fake seizures, 2, 5 and 20 on three separate days, to see the charts scale.
  - Debug screens: `-aura-screen history-busy`, `history-busy-trend`, `history-busy-timeline`.
  - Two Xcode previews at the end of `AuraScreen.swift`.

## What was checked (all run 2026-12-27)
| Check | Result |
|---|---|
| `swift test`: AuraRules 36 (including the 58 history cases), AuraStore 69, AuraModel 4, AuraCrypto 12, AuraVectors 4, AuraReports 1 | pass |
| App unit tests (24, including 8 new History model tests) | pass on iPhone 18 Pro |
| History UI tests (5): the tabs, filters kept when coming back, delete asks first, a tapped bar reads out and the table, the timeline opens a seizure | pass on iPhone 18 Pro and 17e |
| Editor UI tests (4) | pass on iPhone 18 Pro |
| Layout and accessibility audit, all 7 tests (History's three views at the usual and the largest text size, light and dark; Home; recording; editor; landscape) | pass on iPhone 18 Pro; History also on iPhone 17e |
| Watch app build | pass |
| `swift-format lint --recursive --strict` | clean |

**iPad mini: not finished.** The first run found three problems, now fixed:
1. In portrait, the list was hidden behind an empty detail.
2. The audit did not recognise the iPad's top tab bar.
3. The grey "Its details show here." was too faint.

A screenshot after the fixes shows the list and detail side by side. The rerun could not finish: the Mac was under heavy load from macOS's own services, and every app launch in the simulator stalled for about 13 minutes. **To run again:** the History audit and UI tests on iPad mini. Also recheck them on iPhone 18 Pro, since the split-view change came after their run. That iPhone recheck had passed "delete asks first" when it stalled the same way. The filters UI test now goes back only when the detail covers the list, because on iPad the list stays beside it. That run found one small unnamed element on iPad's trend view (10 × 14 points) that the rerun must clear.

## Departures from the PWA (please read)
1. **Cancelled seizures are listed but not counted** in the bars, the timeline or the danger flags. N6's recent-seizure flags already did this.
2. **A week or month cut by the period counts all its seizures.** The PWA's screen counts only those inside the period, while its own rule says whole bars count everything. The rule is followed here.

Both are marked in `history.md` and among the 58 `proposed` cases.

## Audit exemptions added (check by eye)
All concern Apple's own controls:
- **Size:** tab bar buttons and segmented-control segments are not held to the 44-point rule. On iPad the top tab bar is recognised from its tab buttons and its sidebar button.
- **Overlaps:** none counted inside the tab bar.
- **Contrast:**
  - text meeting the tab bar, measured against its glass;
  - "Potentially inaccessible text" with no element, while a tab bar is on screen (the glass's blurred copy of the text);
  - **new:** contrast issues with no element while a tab bar is on screen. These are the tab bar's own labels on the glass. With the tab bar hidden, History passed all 12 audit runs. The risk: a contrast problem of ours that the audit cannot name would also be skipped on a tabbed screen.

## Not yet, by plan
- Medicine-change markers on the trend chart, medicine and missed-dose markers on the timeline, and rescue medicine on the detail screen. These wait for N11, which writes medicines and doses; until then they show nothing.
- Video and EEG badges appear only when a record holds them (N12/N13). Removing a linked EEG note on delete comes with N12.
- Home uses a context menu (View, Edit, Delete) instead of swipe actions: Home is a scrolling page, not a list.
- Screen strings are still English, as in N6 to N8.

## Needs you
1. Read the 58 `proposed` history cases, especially the two departures above.
2. On a device:
   - add the widget and turn it on in Set-Up;
   - try VoiceOver's audio graph on the trend chart;
   - look at History on an iPad in portrait and landscape.
3. Check the audit exemptions by eye: tab bar labels in light and dark.
4. Rerun the iPad mini checks when the Mac is quiet.
5. Commit.

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The layout audit of N3: on the screen as it is drawn, no two controls overlap, nothing leaves the
/// screen sideways, and every button is at least 44 points each way. It complements
/// `performAccessibilityAudit()` (contrast, labels, text clipping, Dynamic Type), which does not look at
/// overlap between elements.
///
/// Limits: an element that lies completely inside another is taken as its parent or label, not as an
/// overlap; a switch, the switch inside it and its label are not compared (the label's frame spans the row). Vertical position is not checked, because a scroll view's content is meant to run off the
/// bottom.
enum LayoutAudit {
    static let minimumTarget: CGFloat = 44
    private static let leafTypes: [XCUIElement.ElementType] = [
        .button, .staticText, .textField, .secureTextField, .switch, .slider, .stepper,
    ]

    /// The tab names of the iPad sidebar (AuraMainView).
    static let sidebarNames: Set<String> = [
        "Home", "History", "Medications", "More", "People", "Reports", "Settings",
        "Questions for the Doctor", "Help", "About",
    ]

    private struct Item {
        let label: String
        let type: XCUIElement.ElementType
        let frame: CGRect
    }

    /// The navigation bars on screen. Their buttons are UIKit's own bar items: the touch area spans
    /// the bar whatever the drawn frame (36 points), so the 44-point rule is not applied to them.
    @MainActor
    static func barFrames(in app: XCUIApplication) -> [CGRect] {
        app.navigationBars.allElementsBoundByIndex.filter(\.exists).map(\.frame)
    }

    /// The system tab bar (N10). Its glass floats over the page: the page scrolls under it by
    /// design, its buttons touch each other, and in landscape they are drawn 36 points tall while
    /// the whole bar takes the touch. So overlaps inside its frame and its buttons' size are not
    /// counted.
    @MainActor
    static func tabBarFrames(in app: XCUIApplication) -> [CGRect] {
        let bars = app.tabBars.allElementsBoundByIndex.filter(\.exists).map(\.frame)
        if !bars.isEmpty { return bars }
        // On iPad the system draws the tabs at the top and exposes no tab bar: the tab buttons
        // (our `aura.tab.*` tabs) and its sidebar button, together, are the bar.
        let items = app.buttons.allElementsBoundByIndex.filter {
            $0.exists && ($0.identifier.hasPrefix("aura.tab.") || $0.identifier == "ToggleSideBar")
        }
        guard items.contains(where: { $0.identifier.hasPrefix("aura.tab.") }) else { return [] }
        // When the tabs do not all fit (an iPad mini, a narrow window) the system adds its own
        // More and Previous Page to the same strip: the strip is the window's width.
        let strip = items.map(\.frame).reduce(CGRect.null) { $0.union($1) }
        let window = app.windows.firstMatch.frame
        return [CGRect(x: window.minX, y: strip.minY, width: window.width, height: strip.height)]
    }

    /// Segments of a system segmented control: the system draws them 32 points tall and the
    /// control is Apple's own (the History view picker). Not counted for the 44-point rule.
    @MainActor
    static func segmentFrames(in app: XCUIApplication) -> [CGRect] {
        app.segmentedControls.allElementsBoundByIndex.filter(\.exists).map(\.frame)
    }

    /// A system date picker in its compact style: the system draws its button 34 points tall
    /// inside a full-height row, as in Apple's own apps (N12, History's From and To). Like the
    /// segments, not counted for the 44-point rule; everything else about it still is.
    @MainActor
    static func datePickerFrames(in app: XCUIApplication) -> [CGRect] {
        app.datePickers.allElementsBoundByIndex.filter(\.exists).map(\.frame)
    }

    /// A system stepper: the system draws its − and + 32 points tall, as in Apple's own Settings
    /// (N11b supply, N12 settings). Like the segments, not counted for the 44-point rule;
    /// everything else about it still is.
    @MainActor
    static func stepperFrames(in app: XCUIApplication) -> [CGRect] {
        app.steppers.allElementsBoundByIndex.filter(\.exists).map(\.frame)
    }

    /// Waits until the controls stop moving (a rotation, a window changing size, a column
    /// sliding in): frames read mid-animation overlap although nothing on screen does. At most
    /// five seconds; then the audit runs on what is there.
    @MainActor
    static func settle(_ app: XCUIApplication) {
        var last: [CGRect] = []
        for _ in 0..<10 {
            let now = app.buttons.allElementsBoundByIndex.filter(\.exists).map(\.frame)
            if !now.isEmpty, now == last { return }
            last = now
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    @MainActor
    static func issues(in app: XCUIApplication) -> [String] {
        settle(app)
        let screen = app.windows.firstMatch.frame
        let bars = barFrames(in: app)
        let tabBars = tabBarFrames(in: app).map { $0.insetBy(dx: -2, dy: -12) }
        let segments =
            (segmentFrames(in: app) + datePickerFrames(in: app)
            + stepperFrames(in: app)).map {
                $0.insetBy(dx: -1, dy: -1)
            }
        var items: [Item] = []
        for type in leafTypes {
            for element in app.descendants(matching: type).allElementsBoundByIndex
            where element.exists && !element.frame.isEmpty {
                let name = element.identifier.isEmpty ? element.label : element.identifier
                items.append(
                    Item(label: "\(type.rawValue):\(name)", type: type, frame: element.frame))
            }
        }
        // The recording is a full-screen cover: on iPad the sidebar's tab names under it are still
        // listed in the tree, though nothing of them is drawn (checked by eye on the iPad mini's
        // screen recording, N19b). They are not counted.
        if app.descendants(matching: .any)["aura.recording.timer"].exists {
            items.removeAll { item in
                item.type == .staticText
                    && sidebarNames.contains(
                        String(item.label.drop(while: { $0 != ":" }).dropFirst()))
            }
        }
        var found: [String] = []
        for item in items {
            if item.frame.minX < screen.minX - 1 || item.frame.maxX > screen.maxX + 1 {
                found.append("\(item.label) leaves the screen sideways: \(item.frame)")
            }
            let inBar =
                bars.contains { $0.insetBy(dx: -1, dy: -12).contains(item.frame) }
                || tabBars.contains { $0.contains(item.frame) }
                || segments.contains { $0.contains(item.frame) }
            if item.type == .button && !inBar
                && (item.frame.width < minimumTarget - 0.5
                    || item.frame.height < minimumTarget - 0.5)
            {
                found.append("\(item.label) is smaller than 44 x 44 points: \(item.frame)")
            }
        }
        for (index, first) in items.enumerated() {
            for second in items[(index + 1)...] {
                let overlap = first.frame.intersection(second.frame)
                guard !overlap.isNull, overlap.width > 2, overlap.height > 2 else { continue }
                // Under the floating tab bar's glass: the page scrolls on beneath it.
                if tabBars.contains(where: { $0.contains(overlap) }) { continue }
                // Under a navigation bar: the page scrolls up beneath it (at the largest text
                // sizes a row sits under the bar's own buttons), as under the tab bar.
                if bars.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(overlap) }) {
                    continue
                }
                // Half a point of slack: frames from the accessibility tree are rounded
                // (a part 71.99998 wide in a 72-point parent was "outside" it).
                let contained =
                    first.frame.insetBy(dx: -0.5, dy: -0.5).contains(second.frame)
                    || second.frame.insetBy(dx: -0.5, dy: -0.5).contains(first.frame)
                // A toggle is reported as a switch holding another switch and its label
                let labelAndSwitch =
                    [first.type, second.type].allSatisfy { $0 == .switch || $0 == .staticText }
                    && [first.type, second.type].contains(.switch)
                // A stepper is reported holding its own label and its − and + buttons, which
                // may stand a point or two outside its frame.
                let stepperPart =
                    [first, second].contains { stepper in
                        stepper.type == .stepper
                            && [first, second].contains {
                                $0.type != .stepper
                                    && stepper.frame.insetBy(dx: -4, dy: -4).contains($0.frame)
                            }
                    }
                if !contained && !labelAndSwitch && !stepperPart {
                    found.append("\(first.label) overlaps \(second.label): \(overlap)")
                }
            }
        }
        return found
    }
}

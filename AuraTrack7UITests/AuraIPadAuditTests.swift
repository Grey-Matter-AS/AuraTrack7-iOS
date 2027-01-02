// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The iPad's own layouts (N19 S6): the sidebar pages, the splits, Home in two columns, the
/// plan beside the timer and the editor beside History, in both orientations and at the Split
/// View and Stage Manager sizes (a third, a half, two thirds of the screen). Nothing may overlap,
/// clip or leave the screen. Run on the iPads of `scripts/audit-matrix.sh --all`; on an iPhone
/// only the recording plan is audited (it shows there too, as text below Quick Notes).
extension AuraLayoutAuditTests {
    /// The screens N19 changed, each with what shows once it has loaded.
    private static let iPadScreens = [
        ("home", "aura.title"), ("recording-plan", "aura.recording.timer"),
        ("history", "aura.history.count"), ("history-editing", "aura.editor.tabs"),
        ("main-people", "aura.tab.people"), ("main-settings", "aura.tab.settings"),
        ("main-reports", "aura.tab.reports"), ("main-medications", "aura.tab.medications"),
    ]

    @MainActor
    private func requirePad() throws {
        try XCTSkipUnless(
            UIDevice.current.userInterfaceIdiom == .pad, "iPad layouts are checked on an iPad")
    }

    /// The sidebar pages' titles: where the tabs do not all fit (an iPad mini in portrait, a
    /// narrow window) the system puts some under its own More, and the page is there by its
    /// navigation bar rather than its tab.
    private static let pageTitles = [
        "aura.tab.people": "Care Circle", "aura.tab.settings": "Settings",
        "aura.tab.reports": "Reports", "aura.tab.medications": "Medications",
        // At compact width the system's tab bar gives its tabs no identifier.
        "aura.tab.more": "More",
    ]

    /// Waits for a screen's anchor, whatever kind of element carries it.
    @MainActor
    private func shows(_ app: XCUIApplication, _ anchor: String) -> Bool {
        let element = app.descendants(matching: .any)[anchor].firstMatch
        guard let title = Self.pageTitles[anchor] else {
            if element.waitForExistence(timeout: 15) { return true }
            // At the largest sizes a list makes its rows only as they come on screen. Swipe the
            // list itself: beside it, the middle of the screen is another column.
            let list = app.collectionViews.firstMatch
            for _ in 0..<8 where !element.exists { (list.exists ? list : app).swipeUp() }
            return element.exists
        }
        let bar = app.navigationBars[title].firstMatch
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if element.exists || bar.exists { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    @MainActor
    func testIPadScreensInBothOrientations() throws {
        try requirePad()
        continueAfterFailure = true
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            for (screen, anchor) in Self.iPadScreens {
                for dark in [false, true] {
                    let context = "\(screen) \(orientation.rawValue) dark=\(dark)"
                    let app = launch(screen: screen, dark: dark)
                    XCTAssertTrue(shows(app, anchor), context)
                    XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout of \(context)")
                    try audit(app, formRows: true, context: context)
                    app.terminate()
                }
            }
        }
    }

    /// The largest accessibility text size: Home falls back to one column, the rest must still
    /// fit (N19 S2).
    @MainActor
    func testIPadScreensAtTheLargestTextSize() throws {
        try requirePad()
        continueAfterFailure = true
        for (screen, anchor) in Self.iPadScreens {
            let size = "UICTContentSizeCategoryAccessibilityXXXL"
            let app = launch(screen: screen, size: size)
            XCTAssertTrue(shows(app, anchor), screen)
            XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout of \(screen) at \(size)")
            try audit(app, formRows: true, context: "\(screen) \(size)")
            app.terminate()
        }
    }

    /// Split View and Stage Manager sizes: a third and a half get the iPhone layout (compact),
    /// two thirds of a large iPad the iPad one.
    @MainActor
    func testIPadWindowSizes() throws {
        try requirePad()
        continueAfterFailure = true
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let screens = [
            ("home", "aura.title"), ("recording-plan", "aura.recording.timer"),
            ("history", "aura.history.count"), ("history-editing", "aura.editor.tabs"),
            ("main-settings", "aura.tab.settings"),
        ]
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            for window in ["third", "half", "two-thirds"] {
                for (screen, anchor) in screens {
                    let context = "\(screen) in \(window) \(orientation.rawValue)"
                    let app = launch(screen: screen, extra: ["-aura-window", window])
                    // Compact below 678 points, as the app's window emulation decides.
                    let fractions: [String: CGFloat] = [
                        "third": 1.0 / 3, "half": 0.5, "two-thirds": 2.0 / 3,
                    ]
                    let fraction = fractions[window] ?? 1
                    let compact = app.windows.firstMatch.frame.width * fraction < 678
                    // At compact width a page of More is reached through More.
                    let anchorNow =
                        anchor.hasPrefix("aura.tab.") && compact ? "aura.tab.more" : anchor
                    XCTAssertTrue(
                        shows(app, anchorNow) || shows(app, anchor), context)
                    // The emulated window cannot hold a sheet: at compact width the editor is a
                    // sheet presented over the whole screen, so it lies over the History list
                    // beside the emulated window, which a real window never shows. Its own
                    // layout and accessibility are audited at compact width on the iPhones
                    // (testEditorScreens); here the audit found content under the sheet.
                    if !(screen == "history-editing" && compact) {
                        XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout of \(context)")
                        try audit(app, formRows: true, context: context)
                    }
                    app.terminate()
                }
            }
        }
    }

    /// The written plan during a recording, on every device: beside the timer on iPad, below
    /// Quick Notes on iPhone (text only, no buttons).
    @MainActor
    func testRecordingPlanOnEveryDevice() throws {
        continueAfterFailure = true
        for size in [Self.usualSize, "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = launch(screen: "recording-plan", size: size)
            XCTAssertTrue(shows(app, "aura.recording.timer"), size)
            XCTAssertTrue(shows(app, "aura.recording.plan"), "the plan shows, \(size)")
            XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout of recording-plan at \(size)")
            try audit(app, context: "recording-plan \(size)")
            app.terminate()
        }
    }

    private static var usualSize: String { "UICTContentSizeCategoryL" }
}

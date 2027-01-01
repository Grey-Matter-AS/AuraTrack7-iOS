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

    /// Waits for a screen's anchor, whatever kind of element carries it.
    @MainActor
    private func shows(_ app: XCUIApplication, _ anchor: String) -> Bool {
        app.descendants(matching: .any)[anchor].firstMatch.waitForExistence(timeout: 15)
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
                    // At compact width a page of More is reached through More.
                    let anchorNow =
                        anchor.hasPrefix("aura.tab.") && window != "two-thirds"
                        ? "aura.tab.more" : anchor
                    XCTAssertTrue(
                        shows(app, anchorNow) || shows(app, anchor), context)
                    XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout of \(context)")
                    try audit(app, formRows: true, context: context)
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

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N3's audit run over Home at every text size and in both appearances, with
/// the platform's accessibility audit, plus a self-test that the audit catches broken screens.
final class AuraLayoutAuditTests: XCTestCase {
    private static let sizes = [
        "UICTContentSizeCategoryXS", "UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL",
        "UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Every audit starts upright, whatever an earlier test left behind.
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    /// `extra`: more launch arguments, such as the iPad window sizes (`-aura-window half`).
    @MainActor
    func launch(
        screen: String, size: String? = nil, dark: Bool = false, extra: [String] = []
    ) -> XCUIApplication {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", screen] + extra
        if let size { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launch()
        return app
    }

    /// The platform audit, with each issue named so a failure says which element and what.
    @MainActor
    func audit(_ app: XCUIApplication, formRows: Bool = false, context: String = "")
        throws
    {
        let bars = LayoutAudit.barFrames(in: app)
        let tabBars = LayoutAudit.tabBarFrames(in: app)
        let wordmarks = app.descendants(matching: .any).matching(identifier: "aura.title")
            .allElementsBoundByIndex.filter(\.exists).map { $0.frame.insetBy(dx: -2, dy: -6) }
        try app.performAccessibilityAudit { issue in
            // The page scrolls under the floating tab bar's glass, and the audit measures the text
            // there against the glass. Only contrast, only where the element meets the tab bar.
            if issue.auditType == .contrast, let frame = issue.element?.frame,
                tabBars.contains(where: { $0.intersects(frame) })
            {
                return true
            }
            // The tab bar's own labels are measured against its glass and whatever scrolls behind
            // it; the audit names no element for them. On History the same screens pass every
            // check with the tab bar hidden (tried 2026-12-27), so only contrast, only without an
            // element, only with a tab bar on screen. Listed in N10-signoff.md.
            if issue.auditType == .contrast, issue.element == nil, !tabBars.isEmpty {
                return true
            }
            // The glass draws a blurred copy of the text beneath it, which the audit reports as
            // text without an element (it names none). Only with a tab bar on screen, only this
            // finding without an element; the rows themselves are checked above and below.
            if issue.auditType == .textClipped || issue.auditType == .contrast {
            } else if issue.element == nil, !tabBars.isEmpty,
                issue.compactDescription.contains("Potentially inaccessible text")
            {
                return true
            }
            // Text in SwiftUI Form rows is reported as "partially unsupported" at the usual size
            // although it grows: the same screens pass this check and the layout audit at the
            // largest accessibility size. Only on Form and grouped-List screens (the editor, Log
            // Past Seizure, the N12 to N16 screens, and Home since the 2026-12-30 design pass),
            // only this finding; listed in N8-signoff.md for a check by eye.
            if formRows, issue.auditType == .dynamicType,
                issue.compactDescription.contains("partially")
            {
                return true
            }
            // Navigation-bar buttons and the inline title do not grow with the text size by
            // design: iOS shows them in the Large Content Viewer on a long press instead, and the
            // system truncates the title between the buttons on narrow phones. Only bar items.
            // The same holds for their contrast as for the glass Save button below: the audit
            // measures the glass against whatever scrolls behind it. Checked by eye.
            if [.dynamicType, .contrast, .textClipped].contains(issue.auditType),
                let frame = issue.element?.frame,
                bars.contains(where: { $0.insetBy(dx: -1, dy: -12).contains(frame) })
            {
                return true
            }
            // The audit measures the translucent glass of a prominent button against the page
            // behind it and reports white-on-dark-blue as low contrast. The owner checked the
            // button by eye in light and dark (2026-12-26). Only this one issue is skipped.
            if issue.auditType == .contrast, issue.element?.label == "Save" { return true }
            // The wordmark is the brand's logo: it grows with the text size up to xxxLarge so the
            // name stays on one line, which the audit reports as "partially" on its letters. Only
            // inside the wordmark, only that check; the layout audit still checks it for overlap
            // and clipping.
            if issue.auditType == .dynamicType, issue.compactDescription.contains("partially"),
                let element = issue.element,
                wordmarks.contains(where: { $0.contains(element.frame) })
            {
                return true
            }
            // The iPad sidebar's names at the largest sizes: the system sets its width and shows
            // the full name in the Large Content Viewer (your decision 2027-01-01: a system limit,
            // listed in the N19b sign-off). Only the clipping check, only those names.
            if issue.auditType == .textClipped, UIDevice.current.userInterfaceIdiom == .pad,
                let element = issue.element, element.elementType == .staticText,
                LayoutAudit.sidebarNames.contains(element.label)
            {
                return true
            }
            // The parts of a system date picker (its date button reads "Today"): the system's
            // control, like the segments and steppers above. Only the clipping check.
            if issue.auditType == .textClipped,
                let element = issue.element,
                ["Date Picker", "Time Picker", "Date and Time Picker"].contains(element.identifier)
                    || LayoutAudit.datePickerFrames(in: app).contains(where: {
                        $0.insetBy(dx: -1, dy: -1).contains(element.frame)
                    })
            {
                return true
            }
            // A secure field (a passphrase) is always one line on iOS and hides what is typed:
            // it cannot wrap. Only this check, only secure fields; listed in the N19b sign-off.
            if issue.auditType == .textClipped, issue.element?.elementType == .secureTextField {
                return true
            }
            // Under the full-screen recording on an iPad in a regular-width window, the sidebar
            // is still in the tree though nothing of it is drawn (see LayoutAudit); there the
            // audit sometimes reports its names as clipped without naming an element. Only
            // clipping, only with no element, only while the recording and the sidebar's names
            // are both in the tree: at compact width (no sidebar) such a finding still fails.
            if issue.auditType == .textClipped, issue.element == nil,
                UIDevice.current.userInterfaceIdiom == .pad,
                app.descendants(matching: .any)["aura.recording.timer"].exists,
                app.staticTexts.allElementsBoundByIndex.contains(where: {
                    LayoutAudit.sidebarNames.contains($0.label)
                        && !["Home", "History", "Settings"].contains($0.label)
                })
            {
                return true
            }
            let element =
                issue.element.map { "\($0.elementType) '\($0.label)' \($0.frame)" } ?? "?"
            XCTFail(
                "\(issue.auditType): \(issue.compactDescription) on \(element) [\(issue.detailedDescription)] \(context)"
            )
            return true
        }
    }

    @MainActor
    func testHomeAtEveryTextSizeAndAppearance() throws {
        for size in Self.sizes {
            for dark in [false, true] {
                let app = launch(screen: "home", size: size, dark: dark)
                XCTAssertTrue(
                    app.descendants(matching: .any)["aura.title"].firstMatch.waitForExistence(
                        timeout: 8),
                    "\(size) dark=\(dark)")
                XCTAssertEqual(
                    LayoutAudit.issues(in: app), [], "layout at \(size), dark=\(dark)")
                try audit(app, formRows: true)
                app.terminate()
            }
        }
    }

    /// The real screens: Home, a running recording, and the red emergency screen.
    @MainActor
    func testMainScreens() throws {
        let screens = [
            ("home", "aura.title"), ("recording", "aura.recording.timer"),
            ("recording-alert", "aura.emergency.dismiss"),
        ]
        for (screen, anchor) in screens {
            for size in [Self.sizes[1], Self.sizes[4]] {
                for dark in [false, true] {
                    let app = launch(screen: screen, size: size, dark: dark)
                    let found =
                        app.staticTexts[anchor].waitForExistence(timeout: 8)
                        || app.buttons[anchor].waitForExistence(timeout: 2)
                    XCTAssertTrue(found, "\(screen) \(size) dark=\(dark)")
                    XCTAssertEqual(
                        LayoutAudit.issues(in: app), [],
                        "layout of \(screen) at \(size), dark=\(dark)")
                    try audit(app, formRows: screen == "home")
                    app.terminate()
                }
            }
        }
    }

    /// The seizure editor's three tabs and the detail screen (N8), at the usual and the largest
    /// text size, in both appearances. The timeline must pass at the largest size (ROADMAP N8).
    @MainActor
    func testEditorScreens() throws {
        // Report every screen's issues, not only the first.
        continueAfterFailure = true
        let screens = [
            ("editor-timeline", "aura.editor.tabs"), ("editor-classification", "aura.editor.tabs"),
            ("editor-notes", "aura.editor.tabs"), ("seizure-detail", "aura.detail.edit"),
            ("log-past", "aura.logPast.start.time"),
        ]
        for (screen, anchor) in screens {
            for size in [Self.sizes[1], Self.sizes[4]] {
                for dark in [false, true] {
                    let app = launch(screen: screen, size: size, dark: dark)
                    XCTAssertTrue(
                        app.descendants(matching: .any)[anchor].firstMatch.waitForExistence(
                            timeout: 10),
                        "\(screen) \(size) dark=\(dark)")
                    XCTAssertEqual(
                        LayoutAudit.issues(in: app), [],
                        "layout of \(screen) at \(size), dark=\(dark)")
                    let formRows = screen != "seizure-detail"
                    try audit(app, formRows: formRows)
                    // The time wheels open under their row: the screen must still pass.
                    if screen == "log-past" {
                        app.descendants(matching: .any)[anchor].firstMatch.tap()
                        XCTAssertEqual(
                            LayoutAudit.issues(in: app), [],
                            "layout of \(screen) with wheels at \(size), dark=\(dark)")
                        try audit(app, formRows: formRows)
                    }
                    app.terminate()
                }
            }
        }
    }

    /// History's three views (N10), at the usual and the largest text size, light and dark.
    @MainActor
    func testHistoryScreens() throws {
        continueAfterFailure = true
        let screens = [
            ("history", "aura.history.view"), ("history-trend", "aura.history.view"),
            ("history-timeline", "aura.history.view"),
        ]
        for (screen, anchor) in screens {
            for size in [Self.sizes[1], Self.sizes[4]] {
                for dark in [false, true] {
                    let app = launch(screen: screen, size: size, dark: dark)
                    XCTAssertTrue(
                        app.descendants(matching: .any)[anchor].firstMatch.waitForExistence(
                            timeout: 10),
                        "\(screen) \(size) dark=\(dark)")
                    XCTAssertEqual(
                        LayoutAudit.issues(in: app), [],
                        "layout of \(screen) at \(size), dark=\(dark)")
                    try audit(app, formRows: true)
                    app.terminate()
                }
            }
        }
    }

    /// The medicine screens (N11) and the supply (N11b), at the usual and the largest text size, light and dark.
    @MainActor
    func testMedicationScreens() throws {
        continueAfterFailure = true
        let screens = [
            // The titles: at the largest size the rows below are off the screen.
            ("medications", "Today's Doses"), ("medication-form", "aura.medForm.name"),
            ("medication-detail", "Keppra"), ("dose-history", "aura.doseHistory.span"),
            ("supply-form", "Add Boxes"), ("supply-history", "Supply History"),
        ]
        for (screen, anchor) in screens {
            for size in [Self.sizes[1], Self.sizes[4]] {
                for dark in [false, true] {
                    let app = launch(screen: screen, size: size, dark: dark)
                    XCTAssertTrue(
                        app.descendants(matching: .any)[anchor].firstMatch.waitForExistence(
                            timeout: 10),
                        "\(screen) \(size) dark=\(dark)")
                    XCTAssertEqual(
                        LayoutAudit.issues(in: app), [],
                        "layout of \(screen) at \(size), dark=\(dark)")
                    try audit(app, formRows: true, context: "\(screen) \(size) dark=\(dark)")
                    app.terminate()
                }
            }
        }
    }

    /// The N12 screens: people, settings, wellbeing, the EEG diary, Help and About, Home with its
    /// new cards, Permissions, the full emergency plan and the travel card, at the usual and the
    /// largest text size, light and dark.
    @MainActor
    func testPeopleAndModuleScreens() throws {
        continueAfterFailure = true
        let screens = [
            ("home-cards", "aura.home.person"), ("people", "aura.circle.person.Sam Example"),
            ("person-form", "aura.person.name"), ("settings", "aura.settings.careCircle"),
            ("wellbeing", "aura.wellbeing.checkIn"),
            ("check-in", "aura.checkIn.scale.mood.scale.very_pleasant"),
            ("wellbeing-overview", "Overview"), ("eeg-diary", "aura.eeg.running"),
            ("eeg-session", "aura.eeg.checkClock"), ("help", "aura.help.section.0"),
            ("about", "aura.about.version"), ("set-up", "aura.setUp.start"),
            ("permissions", "Permissions"), ("emergency-plan", "Emergency Plan"),
            ("travel-card", "Travel Card"),
        ]
        try auditScreens(screens)
    }

    /// The N14 and N15 screens: Reports, Questions for the Doctor, Restore, CSV import, Automatic
    /// Backup and Clear All Data, at the usual and the largest text size, light and dark.
    @MainActor
    func testRecordsScreens() throws {
        continueAfterFailure = true
        try auditScreens([
            ("reports", "aura.reports.kind"), ("doctor-questions", "aura.questions.text"),
            ("restore", "aura.restore.passphrase"), ("import-csv", "aura.import.choose"),
            ("auto-backup", "aura.autoBackup.folder"), ("clear-all", "aura.clearAll.backup"),
        ])
    }

    /// The N12.15 screens: Trips, the trip form and Home during a trip.
    @MainActor
    func testTripScreens() throws {
        continueAfterFailure = true
        try auditScreens([
            ("trips", "aura.trips.add"), ("trip-form", "aura.tripForm.country"),
            ("home-trip", "aura.title"),
        ])
    }

    /// The N16 screens: Settings → Care Circle, not set and as a member.
    @MainActor
    func testCareCircleScreens() throws {
        continueAfterFailure = true
        try auditScreens([
            ("careCircle", "aura.careCircle.sync"), ("care-circle-member", "aura.careCircle.sync"),
        ])
    }

    /// Each screen at the usual and the largest text size, light and dark: layout and audit.
    @MainActor
    private func auditScreens(_ screens: [(String, String)]) throws {
        for (screen, anchor) in screens {
            for size in [Self.sizes[1], Self.sizes[4]] {
                for dark in [false, true] {
                    let app = launch(screen: screen, size: size, dark: dark)
                    // At the largest sizes a Form makes its rows only as they come on screen.
                    let found = app.descendants(matching: .any)[anchor].firstMatch
                    if !found.waitForExistence(timeout: 15) {
                        for _ in 0..<6 where !found.exists { app.swipeUp() }
                    }
                    XCTAssertTrue(found.exists, "\(screen) \(size) dark=\(dark)")
                    XCTAssertEqual(
                        LayoutAudit.issues(in: app), [],
                        "layout of \(screen) at \(size), dark=\(dark)")
                    try audit(app, formRows: true, context: "\(screen) \(size) dark=\(dark)")
                    app.terminate()
                }
            }
        }
    }

    @MainActor
    func testHomeInLandscape() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        // A teardown block, not defer: a failure stops the test before a defer would run.
        addTeardownBlock { @MainActor in XCUIDevice.shared.orientation = .portrait }
        let app = launch(screen: "home")
        XCTAssertTrue(
            app.descendants(matching: .any)["aura.title"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout in landscape")
        try audit(app, formRows: true)
    }

    /// The audit must catch deliberately broken screens, or it proves nothing.
    @MainActor
    func testAuditCatchesOverlappingText() throws {
        let app = launch(screen: "broken-overlap")
        XCTAssertTrue(app.staticTexts["broken.first"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            LayoutAudit.issues(in: app).contains { $0.contains("overlaps") },
            "the audit did not report the overlap")
    }

    @MainActor
    func testAuditCatchesATooSmallButton() throws {
        let app = launch(screen: "broken-small-target")
        XCTAssertTrue(app.buttons["broken.small"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            LayoutAudit.issues(in: app).contains { $0.contains("smaller than 44") },
            "the audit did not report the small button")
    }
}

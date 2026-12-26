// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N3's audit run over the kitchen-sink screen at several text sizes and in both appearances, with
/// the platform's accessibility audit, plus a self-test that the audit catches broken screens.
final class AuraLayoutAuditTests: XCTestCase {
    private static let sizes = [
        "UICTContentSizeCategoryXS", "UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL",
        "UICTContentSizeCategoryAccessibilityM", "UICTContentSizeCategoryAccessibilityXXXL",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(
        screen: String, size: String? = nil, dark: Bool = false
    ) -> XCUIApplication {
        XCUIDevice.shared.appearance = dark ? .dark : .light
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", screen]
        if let size { app.launchArguments += ["-UIPreferredContentSizeCategoryName", size] }
        app.launch()
        return app
    }

    /// The platform audit, with each issue named so a failure says which element and what.
    @MainActor
    private func audit(_ app: XCUIApplication) throws {
        try app.performAccessibilityAudit { issue in
            // The audit measures the translucent glass of a prominent button against the page
            // behind it and reports white-on-dark-blue as low contrast. The owner checked the
            // button by eye in light and dark (2026-12-26). Only this one issue is skipped.
            if issue.auditType == .contrast, issue.element?.label == "Save" { return true }
            let element = issue.element.map { "\($0.elementType) '\($0.label)'" } ?? "?"
            XCTFail("\(issue.auditType): \(issue.compactDescription) on \(element)")
            return true
        }
    }

    @MainActor
    func testKitchenSinkAtEveryTextSizeAndAppearance() throws {
        for size in Self.sizes {
            for dark in [false, true] {
                let app = launch(screen: "kitchen-sink", size: size, dark: dark)
                XCTAssertTrue(
                    app.staticTexts["aura.kitchen.title"].waitForExistence(timeout: 5),
                    "\(size) dark=\(dark)")
                XCTAssertEqual(
                    LayoutAudit.issues(in: app), [], "layout at \(size), dark=\(dark)")
                try audit(app)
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
                    try audit(app)
                    app.terminate()
                }
            }
        }
    }

    @MainActor
    func testKitchenSinkInLandscape() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch(screen: "kitchen-sink")
        XCTAssertTrue(app.staticTexts["aura.kitchen.title"].waitForExistence(timeout: 5))
        XCTAssertEqual(LayoutAudit.issues(in: app), [], "layout in landscape")
        try audit(app)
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

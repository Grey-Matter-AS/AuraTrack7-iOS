// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

final class AuraTrack7UITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTitleIsShownAndPassesAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-lock-off"]
        app.launch()

        let title = app.staticTexts["aura.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "AuraTrack7")

        try app.performAccessibilityAudit()
    }
}

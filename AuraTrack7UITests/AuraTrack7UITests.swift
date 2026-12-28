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

        let title = app.descendants(matching: .any)["aura.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "AuraTrack7")

        // The wordmark is the brand's logo: it grows with the text size up to xxxLarge so the
        // name stays on one line, which the audit reports as "partially" on its letters. Only
        // inside the wordmark, only that check; it is read out whole ("AuraTrack7").
        let wordmark = title.frame.insetBy(dx: -2, dy: -6)
        try app.performAccessibilityAudit { issue in
            issue.auditType == .dynamicType
                && issue.compactDescription.contains("partially")
                && (issue.element.map { wordmark.contains($0.frame) } ?? false)
        }
    }
}

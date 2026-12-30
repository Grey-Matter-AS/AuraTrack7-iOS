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

        // Only "partially" Dynamic Type is skipped: the wordmark grows up to xxxLarge so the name
        // stays on one line, and Home is a grouped list, whose row text the audit reports as
        // "partially" although it grows (AuraLayoutAuditTests checks Home at every size).
        // Contrast without an element, with a tab bar on screen, is the tab bar's glass measured
        // against what scrolls behind it, as in AuraLayoutAuditTests (listed in N10-signoff.md).
        // The same for text where it meets the tab bar: the page scrolls under its glass.
        let tabBar = app.tabBars.firstMatch.exists
        let tabBarFrame = tabBar ? app.tabBars.firstMatch.frame : .null
        try app.performAccessibilityAudit { issue in
            if (issue.auditType == .dynamicType && issue.compactDescription.contains("partially"))
                || (issue.auditType == .contrast && issue.element == nil && tabBar)
                || (issue.auditType == .contrast
                    && (issue.element.map { tabBarFrame.intersects($0.frame) } ?? false))
            {
                return true
            }
            let element = issue.element.map { "\($0.elementType) '\($0.label)'" } ?? "?"
            XCTFail("\(issue.compactDescription) on \(element) [\(issue.detailedDescription)]")
            return true
        }
    }
}

import XCTest

final class AuraTrack7UITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testTitleIsShownAndPassesAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launch()

        let title = app.staticTexts["aura.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "AuraTrack7")

        try app.performAccessibilityAudit()
    }
}

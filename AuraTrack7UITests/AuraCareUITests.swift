// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N16c on the preview store (no network, fake data): a person's form in a Care Circle offers
/// Set Up Care; it first asks who uses this device; with the person themselves on it and consent
/// answered, Save sets up care and the consent switch shows.
final class AuraCareUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", "care-person"]
        app.launch()
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func tap(_ app: XCUIApplication, _ item: XCUIElement) {
        _ = item.waitForExistence(timeout: 5)
        for _ in 0..<12 where !(item.exists && item.isHittable) { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 3), "not found:\n\(app.debugDescription)")
        item.tap()
    }

    /// Set Up Care: Belongs To first, then Save; the consent switch then shows.
    @MainActor
    func testSettingUpCare() throws {
        let app = launch()
        tap(app, element(app, "aura.care.setUp"))
        let save = element(app, "aura.care.setUp.save")
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertFalse(save.isEnabled)
        tap(app, element(app, "aura.care.setUp.whoUses"))
        tap(app, app.buttons["Sam Example's Own"].firstMatch)
        tap(app, element(app, "aura.belongsTo.save"))
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        // Consent has no default: Save waits for Yes or No.
        XCTAssertFalse(save.isEnabled)
        tap(app, app.buttons["Yes"].firstMatch)
        tap(app, save)
        XCTAssertTrue(element(app, "aura.care.canConsent").waitForExistence(timeout: 10))
    }
}

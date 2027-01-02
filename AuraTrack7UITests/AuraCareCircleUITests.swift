// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N16 on the preview store (no network, fake data): making a Care Circle, Add a Device showing
/// its code and PIN, and the Update screen's file and QR code actions.
final class AuraCareCircleUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ screen: String, anchor: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", screen]
        app.launch()
        XCTAssertTrue(element(app, anchor).waitForExistence(timeout: 15))
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func tap(_ app: XCUIApplication, _ item: XCUIElement) {
        _ = item.waitForExistence(timeout: 3)
        for _ in 0..<12 where !(item.exists && item.isHittable) { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 3), "not found:\n\(app.debugDescription)")
        item.tap()
    }

    /// There is always a Care Circle (D-35): the page lists this device and Sync Now, with no
    /// Make a Care Circle step.
    @MainActor
    func testTheCareCirclePageListsThisDevice() throws {
        let app = launch("careCircle", anchor: "aura.careCircle.sync")
        XCTAssertTrue(element(app, "aura.circle.summary").exists)
        XCTAssertTrue(element(app, "aura.careCircle.device").exists)
        XCTAssertFalse(element(app, "aura.careCircle.create").exists)
    }

    /// Add a Device shows a six-digit PIN with the code.
    @MainActor
    func testAddADeviceShowsAPin() throws {
        let app = launch("care-circle-member", anchor: "aura.careCircle.sync")
        tap(app, element(app, "aura.careCircle.add"))
        // Who will use it comes first, then the code.
        tap(app, element(app, "aura.addDevice.person"))
        tap(app, app.buttons["Sam Example"].firstMatch)
        tap(app, element(app, "aura.addDevice.show"))
        let pin = element(app, "aura.addDevice.pin")
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        XCTAssertEqual(pin.label.filter(\.isNumber).count, 6)
    }

    /// The Update screen makes a file to share and shows QR codes.
    @MainActor
    func testUpdateByFileAndCodes() throws {
        let app = launch("care-circle-member", anchor: "aura.careCircle.sync")
        tap(app, element(app, "aura.careCircle.update"))
        tap(app, element(app, "aura.update.makeFile"))
        XCTAssertTrue(element(app, "aura.update.share").waitForExistence(timeout: 10))
        tap(app, element(app, "aura.update.showCodes"))
        // As many codes as the records need; the fake data may need more than one.
        // The code's own label ("Update code 1 of 4"), or the page count under it.
        let first = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH '1 of ' OR label CONTAINS 'code 1 of '")
        ).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
    }

    /// A Care Circle of this device alone offers Join a Care Circle, and nothing to leave.
    @MainActor
    func testACircleOfOneOffersJoinNotLeave() throws {
        let app = launch("care-circle-member", anchor: "aura.careCircle.sync")
        tap(app, element(app, "aura.careCircle.join"))
        XCTAssertFalse(element(app, "aura.careCircle.leave").exists)
    }
}

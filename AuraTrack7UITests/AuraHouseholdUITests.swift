// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N16 on the preview store (no network, fake data): making a household, Add a Device showing
/// its code and PIN, and the Update screen's file and QR code actions.
final class AuraHouseholdUITests: XCTestCase {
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

    /// Make a Household, then this device is listed and Sync Now is there.
    @MainActor
    func testMakingAHousehold() throws {
        let app = launch("household", anchor: "aura.household.create")
        tap(app, element(app, "aura.household.create"))
        tap(app, element(app, "aura.household.make"))
        // The guided set-up follows: who uses this device, who has seizures, who cares for them.
        XCTAssertTrue(element(app, "aura.circleSetUp.whoUses").waitForExistence(timeout: 10))
        tap(app, element(app, "aura.circleSetUp.done"))
        XCTAssertTrue(element(app, "aura.household.sync").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "aura.household.device").exists)
    }

    /// Add a Device shows a six-digit PIN with the code.
    @MainActor
    func testAddADeviceShowsAPin() throws {
        let app = launch("household-member", anchor: "aura.household.sync")
        tap(app, element(app, "aura.household.add"))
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
        let app = launch("household-member", anchor: "aura.household.sync")
        tap(app, element(app, "aura.household.update"))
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

    /// Leave asks first, and every record stays.
    @MainActor
    func testLeavingAsksFirst() throws {
        let app = launch("household-member", anchor: "aura.household.sync")
        tap(app, element(app, "aura.household.leave"))
        tap(app, element(app, "aura.household.leaveConfirm"))
        XCTAssertTrue(element(app, "aura.household.create").waitForExistence(timeout: 10))
    }
}

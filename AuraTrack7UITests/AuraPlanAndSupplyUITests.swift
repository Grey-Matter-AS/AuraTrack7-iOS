// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N12b and N11b on the preview store with fake people and medications: the Permissions page,
/// the emergency plan's Lock Screen switch and the travel card, and the medication supply (3
/// unopened boxes and an opened one, count again, the history).
final class AuraPlanAndSupplyUITests: XCTestCase {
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
    private func matching(_ app: XCUIApplication, _ format: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
    }

    /// Scrolls until the item is on the screen: a List makes rows only near the visible part.
    @MainActor
    private func tap(_ app: XCUIApplication, _ item: XCUIElement) {
        _ = item.waitForExistence(timeout: 3)
        for _ in 0..<12 where !(item.exists && item.isHittable) { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 3), "not found:\n\(app.debugDescription)")
        item.tap()
    }

    @MainActor
    private func type(_ app: XCUIApplication, _ id: String, _ text: String) {
        let field = element(app, id)
        tap(app, field)
        field.typeText(text)
    }

    // MARK: Permissions (X-119)

    /// Settings → Permissions lists every permission the app asks for.
    @MainActor
    func testThePermissionsPageListsEveryPermission() throws {
        let app = launch("settings", anchor: "aura.settings.careCircle")
        tap(app, element(app, "aura.settings.permissions"))
        for id in [
            "notifications", "timeSensitive", "criticalAlerts", "location", "camera", "microphone",
            "health",
        ] {
            let row = element(app, "aura.permissions.\(id)")
            for _ in 0..<6 where !row.exists { app.swipeUp() }
            XCTAssertTrue(row.waitForExistence(timeout: 5), id)
        }
    }

    // MARK: Emergency plan (N12.13, N12.14)

    /// First Aid on the Lock Screen is off until turned on (D-26).
    @MainActor
    func testTheLockScreenSwitchIsOffByDefault() throws {
        let app = launch("settings", anchor: "aura.settings.plan")
        tap(app, element(app, "aura.settings.plan"))
        let toggle = app.switches["aura.plan.lockScreen"].firstMatch
        for _ in 0..<10 where !toggle.exists { app.swipeUp() }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    /// The travel card opens from Settings → Emergency Plan with the local number to call.
    @MainActor
    func testTheTravelCardOpens() throws {
        let app = launch("settings", anchor: "aura.settings.plan")
        tap(app, element(app, "aura.settings.plan"))
        tap(app, element(app, "aura.plan.travelCard"))
        XCTAssertTrue(element(app, "aura.travel.call").waitForExistence(timeout: 10))
    }

    // MARK: Supply (N11b)

    /// 3 unopened boxes of 100 and an opened box with 50 left: 350 tablets.
    @MainActor
    private func setUpSupply(_ app: XCUIApplication) {
        tap(
            app,
            matching(
                app, "identifier BEGINSWITH 'aura.meds.medicine.' AND label CONTAINS 'Keppra'"))
        tap(app, element(app, "aura.supply.start"))
        type(app, "aura.supply.strength", "500")
        type(app, "aura.supply.perBox", "100")
        let more = app.buttons["aura.supply.unopened-Increment"].firstMatch
        tap(app, more)
        more.tap()
        // The switch itself: a tap in the middle of the row does not turn a toggle.
        tap(app, app.switches["aura.supply.opened"].switches.firstMatch)
        type(app, "aura.supply.left", "50")
        element(app, "aura.supply.save").tap()
    }

    @MainActor
    func testSetUpASupplyWithSeveralBoxesAndAnOpenedOne() throws {
        let app = launch("medications", anchor: "aura.meds.add")
        setUpSupply(app)
        XCTAssertTrue(
            matching(
                app, "identifier == 'aura.supply.summary' AND label CONTAINS '350 tablets'"
            ).waitForExistence(timeout: 10))
    }

    /// Count Again sets the number now; the history lists it and can change it.
    @MainActor
    func testCountAgainAndTheHistory() throws {
        let app = launch("medications", anchor: "aura.meds.add")
        setUpSupply(app)
        tap(app, element(app, "aura.supply.count"))
        type(app, "aura.supply.countNow", "80")
        element(app, "aura.supply.save").tap()
        XCTAssertTrue(
            matching(
                app, "identifier == 'aura.supply.summary' AND label CONTAINS '80 tablets'"
            ).waitForExistence(timeout: 10))
        tap(app, element(app, "aura.supply.history"))
        XCTAssertTrue(matching(app, "label CONTAINS 'Counted'").waitForExistence(timeout: 5))
        XCTAssertTrue(matching(app, "label CONTAINS 'Box Added'").exists)
    }
}

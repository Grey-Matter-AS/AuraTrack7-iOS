// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// People, settings, wellbeing, the EEG diary and Help (N12) on the preview store with fake
/// people: Sam Example and Kim Example, wellbeing and the EEG diary on for Sam, a running session.
final class AuraPeopleUITests: XCTestCase {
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
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        item.tap()
    }

    /// Add a person; they are listed (F-601).
    @MainActor
    func testAddAPerson() throws {
        let app = launch("people", anchor: "aura.people.add")
        element(app, "aura.people.add").tap()
        let name = element(app, "aura.person.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Robin Example")
        element(app, "aura.person.save").tap()
        XCTAssertTrue(element(app, "aura.people.person.Robin Example").waitForExistence(timeout: 5))
    }

    /// Switch the person on Home; the switcher names them (F-111).
    @MainActor
    func testSwitchThePerson() throws {
        let app = launch("home-cards", anchor: "aura.home.person")
        XCTAssertTrue(matching(app, "label CONTAINS 'Sam Example'").exists)
        element(app, "aura.home.person").tap()
        let kim = app.buttons["Kim Example"]
        XCTAssertTrue(kim.waitForExistence(timeout: 5))
        kim.tap()
        XCTAssertTrue(
            matching(app, "identifier == 'aura.home.person' AND label CONTAINS 'Kim Example'")
                .waitForExistence(timeout: 5))
    }

    /// Change the alert time, then back to the usual plan (F-602).
    @MainActor
    func testChangeTheAlertTimeAndReset() throws {
        let app = launch("settings", anchor: "aura.settings.plan")
        element(app, "aura.settings.plan").tap()
        XCTAssertTrue(element(app, "aura.settings.alertMinutes").waitForExistence(timeout: 5))
        app.buttons["aura.settings.alertMinutes-Increment"].tap()
        XCTAssertTrue(
            matching(app, "label CONTAINS 'Alert After 6 Minutes'").waitForExistence(timeout: 5))
        tap(app, element(app, "aura.settings.resetPlan"))
        let confirm = element(app, "aura.settings.resetPlanConfirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(
            matching(app, "label CONTAINS 'Alert After 5 Minutes'").waitForExistence(timeout: 5))
    }

    /// A check-in is saved, and the overview counts the days (F-551, F-553).
    @MainActor
    func testACheckInAndTheOverview() throws {
        let app = launch("wellbeing", anchor: "aura.wellbeing.checkIn")
        element(app, "aura.wellbeing.checkIn").tap()
        let save = element(app, "aura.checkIn.save")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
        element(app, "aura.wellbeing.overview").tap()
        XCTAssertTrue(
            matching(app, "label CONTAINS 'Days with a check-in: 3'").waitForExistence(timeout: 5))
        // The footer is made only once the list has scrolled to it.
        let footer = matching(app, "label CONTAINS 'It does not show what caused what'")
        for _ in 0..<8 where !footer.exists { app.swipeUp() }
        XCTAssertTrue(footer.exists)
    }

    /// In a running session: stop the activity, start another; the seizure is in the diary
    /// (F-582, F-583, F-214).
    @MainActor
    func testAnEegSessionWithAnActivity() throws {
        let app = launch("eeg-session", anchor: "aura.eeg.stopActivity")
        XCTAssertTrue(matching(app, "label BEGINSWITH 'Seizure'").exists)
        element(app, "aura.eeg.stopActivity").tap()
        let start = element(app, "aura.eeg.startActivity")
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let save = element(app, "aura.eegActivity.save")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(element(app, "aura.eeg.stopActivity").waitForExistence(timeout: 5))
    }

    /// Help opens a section (F-901).
    @MainActor
    func testHelpOpens() throws {
        let app = launch("help", anchor: "aura.help.section.1")
        element(app, "aura.help.section.1").tap()
        XCTAssertTrue(
            matching(app, "label CONTAINS 'Tap Start Timer when it begins'").waitForExistence(
                timeout: 5))
    }

    /// The set-up wizard from the welcome to the end; Next on each page (12.9).
    @MainActor
    func testTheSetUpWizardRunsToTheEnd() throws {
        let app = launch("set-up", anchor: "aura.setUp.start")
        let start = element(app, "aura.setUp.start")
        XCTAssertTrue(
            start.wait(for: \.isEnabled, toEqual: true, timeout: 5),
            "Get Started waits for the details")
        start.tap()
        let name = element(app, "aura.setUp.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Sam Example", "filled with what is stored")
        // Person, recorder, plan, modules, what the doctor said, permissions, safety.
        for _ in 0..<7 {
            let next = app.buttons["aura.setUp.next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        XCTAssertTrue(
            element(app, "aura.setUp.done").waitForExistence(timeout: 5),
            "not found:\n\(app.debugDescription)")
    }

    /// Settings → Set Up Again asks first: change this person's set-up, or add a new person.
    @MainActor
    func testSetUpAgainAsksFirst() throws {
        let app = launch("settings", anchor: "aura.settings.people")
        tap(app, element(app, "aura.settings.setUp"))
        XCTAssertTrue(element(app, "aura.settings.setUpChange").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "aura.settings.setUpAdd").exists)
    }
}

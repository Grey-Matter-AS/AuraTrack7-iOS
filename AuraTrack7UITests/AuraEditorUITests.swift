// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The seizure editor and logging (N8, F-301 to F-313), on Home's in-memory store with fake data.
final class AuraEditorUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchHome() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", "home"]
        app.launch()
        XCTAssertTrue(
            app.descendants(matching: .any)["aura.title"].firstMatch.waitForExistence(timeout: 8))
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    /// Log a past seizure, the editor opens; add a symptom; Review; Save. The seizure is then
    /// complete, so Home no longer asks for its details.
    @MainActor
    func testLogPastThenAddDetailsAndSave() throws {
        let app = launchHome()
        let cards = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'aura.home.addDetails.'"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 8))
        let waitingBefore = cards.count
        app.buttons["Log a Past Seizure"].firstMatch.tap()
        // The seizure after the aura, 2 min 10 s, on the wheels; the total follows.
        let afterAura = element(app, "aura.logPast.afterAura")
        XCTAssertTrue(afterAura.waitForExistence(timeout: 5))
        afterAura.tap()
        wheel(app, "aura.logPast.afterAura.minutes").adjust(toPickerWheelValue: "02")
        wheel(app, "aura.logPast.afterAura.seconds").adjust(toPickerWheelValue: "10")
        // On an iPad's form sheet the open wheels push the total below the fold, and a Form
        // makes its rows only when they come on screen.
        let total = element(app, "aura.logPast.total")
        for _ in 0..<4 where !total.exists { app.swipeUp() }
        XCTAssertTrue(total.label.contains("00:02:10"))
        element(app, "aura.logPast.save").tap()

        // The editor opens on Classification, then goes on to the timeline.
        XCTAssertTrue(element(app, "aura.editor.tabs").waitForExistence(timeout: 8))
        let next = element(app, "aura.editor.continue")
        for _ in 0..<6 where !(next.exists && next.isHittable) { app.swipeUp() }
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        // A Form makes its rows as they come on screen: scroll until the button is there.
        let add = element(app, "aura.editor.add.seizure")
        for _ in 0..<6 where !(add.exists && add.isHittable) { app.swipeUp() }
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        // Search for it: the list is long, and a row far down exists before it can be tapped.
        let symptom = element(app, "aura.symptom.symptom.face_and_mouth.tongue_biting")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        search.typeText("tongue")
        let hittable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true"), object: symptom)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 5), .completed)
        symptom.tap()
        // A sign with a place asks where (here: where on the tongue); Done leaves it not chosen.
        let placeDone = element(app, "aura.place.done")
        if placeDone.waitForExistence(timeout: 3) { placeDone.tap() }

        // Review is in the toolbar's overflow menu (not the tab bar's More, under the sheet).
        app.buttons["TopOverflowBarButtonItem"].firstMatch.tapIfPresent()
        let review = app.buttons.matching(
            NSPredicate(format: "identifier == 'aura.editor.review' OR label == 'Review'")
        ).firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        review.tap()
        // The first sign carries the star; its card also reads its place on the body.
        let first = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@", "★ Tongue biting")
        ).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        element(app, "aura.review.save").tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["aura.title"].firstMatch.waitForExistence(timeout: 8))
        // The new seizure is complete: no new "Add Details" card.
        XCTAssertEqual(cards.count, waitingBefore)
    }

    /// A change, then Cancel: "Leave without saving?" Keep Editing stays; Leave closes.
    @MainActor
    func testLeavingWithChangesAsksFirst() throws {
        let app = launchHome()
        openFirstDetails(app)
        element(app, "aura.editor.tabs").buttons["Notes"].tap()
        let notes = element(app, "aura.editor.notes")
        XCTAssertTrue(notes.waitForExistence(timeout: 5))
        notes.tap()
        notes.typeText("Fake note")
        element(app, "aura.editor.cancel").tap()
        // iOS shows the question as a popover; tapping outside it keeps editing.
        XCTAssertTrue(app.buttons["Leave"].waitForExistence(timeout: 5))
        element(app, "PopoverDismissRegion").tap()
        XCTAssertTrue(element(app, "aura.editor.tabs").waitForExistence(timeout: 3))
        element(app, "aura.editor.cancel").tap()
        app.buttons["Leave"].firstMatch.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["aura.title"].firstMatch.waitForExistence(timeout: 8))
    }

    /// The classification answers decide which questions show and the ILAE 2025 type.
    @MainActor
    func testClassificationShowsTheType() throws {
        let app = launchHome()
        openFirstDetails(app)
        // The editor opens on Classification.
        let picker = element(app, "aura.editor.class")
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        app.buttons["Generalized"].firstMatch.tap()
        XCTAssertTrue(element(app, "aura.editor.kind").waitForExistence(timeout: 5))
        XCTAssertTrue(
            element(app, "aura.editor.ilaeResult").label.contains("Generalized seizure"))
    }

    /// Between seizures: a symptom, saved, then listed on Home.
    @MainActor
    func testBetweenSeizuresEntry() throws {
        let app = launchHome()
        app.buttons["Add Between-Seizure Note"].firstMatch.tap()
        let addSymptom = element(app, "aura.between.symptom")
        XCTAssertTrue(addSymptom.waitForExistence(timeout: 8))
        addSymptom.tap()
        let symptom = element(app, "aura.symptom.symptom.small_twitching.single_muscle_jerks")
        XCTAssertTrue(symptom.waitForExistence(timeout: 5))
        symptom.tap()
        element(app, "aura.between.save").tap()
        // Home is a list: the section is made once it is scrolled to.
        let section = app.staticTexts["Between Seizures"]
        XCTAssertTrue(
            app.buttons["Add Between-Seizure Note"].firstMatch.waitForExistence(timeout: 8))
        for _ in 0..<10 where !section.exists { app.swipeUp() }
        XCTAssertTrue(section.exists)
    }

    /// A wheel of an HH:MM:SS picker, whether the identifier lands on the picker or the wheel.
    @MainActor
    private func wheel(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let found = element(app, id)
        XCTAssertTrue(found.waitForExistence(timeout: 5), id)
        return found.elementType == .pickerWheel ? found : found.pickerWheels.firstMatch
    }

    /// Home's preview store has seizures without details: open the first "Add Details".
    @MainActor
    private func openFirstDetails(_ app: XCUIApplication) {
        let card = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'aura.home.addDetails.'")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        card.tap()
        XCTAssertTrue(element(app, "aura.editor.tabs").waitForExistence(timeout: 8))
    }
}

extension XCUIElement {
    func tapIfPresent() {
        if waitForExistence(timeout: 1) && isHittable { tap() }
    }
}

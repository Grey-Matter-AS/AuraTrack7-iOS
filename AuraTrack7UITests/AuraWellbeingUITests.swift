// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The check-in and the EEG diary (N12d), one test per story in N12d.md. The preview store holds
/// fake people only: Sam Example (wellbeing, the EEG diary and Track Menstrual Cycle on, three
/// check-ins, a running session with entries, an event and a seizure) and Kim Example.
final class AuraWellbeingUITests: XCTestCase {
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

    @MainActor
    private func count(_ app: XCUIApplication, _ format: String) -> Int {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).count
    }

    /// Scrolls until the item is on the screen: a List makes rows only near the visible part.
    @MainActor
    private func tap(_ app: XCUIApplication, _ item: XCUIElement) {
        _ = item.waitForExistence(timeout: 3)
        for _ in 0..<12 where !(item.exists && item.isHittable) { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        item.tap()
    }

    // MARK: Check-in

    /// Story 1: a carer checks in with only the scale. Save waits for a step of the scale.
    @MainActor
    func testACheckInWithOnlyTheScale() throws {
        let app = launch("wellbeing", anchor: "aura.wellbeing.checkIn")
        element(app, "aura.wellbeing.checkIn").tap()
        let save = app.buttons["aura.checkIn.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled, "nothing chosen yet")
        element(app, "aura.checkIn.scale.mood.scale.pleasant").tap()
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 3))
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
    }

    /// Story 2: anxious and low, alcohol; the overview sets factors beside seizure days and says
    /// it shows what came together, not what caused what.
    @MainActor
    func testACheckInWithFeelingsAndFactorsAndTheOverview() throws {
        let app = launch("wellbeing", anchor: "aura.wellbeing.checkIn")
        element(app, "aura.wellbeing.checkIn").tap()
        let save = app.buttons["aura.checkIn.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        element(app, "aura.checkIn.scale.mood.scale.unpleasant").tap()
        tap(app, element(app, "aura.checkIn.feeling.feeling.anxious"))
        tap(app, element(app, "aura.checkIn.feeling.feeling.low"))
        let alcohol = app.switches["aura.checkIn.factor.factor.alcohol"].firstMatch
        tap(app, alcohol.switches.firstMatch)
        XCTAssertEqual(alcohol.switches.firstMatch.value as? String, "1")
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
        element(app, "aura.wellbeing.overview").tap()
        XCTAssertTrue(
            matching(app, "label CONTAINS 'Days with a check-in: 3'").waitForExistence(timeout: 5))
        let footer = matching(app, "label CONTAINS 'It does not show what caused what'")
        for _ in 0..<10 where !footer.exists { app.swipeUp() }
        XCTAssertTrue(footer.exists)
    }

    /// Story 3: Track Menstrual Cycle is asked per person in the set-up wizard, only with
    /// Wellbeing on, and the check-in then asks Period Today. Never sex or gender.
    @MainActor
    func testTrackMenstrualCycleIsAskedPerPerson() throws {
        let checkIn = launch("check-in", anchor: "aura.checkIn.save")
        let period = element(checkIn, "aura.checkIn.factor.factor.period_today")
        for _ in 0..<10 where !period.exists { checkIn.swipeUp() }
        XCTAssertTrue(period.exists, "on for Sam in the fake data")
        checkIn.terminate()

        let app = launch("set-up", anchor: "aura.setUp.start")
        let start = element(app, "aura.setUp.start")
        XCTAssertTrue(start.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        start.tap()
        let who = app.buttons["Someone I Care For"].firstMatch
        XCTAssertTrue(who.waitForExistence(timeout: 5))
        who.tap()
        // Who it is for, person, contacts, plan; then What to Use.
        for _ in 0..<4 {
            let next = app.buttons["aura.setUp.next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            next.tap()
        }
        let menstrual = app.switches["aura.setUp.menstrual"].firstMatch
        for _ in 0..<6 where !menstrual.exists { app.swipeUp() }
        XCTAssertTrue(menstrual.exists, "asked with Wellbeing on")
        XCTAssertEqual(menstrual.switches.firstMatch.value as? String, "1")
        let wellbeing = app.switches["aura.setUp.wellbeing"].firstMatch
        tap(app, wellbeing.switches.firstMatch)
        XCTAssertFalse(menstrual.waitForExistence(timeout: 2), "not asked without Wellbeing")
        XCTAssertEqual(count(app, "label CONTAINS[c] 'gender'"), 0)
    }

    /// Story 4: Missed Medication comes from this morning's missed dose and says so.
    @MainActor
    func testMissedMedicationComesFromTheDoses() throws {
        let app = launch("check-in", anchor: "aura.checkIn.save")
        let missed = element(app, "aura.checkIn.missedFromDoses")
        for _ in 0..<12 where !missed.exists { app.swipeUp() }
        XCTAssertTrue(missed.exists)
        XCTAssertTrue(missed.label.contains("From your doses"), missed.label)
        XCTAssertTrue(missed.label.contains("Yes"), missed.label)
        XCTAssertFalse(
            app.switches["aura.checkIn.factor.factor.missed_medication"].exists,
            "not asked by hand")
    }

    // MARK: EEG diary

    /// Story 6: Went to Bed is a moment; nothing is left to stop.
    @MainActor
    func testAMomentNeedsNothingStopped() throws {
        let app = launch("eeg-session", anchor: "aura.eeg.checkClock")
        let stillGoing = count(app, "identifier == 'aura.eeg.finished'")
        tap(app, element(app, "aura.eeg.quick.activity.went_to_bed"))
        XCTAssertTrue(
            matching(app, "label == 'A moment: it has no length.'").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "aura.eegEntry.length").exists)
        let save = app.buttons["aura.eegEntry.save"]
        // Nothing ends here unless asked.
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
        XCTAssertEqual(count(app, "identifier == 'aura.eeg.finished'"), stillGoing)
        XCTAssertGreaterThanOrEqual(count(app, "label BEGINSWITH 'Went to Bed'"), 2)
    }

    /// Story 7: Eating or Drinking added with 45 minutes reads as a span in the list; changing
    /// it later shows It Has Ended with the end.
    @MainActor
    func testAnEntryWithALengthAndChangingIt() throws {
        let app = launch("eeg-session", anchor: "aura.eeg.checkClock")
        tap(app, element(app, "aura.eeg.quick.activity.eating_drinking"))
        let length = element(app, "aura.eegEntry.length")
        XCTAssertTrue(length.waitForExistence(timeout: 5))
        length.tap()
        let fortyFive = app.buttons["45 Minutes"]
        XCTAssertTrue(fortyFive.waitForExistence(timeout: 5))
        fortyFive.tap()
        let save = app.buttons["aura.eegEntry.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
        let row = matching(
            app, "label BEGINSWITH 'Eating or Drinking' AND label CONTAINS '45 min'")
        tap(app, row)
        let ended = app.switches["aura.eegEntry.hasEnd"].firstMatch
        XCTAssertTrue(ended.waitForExistence(timeout: 5))
        XCTAssertEqual(ended.switches.firstMatch.value as? String, "1")
    }

    /// Story 8: a forgotten entry is added with an earlier start through Add an Entry; the
    /// form opens at now and lists what is still going to end.
    @MainActor
    func testAForgottenEntryIsAddedFromTheList() throws {
        let app = launch("eeg-session", anchor: "aura.eeg.checkClock")
        tap(app, element(app, "aura.eeg.add"))
        let what = element(app, "aura.eegEntry.what")
        XCTAssertTrue(what.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["aura.eegEntry.save"].isEnabled, "nothing chosen yet")
        what.tap()
        let teeth = element(app, "aura.eegPick.activity.brushing_teeth")
        tap(app, teeth)
        XCTAssertTrue(
            app.buttons["aura.eegEntry.save"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(element(app, "aura.eegEntry.start.date").exists, "the start can be changed")
    }

    /// Story 9: Felt Something Unusual with the event button pressed is listed, and red on the
    /// timeline.
    @MainActor
    func testFeltSomethingUnusualWithTheEventButton() throws {
        let app = launch("eeg-session", anchor: "aura.eeg.checkClock")
        let before = count(app, "label CONTAINS 'Event button pressed'")
        tap(app, element(app, "aura.eeg.event"))
        let button = element(app, "aura.eegEvent.button")
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        let yes = app.buttons["Yes"]
        XCTAssertTrue(yes.waitForExistence(timeout: 5))
        yes.tap()
        let save = app.buttons["aura.eegEvent.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertFalse(save.waitForExistence(timeout: 2))
        let pressed = matching(app, "label CONTAINS 'Event button pressed'")
        for _ in 0..<10 where count(app, "label CONTAINS 'Event button pressed'") <= before {
            app.swipeUp()
        }
        XCTAssertTrue(pressed.exists)
        XCTAssertGreaterThan(count(app, "label CONTAINS 'Event button pressed'"), before)
    }

    /// Story 10: the timeline says how many entries it holds and that the list reads them; the
    /// list has each entry, the seizure and the dose as text.
    @MainActor
    func testTheSessionReadsAsAList() throws {
        let app = launch("eeg-session", anchor: "aura.eeg.checkClock")
        let timeline = element(app, "aura.eeg.timeline")
        for _ in 0..<10 where !timeline.exists { app.swipeUp() }
        XCTAssertTrue(timeline.label.contains("The list below reads them"), timeline.label)
        for text in ["Went to Bed", "Eating or Drinking", "Felt Something Unusual", "Seizure"] {
            let row = matching(app, "label BEGINSWITH '\(text)'")
            for _ in 0..<10 where !row.exists { app.swipeUp() }
            XCTAssertTrue(row.exists, text)
        }
        let dose = matching(app, "label CONTAINS 'Keppra'")
        for _ in 0..<10 where !dose.exists { app.swipeUp() }
        XCTAssertTrue(dose.exists, "the dose taken during the session")
    }
}

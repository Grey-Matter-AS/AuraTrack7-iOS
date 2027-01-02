// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The Watch app (N9, N19b): Start, the phases a caregiver taps, the end; and a recording
/// cancelled only after asking. No iPhone is paired in the simulator, so nothing is sent; what is
/// shown on the Watch is checked. Fake data only.
final class AuraWatchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func launch() -> XCUIApplication {
        // The Watch app by its identifier: the runs install it before the tests.
        let app = XCUIApplication(bundleIdentifier: "eu.greymatter.auratrack7.watchkitapp")
        app.launch()
        // A recording left by an earlier test is closed, or cancelled after the question.
        let start = element(app, "aura.watch.start")
        let cancel = element(app, "aura.watch.cancel")
        let close = element(app, "aura.watch.close")
        let shown = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in start.exists || cancel.exists || close.exists },
            object: nil)
        _ = XCTWaiter().wait(for: [shown], timeout: 10)
        if close.exists { close.tap() }
        if cancel.exists {
            cancel.tap()
            let confirm = app.buttons["Cancel This Recording"].firstMatch
            if confirm.waitForExistence(timeout: 5) { confirm.tap() }
            if close.waitForExistence(timeout: 3) { close.tap() }
        }
        return app
    }

    /// Start, End Aura, End Seizure, Back to Usual Self, Close: every phase button is there in
    /// its turn, and Start comes back.
    @MainActor
    func testARecordingGoesThroughEveryPhase() throws {
        let app = launch()
        let start = element(app, "aura.watch.start")
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(element(app, "aura.watch.timer").waitForExistence(timeout: 5))
        let stop = element(app, "aura.watch.stop")
        if stop.exists {
            // Recorded by the person themself: one Stop (N9).
            stop.tap()
        } else {
            let endAura = element(app, "aura.watch.endAura")
            XCTAssertTrue(endAura.waitForExistence(timeout: 5))
            XCTAssertTrue(element(app, "aura.watch.endSeizure").exists)
            endAura.tap()
            let endSeizure = element(app, "aura.watch.endSeizure")
            XCTAssertTrue(endSeizure.waitForExistence(timeout: 5))
            endSeizure.tap()
            let back = element(app, "aura.watch.backToNormal")
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            back.tap()
        }
        let close = element(app, "aura.watch.close")
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }

    /// Cancel asks first (on the Watch the system's close stands for Keep Recording); Cancel
    /// This Recording then ends it and Start comes back.
    @MainActor
    func testCancelAsksFirst() throws {
        let app = launch()
        let start = element(app, "aura.watch.start")
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        let cancel = element(app, "aura.watch.cancel")
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        cancel.tap()
        let confirm = app.buttons["Cancel This Recording"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let close = element(app, "aura.watch.close")
        if close.waitForExistence(timeout: 3) { close.tap() }
        XCTAssertTrue(start.waitForExistence(timeout: 5))
    }

    /// The start screen says whom Start records for, and Settings says who the watch belongs
    /// to (D-35; set on the iPhone).
    @MainActor
    func testTheStartScreenSaysForWhomAndSettingsSaysWhoItBelongsTo() throws {
        let app = launch()
        XCTAssertTrue(element(app, "aura.watch.start").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, "aura.watch.forWhom").exists)
        let settings = element(app, "aura.watch.settings")
        for _ in 0..<4 where !settings.isHittable { app.swipeUp() }
        settings.tap()
        XCTAssertTrue(element(app, "aura.watch.settings.belongs").waitForExistence(timeout: 5))
    }
}

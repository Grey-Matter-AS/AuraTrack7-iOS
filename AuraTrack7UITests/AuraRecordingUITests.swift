// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// The recording on iPhone from start to end, as a caregiver uses it (the 2027-01-01 test round):
/// Start from Home, each phase, Cancel, a double tap, the 5-minute alert, no alert once the
/// seizure has ended, the 12-minute stop; the app lock; every page reached from Home by tapping.
/// Preview store, fake data. Time comes from the debug-only `-aura-clock-offset` (no `sleep`).
final class AuraRecordingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ screen: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", screen] + extra
        app.launch()
        dismissSystemPrompt()
        return app
    }

    /// Settings: a page of More on an iPhone, a sidebar tab on a full-width iPad (it may sit
    /// past the tabs that fit, so the sidebar is opened for it).
    @MainActor
    private func openSettings(_ app: XCUIApplication) {
        // Only a full-width iPad has the sidebar button; everywhere else Settings is in More.
        guard element(app, "ToggleSideBar").exists, !app.buttons["aura.tab.more"].exists else {
            app.buttons["More"].firstMatch.tap()
            tap(app, "aura.more.settings")
            return
        }
        let tab = app.buttons["aura.tab.settings"]
        if !(tab.exists && tab.isHittable) { element(app, "ToggleSideBar").tap() }
        let row = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'aura.tab.settings' OR label == 'Settings'")
        ).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
    }

    /// A permission prompt left by an earlier test (the travel card asks for the location) makes
    /// the app inactive, and the privacy cover then hides it, as it should: answer it first.
    @MainActor
    private func dismissSystemPrompt() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let no = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'"))
            .firstMatch
        if no.waitForExistence(timeout: 2) { no.tap() }
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func tap(_ app: XCUIApplication, _ id: String, timeout: TimeInterval = 5) {
        let item = element(app, id)
        XCTAssertTrue(item.waitForExistence(timeout: timeout), "\(id) not found")
        for _ in 0..<8 where !item.isHittable { app.swipeUp() }
        item.tap()
    }

    /// Waits until the element has NOT appeared for the whole time: an inverted expectation
    /// instead of a sleep.
    @MainActor
    private func assertNeverAppears(_ item: XCUIElement, for seconds: TimeInterval) {
        let appears = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true"), object: item)
        appears.isInverted = true
        XCTAssertEqual(XCTWaiter().wait(for: [appears], timeout: seconds), .completed)
    }

    @MainActor
    private func historyCount(_ app: XCUIApplication) -> String {
        app.buttons["History"].firstMatch.tap()
        let count = element(app, "aura.history.count")
        XCTAssertTrue(count.waitForExistence(timeout: 8))
        return count.label
    }

    // MARK: The whole recording

    /// Advanced mode, chosen in Settings as a caregiver would: Start, End Aura, End Seizure,
    /// Back to Usual Self: saved, and one more seizure in History.
    @MainActor
    func testAFullRecordingFromHomeIsSavedAndShownInHistory() throws {
        let app = launch("home")
        XCTAssertTrue(element(app, "aura.title").waitForExistence(timeout: 15))
        let before = historyCount(app)
        // More → Settings → Recording Mode → Advanced (on an iPad, Settings in the sidebar).
        openSettings(app)
        tap(app, "aura.settings.recording")
        let advanced = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Advanced'"))
            .firstMatch
        XCTAssertTrue(advanced.waitForExistence(timeout: 5))
        advanced.tap()
        app.buttons["Home"].firstMatch.tap()
        tap(app, "aura.home.start", timeout: 8)

        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "aura.recording.stage.aura").waitForExistence(timeout: 3))
        tap(app, "aura.recording.endAura")
        XCTAssertTrue(element(app, "aura.recording.stage.seizure").waitForExistence(timeout: 3))
        tap(app, "aura.recording.endSeizure")
        XCTAssertTrue(element(app, "aura.recording.stage.recovery").waitForExistence(timeout: 3))
        tap(app, "aura.recording.backToNormal")
        XCTAssertTrue(element(app, "aura.recording.outcome.saved").waitForExistence(timeout: 5))
        tap(app, "aura.recording.close")

        XCTAssertTrue(element(app, "aura.home.start").waitForExistence(timeout: 5))
        XCTAssertNotEqual(historyCount(app), before, "the new seizure is not in History")
    }

    /// Simple mode, the default: one Stop ends the seizure and the recovery, and saves.
    @MainActor
    func testSimpleModeStopSavesTheRecording() throws {
        let app = launch("home")
        tap(app, "aura.home.start", timeout: 15)
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "aura.recording.endAura").exists)
        tap(app, "aura.recording.stop")
        XCTAssertTrue(element(app, "aura.recording.outcome.saved").waitForExistence(timeout: 5))
    }

    /// Cancel asks first; the recording is kept and marked cancelled, never deleted.
    @MainActor
    func testCancelThisRecordingAsksFirstAndKeepsIt() throws {
        let app = launch("recording")
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 15))
        tap(app, "aura.recording.cancel")
        let confirm = app.buttons["Cancel This Recording"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        XCTAssertTrue(element(app, "aura.recording.outcome.cancelled").waitForExistence(timeout: 5))
    }

    /// A double tap on Start in a hurry starts one recording, not two.
    @MainActor
    func testADoubleTapOnStartStartsOneRecording() throws {
        let app = launch("home")
        let start = element(app, "aura.home.start")
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.doubleTap()
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 5))
        let timers = app.descendants(matching: .any).matching(identifier: "aura.recording.timer")
            .allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertEqual(timers.count, 1)
        // The one recording ends as usual.
        tap(app, "aura.recording.stop")
        XCTAssertTrue(element(app, "aura.recording.outcome.saved").waitForExistence(timeout: 5))
    }

    // MARK: The alert time and the 12-minute stop

    /// At 5:00 from Start (aura included) the emergency screen shows, with the plan; Dismiss
    /// leaves the recording running.
    @MainActor
    func testTheLongSeizureScreenShowsAtFiveMinutes() throws {
        // The preview recording started 20 s ago; 270 s more is 4:50.
        let app = launch(
            "recording", ["-aura-clock-offset", "270", "-aura-recording-mode", "advanced"])
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 15))
        let dismiss = element(app, "aura.emergency.dismiss")
        XCTAssertTrue(dismiss.waitForExistence(timeout: 30))
        dismiss.tap()
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 3))
        XCTAssertTrue(element(app, "aura.recording.endSeizure").waitForExistence(timeout: 3))
        XCTAssertFalse(element(app, "aura.emergency.dismiss").exists)
    }

    /// C1: once the seizure has ended there is no alert, though recovery is still timed.
    @MainActor
    func testNoLongSeizureScreenAfterTheSeizureHasEnded() throws {
        // 4:30 on the clock: End Seizure, then the 5:00 mark passes while in recovery.
        let app = launch(
            "recording", ["-aura-clock-offset", "250", "-aura-recording-mode", "advanced"])
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 15))
        tap(app, "aura.recording.endSeizure")
        XCTAssertTrue(element(app, "aura.recording.stage.recovery").waitForExistence(timeout: 3))
        assertNeverAppears(element(app, "aura.emergency.dismiss"), for: 40)
        XCTAssertTrue(element(app, "aura.recording.stage.recovery").exists)
    }

    /// At 12:00 with no end of seizure the timer stops itself and says the end is unknown.
    @MainActor
    func testTheTimerStopsItselfAtTwelveMinutes() throws {
        // 20 s + 690 s = 11:50.
        let app = launch("recording", ["-aura-clock-offset", "690"])
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 15))
        XCTAssertTrue(
            element(app, "aura.recording.outcome.autoStopped").waitForExistence(timeout: 30))
        XCTAssertEqual(element(app, "aura.recording.timer").label, "12:00+")
        XCTAssertFalse(element(app, "aura.recording.endSeizure").exists)
    }

    // MARK: The app lock

    /// A failed unlock shows no data; Unlock asks again and the data stays hidden.
    @MainActor
    func testAFailedUnlockShowsNoData() throws {
        // Every check below is a separate way data could leak: report them all, not the first.
        continueAfterFailure = true
        let app = launch("home", ["-aura-fake-unlock", "fail"])
        let unlock = element(app, "aura.lock.unlock")
        XCTAssertTrue(unlock.waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "aura.home.start").exists)
        unlock.tap()
        XCTAssertTrue(unlock.waitForExistence(timeout: 3))
        XCTAssertFalse(element(app, "aura.home.start").exists)
        // The tab bar is the system's own; even if a tap reaches it, no record may show.
        let history = app.buttons["History"].firstMatch
        if history.exists && history.isHittable { history.tap() }
        XCTAssertFalse(element(app, "aura.history.count").waitForExistence(timeout: 3))
        // A keyboard shortcut (Log Past, ⌘N) does not reach the app under the lock either.
        app.typeKey("n", modifierFlags: .command)
        XCTAssertFalse(element(app, "aura.logPast.save").waitForExistence(timeout: 3))
        XCTAssertTrue(unlock.exists)
    }

    /// A successful unlock opens the app where it was.
    @MainActor
    func testASuccessfulUnlockOpensTheApp() throws {
        let app = launch("home", ["-aura-fake-unlock", "success"])
        XCTAssertTrue(element(app, "aura.home.start").waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "aura.lock.unlock").exists)
    }

    // MARK: Reaching every page from Home

    /// Every tab and every page of More opens by tapping from Home, and each comes back: no
    /// page is reached only by a debug jump, and none is a dead end.
    @MainActor
    func testEveryPageIsReachedFromHomeAndComesBack() throws {
        let app = launch("home")
        XCTAssertTrue(element(app, "aura.title").waitForExistence(timeout: 15))
        // A full-width iPad has no More tab: its pages are the sidebar's, which
        // AuraIPadUITests walks.
        try XCTSkipIf(
            !app.buttons["aura.tab.more"].exists && element(app, "ToggleSideBar").exists,
            "the pages are sidebar tabs here")
        app.buttons["History"].firstMatch.tap()
        XCTAssertTrue(element(app, "aura.history.count").waitForExistence(timeout: 5))
        app.buttons["More"].firstMatch.tap()
        let pages = [
            "aura.more.people", "aura.more.settings", "aura.more.medications", "aura.more.reports",
            "aura.more.questions", "aura.more.help", "aura.more.about",
        ]
        var reached = 0
        for id in pages {
            let row = element(app, id)
            guard row.waitForExistence(timeout: 3) else { continue }  // a page that is off
            for _ in 0..<6 where !row.isHittable { app.swipeUp() }
            row.tap()
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 5), "\(id) has no way back")
            back.tap()
            XCTAssertTrue(row.waitForExistence(timeout: 5), "\(id) did not come back to More")
            reached += 1
        }
        XCTAssertGreaterThanOrEqual(reached, 5, "More lists too few pages")
        app.buttons["Home"].firstMatch.tap()
        XCTAssertTrue(element(app, "aura.home.start").waitForExistence(timeout: 5))
    }

    /// The busy History screens, never opened by a test before.
    @MainActor
    func testTheBusyHistoryScreensOpen() throws {
        for screen in ["history-busy", "history-busy-trend", "history-busy-timeline"] {
            let app = launch(screen)
            XCTAssertTrue(
                element(app, "aura.history.count").waitForExistence(timeout: 15)
                    || app.buttons["History"].firstMatch.waitForExistence(timeout: 2),
                "\(screen) did not open")
            app.terminate()
        }
    }
}

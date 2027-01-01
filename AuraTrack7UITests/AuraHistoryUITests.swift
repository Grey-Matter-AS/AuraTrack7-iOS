// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// History (N10, F-401 to F-404, F-409, F-315) on the preview store with fake seizures.
final class AuraHistoryUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", screen]
        app.launch()
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor
    private func firstSeizure(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'aura.history.seizure.'"))
            .firstMatch
    }

    /// Home, History and More; Medications stays hidden while there are no medicines (F-409).
    @MainActor
    func testTheTabs() throws {
        let app = launch("home")
        XCTAssertTrue(
            app.descendants(matching: .any)["aura.title"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["History"].firstMatch.exists)
        XCTAssertTrue(app.buttons["More"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Medications"].firstMatch.exists)
        app.buttons["History"].firstMatch.tap()
        XCTAssertTrue(element(app, "aura.history.count").waitForExistence(timeout: 5))
    }

    /// A filter, a seizure opened and closed: the filter is still on (F-401).
    @MainActor
    func testTheFiltersAreKeptWhenComingBack() throws {
        let app = launch("history")
        let toggle = element(app, "aura.history.needsDetails")
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        toggle.switches.firstMatch.tap()
        XCTAssertEqual(toggle.switches.firstMatch.value as? String, "1")
        let row = firstSeizure(app)
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(element(app, "aura.detail.edit").waitForExistence(timeout: 5))
        // On iPhone the detail covers the list: go back. On iPad the list stays beside it.
        if !row.isHittable { app.navigationBars.buttons.firstMatch.tap() }
        let again = element(app, "aura.history.needsDetails")
        for _ in 0..<4 where !again.isHittable { app.swipeDown() }
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertEqual(again.switches.firstMatch.value as? String, "1")
    }

    /// Delete asks first; tapping outside keeps it; Delete Seizure removes it (F-404).
    @MainActor
    func testDeleteAsksFirst() throws {
        let app = launch("history")
        let count = element(app, "aura.history.count")
        XCTAssertTrue(count.waitForExistence(timeout: 8))
        XCTAssertTrue(count.label.contains("3"))
        let row = firstSeizure(app)
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        // iOS shows the question as a popover; tapping outside it keeps the seizure.
        XCTAssertTrue(element(app, "aura.delete.confirm").waitForExistence(timeout: 5))
        element(app, "PopoverDismissRegion").tap()
        XCTAssertTrue(count.label.contains("3"))
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        element(app, "aura.delete.confirm").tap()
        let two = NSPredicate(format: "label CONTAINS '2'")
        expectation(for: two, evaluatedWith: count)
        waitForExpectations(timeout: 5)
    }

    /// The trend chart reads a bar out, and its table holds the same numbers (F-402).
    @MainActor
    func testTheTrendChartReadsABarAndHasATable() throws {
        let app = launch("history-trend")
        let chart = element(app, "aura.trend.chart")
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        let readout = element(app, "aura.trend.readout")
        let before = readout.label
        // The seeded seizure of yesterday sits near the right end.
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let changed = NSPredicate(format: "label != %@", before)
        expectation(for: changed, evaluatedWith: readout)
        waitForExpectations(timeout: 5)
        let table = element(app, "aura.trend.table")
        // On an iPad the trend is in the sidebar column: swipe there, not in the middle.
        let column = element(app, "aura.trend.summary")
        for _ in 0..<6 where !(table.exists && table.isHittable) {
            column.exists ? column.swipeUp() : app.swipeUp()
        }
        table.tap()
        XCTAssertTrue(app.staticTexts["Total"].waitForExistence(timeout: 5))
    }

    /// The timeline lists its seizures; one opens its detail (F-315).
    @MainActor
    func testTheTimelineOpensASeizure() throws {
        let app = launch("history-timeline")
        XCTAssertTrue(element(app, "aura.timeline.chart").waitForExistence(timeout: 8))
        let item = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'aura.timeline.item.'")
        ).firstMatch
        for _ in 0..<6 where !item.isHittable { app.swipeUp() }
        item.tap()
        XCTAssertTrue(element(app, "aura.detail.edit").waitForExistence(timeout: 5))
    }
}

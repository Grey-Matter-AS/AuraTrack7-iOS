// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N13 to N15 on the preview store with fake data: Video on the recording screen, the reports
/// with their preview and share sheet, the questions for the doctor, restoring a backup and
/// clearing all data.
final class AuraRecordsUITests: XCTestCase {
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

    /// Scrolls until the item is on the screen: a List makes rows only near the visible part.
    @MainActor
    private func tap(_ app: XCUIApplication, _ item: XCUIElement) {
        _ = item.waitForExistence(timeout: 3)
        for _ in 0..<12 where !(item.exists && item.isHittable) { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 3), "not found:\n\(app.debugDescription)")
        item.tap()
    }

    // MARK: N13 video

    /// Video opens the camera screen over the running recording; the simulator has no camera, so
    /// the screen says so and keeps the phase buttons. Close goes back to the recording.
    @MainActor
    func testVideoOpensTheCameraOverTheRecording() throws {
        let app = launch("recording", anchor: "aura.recording.timer")
        tap(app, element(app, "aura.recording.video"))
        XCTAssertTrue(element(app, "aura.camera.screen").waitForExistence(timeout: 10))
        tap(app, element(app, "aura.camera.close"))
        XCTAssertTrue(element(app, "aura.recording.timer").waitForExistence(timeout: 5))
    }

    // MARK: N14 reports

    /// Make the Report shows the PDF; Share offers the system share sheet.
    @MainActor
    func testAReportIsPreviewedAndShared() throws {
        let app = launch("reports", anchor: "aura.reports.kind")
        tap(app, element(app, "aura.reports.make"))
        XCTAssertTrue(element(app, "aura.reports.preview").waitForExistence(timeout: 30))
        tap(app, element(app, "aura.reports.share"))
        // The share sheet is the system's own; its Close button proves it opened.
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(
            sheet.waitForExistence(timeout: 10) || app.buttons["Close"].waitForExistence(timeout: 2)
        )
    }

    /// The CSV export makes a file to share.
    @MainActor
    func testTheCSVExportIsMade() throws {
        let app = launch("reports", anchor: "aura.reports.kind")
        tap(app, element(app, "aura.reports.csv"))
        XCTAssertTrue(element(app, "aura.reports.preview").waitForExistence(timeout: 15))
        XCTAssertTrue(element(app, "aura.reports.share").exists)
    }

    /// A question is added and shows as open.
    @MainActor
    func testAQuestionForTheDoctorIsAdded() throws {
        let app = launch("doctor-questions", anchor: "aura.questions.text")
        let field = element(app, "aura.questions.text")
        tap(app, field)
        field.typeText("Fake question for the UI test?")
        tap(app, element(app, "aura.questions.add"))
        XCTAssertTrue(
            app.staticTexts["Fake question for the UI test?"].waitForExistence(timeout: 5))
    }

    // MARK: N15 restore and clear all

    /// A fake backup opens with its passphrase, shows its counts, restores and compares.
    @MainActor
    func testABackupIsPreviewedRestoredAndCompared() throws {
        let app = launch("restore", anchor: "aura.restore.passphrase")
        let field = element(app, "aura.restore.passphrase")
        tap(app, field)
        field.typeText("fake passphrase 123")
        tap(app, element(app, "aura.restore.open"))
        XCTAssertTrue(element(app, "aura.restore.type.seizure").waitForExistence(timeout: 20))
        tap(app, element(app, "aura.restore.restore"))
        tap(app, element(app, "aura.restore.confirm"))
        XCTAssertTrue(element(app, "aura.restore.restored").waitForExistence(timeout: 20))
    }

    /// A wrong passphrase is refused and nothing changes.
    @MainActor
    func testAWrongPassphraseIsRefused() throws {
        let app = launch("restore", anchor: "aura.restore.passphrase")
        let field = element(app, "aura.restore.passphrase")
        tap(app, field)
        field.typeText("not the passphrase")
        tap(app, element(app, "aura.restore.open"))
        XCTAssertTrue(
            app.staticTexts["Wrong passphrase, or the file is damaged. Nothing was changed."]
                .waitForExistence(timeout: 20))
        XCTAssertFalse(element(app, "aura.restore.type.seizure").exists)
    }

    /// Delete All Data deletes nothing until the word is typed, and says so; then it clears.
    @MainActor
    func testClearAllNeedsTheTypedWord() throws {
        let app = launch("clear-all", anchor: "aura.clearAll.word")
        let delete = element(app, "aura.clearAll.delete")
        tap(app, delete)
        XCTAssertTrue(
            app.staticTexts["Type DELETE first. Nothing was deleted."].waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "aura.clearAll.done").exists)
        let field = element(app, "aura.clearAll.word")
        tap(app, field)
        field.typeText("DELETE")
        tap(app, delete)
        XCTAssertTrue(element(app, "aura.clearAll.done").waitForExistence(timeout: 10))
    }
}

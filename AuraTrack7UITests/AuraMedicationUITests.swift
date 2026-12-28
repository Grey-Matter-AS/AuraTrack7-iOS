// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// Medications and doses (N11, F-104, F-105, F-405, F-501 to F-505) on the preview store with
/// fake medicines: Keppra twice a day, Buccolam as rescue medicine, Lamictal stopped.
final class AuraMedicationUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-aura-screen", "medications"]
        app.launch()
        XCTAssertTrue(element(app, "aura.meds.add").waitForExistence(timeout: 10))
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

    /// Scrolls until the element can be tapped, then taps it.
    @MainActor
    private func tap(_ app: XCUIApplication, _ item: XCUIElement) {
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        for _ in 0..<6 where !item.isHittable { app.swipeUp() }
        item.tap()
    }

    @MainActor
    private func openMedicine(_ app: XCUIApplication, _ name: String) {
        tap(
            app,
            matching(
                app, "identifier BEGINSWITH 'aura.meds.medicine.' AND label CONTAINS '\(name)'"))
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 5))
    }

    /// Replaces the text in a field.
    @MainActor
    private func replace(_ field: XCUIElement, with text: String) {
        // At the right end, so the cursor lands after the text (the dose fields are
        // right-aligned); deletes from the middle would leave part of the old number.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        let old = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2))
        field.typeText(text)
    }

    /// Add Medication: a name and doses, Save; the medicine is listed (F-501).
    @MainActor
    func testAddAMedicine() throws {
        let app = launch()
        element(app, "aura.meds.add").tap()
        let name = element(app, "aura.medForm.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Fakemed")
        element(app, "aura.medForm.dose.08:00").tap()
        element(app, "aura.medForm.dose.08:00").typeText("200")
        element(app, "aura.medForm.save").tap()
        XCTAssertTrue(element(app, "aura.meds.add").waitForExistence(timeout: 5))
        XCTAssertTrue(
            matching(
                app, "identifier BEGINSWITH 'aura.meds.medicine.' AND label CONTAINS 'Fakemed'"
            )
            .waitForExistence(timeout: 5))
    }

    /// A changed dose asks what kind of change and when, then shows in the history (F-502).
    @MainActor
    func testAChangeIsConfirmed() throws {
        let app = launch()
        openMedicine(app, "Keppra")
        element(app, "aura.med.change").tap()
        let dose = element(app, "aura.medForm.dose.08:00")
        XCTAssertTrue(dose.waitForExistence(timeout: 5))
        replace(dose, with: "600")
        element(app, "aura.medForm.save").tap()
        XCTAssertTrue(element(app, "aura.confirm.kind").waitForExistence(timeout: 5))
        element(app, "aura.confirm.save").tap()
        // Back on the medicine, with the new dose and a change in its history.
        XCTAssertTrue(element(app, "aura.med.change").waitForExistence(timeout: 5))
        XCTAssertTrue(matching(app, "label CONTAINS '600 mg'").waitForExistence(timeout: 5))
        // The history is below the supply.
        let changed = matching(app, "label CONTAINS 'Changed'")
        for _ in 0..<6 where !changed.exists { app.swipeUp() }
        XCTAssertTrue(changed.exists)
    }

    /// A dose ten times the one before asks first (N12 dose check). Correct the Dose goes back to
    /// the field; the corrected dose goes on to the confirm sheet.
    @MainActor
    func testTheDoseCheckSendsBackToTheField() throws {
        let app = launch()
        openMedicine(app, "Keppra")
        element(app, "aura.med.change").tap()
        let dose = element(app, "aura.medForm.dose.08:00")
        XCTAssertTrue(dose.waitForExistence(timeout: 5))
        replace(dose, with: "5000")
        element(app, "aura.medForm.save").tap()
        let alert = app.alerts["Check the Dose at 08:00"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertFalse(
            alert.buttons.matching(NSPredicate(format: "label CONTAINS '5000'")).firstMatch.exists)
        alert.buttons["Correct the Dose"].tap()
        XCTAssertFalse(alert.exists)
        replace(dose, with: "600")
        element(app, "aura.medForm.save").tap()
        XCTAssertTrue(element(app, "aura.confirm.kind").waitForExistence(timeout: 5))
    }

    /// Save as Entered keeps the dose as typed and goes on to the confirm sheet.
    @MainActor
    func testTheDoseCheckCanSaveAsEntered() throws {
        let app = launch()
        openMedicine(app, "Keppra")
        element(app, "aura.med.change").tap()
        let dose = element(app, "aura.medForm.dose.08:00")
        XCTAssertTrue(dose.waitForExistence(timeout: 5))
        replace(dose, with: "5000")
        element(app, "aura.medForm.save").tap()
        let alert = app.alerts["Check the Dose at 08:00"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Save as Entered"].tap()
        XCTAssertTrue(element(app, "aura.confirm.kind").waitForExistence(timeout: 5))
        element(app, "aura.confirm.save").tap()
        XCTAssertTrue(matching(app, "label CONTAINS '000 mg'").waitForExistence(timeout: 5))
    }

    /// Rename asks why; the brand name is a change of name with the history kept (F-503).
    @MainActor
    func testRenameAsksWhy() throws {
        let app = launch()
        openMedicine(app, "Keppra")
        element(app, "aura.med.change").tap()
        let rename = element(app, "aura.medForm.rename")
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        rename.tap()
        replace(element(app, "aura.medForm.name"), with: "Levetiracetam Fake")
        element(app, "aura.medForm.save").tap()
        let brand = app.buttons["The Brand Name"].firstMatch
        XCTAssertTrue(brand.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["A Different Medication"].firstMatch.exists)
        brand.tap()
        XCTAssertTrue(element(app, "aura.confirm.save").waitForExistence(timeout: 5))
        element(app, "aura.confirm.save").tap()
        XCTAssertTrue(app.navigationBars["Levetiracetam Fake"].waitForExistence(timeout: 5))
        let renamed = matching(app, "label CONTAINS 'Keppra → Levetiracetam Fake'")
        for _ in 0..<6 where !renamed.exists { app.swipeUp() }
        XCTAssertTrue(renamed.exists)
    }

    /// Stop, then Take Up Again (F-504, F-505).
    @MainActor
    func testStopAndTakeUpAgain() throws {
        let app = launch()
        openMedicine(app, "Keppra")
        element(app, "aura.med.stop").tap()
        XCTAssertTrue(element(app, "aura.confirm.save").waitForExistence(timeout: 5))
        element(app, "aura.confirm.save").tap()
        let restart = element(app, "aura.med.restart")
        XCTAssertTrue(restart.waitForExistence(timeout: 5))
        restart.tap()
        XCTAssertTrue(element(app, "aura.confirm.save").waitForExistence(timeout: 5))
        element(app, "aura.confirm.save").tap()
        XCTAssertTrue(element(app, "aura.med.stop").waitForExistence(timeout: 5))
    }

    /// Tick a dose, Save Doses Taken: it is marked taken (F-104). A dose is filed under the day
    /// whose slot is nearest to when it was taken, so the test ticks the slot nearest to now
    /// (the 20:00 dose ticked in the morning would belong to the evening before).
    @MainActor
    func testTickADoseAndSave() throws {
        let app = launch()
        let slot = Calendar.current.component(.hour, from: Date()) < 14 ? "08:00" : "20:00"
        let dose = matching(
            app, "identifier BEGINSWITH 'aura.dose.' AND identifier ENDSWITH '.\(slot)'")
        tap(app, dose)
        XCTAssertFalse(dose.label.contains("Taken"))
        tap(app, element(app, "aura.dose.save"))
        let taken = NSPredicate(format: "label CONTAINS 'Taken'")
        expectation(for: taken, evaluatedWith: dose)
        waitForExpectations(timeout: 5)
        XCTAssertFalse(element(app, "aura.dose.save").exists)
    }

    /// Extra Dose offers the rescue medicine first and saves (F-105).
    @MainActor
    func testAnExtraDose() throws {
        let app = launch()
        element(app, "aura.meds.extra").tap()
        let medicine = element(app, "aura.extra.medicine")
        XCTAssertTrue(medicine.waitForExistence(timeout: 5))
        XCTAssertTrue(medicine.label.contains("Buccolam") || app.buttons["Buccolam"].exists)
        element(app, "aura.extra.save").tap()
        XCTAssertFalse(element(app, "aura.extra.save").waitForExistence(timeout: 2))
        XCTAssertTrue(element(app, "aura.meds.extra").exists)
    }

    /// A dose changed in Dose History is shown as Edited (F-405). The first save gives a dose
    /// never marked its log; the second changes that log.
    @MainActor
    func testEditADoseInDoseHistory() throws {
        let app = launch()
        tap(app, element(app, "aura.meds.history"))
        let row = matching(
            app, "identifier BEGINSWITH 'aura.doseHistory.' AND identifier CONTAINS '|'")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let id = row.identifier
        for note in ["Fake note", " again"] {
            element(app, id).tap()
            let field = element(app, "aura.editDose.note")
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(note)
            element(app, "aura.editDose.save").tap()
            XCTAssertFalse(element(app, "aura.editDose.save").waitForExistence(timeout: 2))
        }
        let edited = NSPredicate(format: "label CONTAINS 'Edited'")
        expectation(for: edited, evaluatedWith: element(app, id))
        waitForExpectations(timeout: 5)
    }
}

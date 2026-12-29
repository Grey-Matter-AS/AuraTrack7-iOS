// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import XCTest

/// N12.15 on the preview store with fake trips (Spain now, Japan coming, France past): the trips
/// list, a trip refused without a country, and the Home card during a trip.
final class AuraTripsUITests: XCTestCase {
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

    /// The three fake trips are listed, each in its section.
    @MainActor
    func testTheTripsAreListed() throws {
        let app = launch("trips", anchor: "aura.trips.add")
        for country in ["ES", "JP", "FR"] {
            XCTAssertTrue(
                element(app, "aura.trips.trip.\(country)").waitForExistence(timeout: 5), country)
        }
    }

    /// Saving without a country changes nothing and says what is missing.
    @MainActor
    func testATripNeedsACountry() throws {
        let app = launch("trips", anchor: "aura.trips.add")
        element(app, "aura.trips.add").tap()
        let save = element(app, "aura.tripForm.save")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(element(app, "aura.tripForm.problem").waitForExistence(timeout: 5))
    }

    /// During the trip to Spain, Home shows the card with the local number.
    @MainActor
    func testHomeShowsTheTripWithTheLocalNumber() throws {
        let app = launch("home-trip", anchor: "aura.home.trip")
        let call = element(app, "aura.home.tripCall")
        XCTAssertTrue(call.waitForExistence(timeout: 5))
        XCTAssertTrue(call.label.contains("112"), call.label)
    }
}

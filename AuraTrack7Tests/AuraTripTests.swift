// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// N12.15 on the app model: trips, the number during a trip, the kept translation going stale
/// when the plan changes, and a trip in a backup. Fake data only.
@MainActor
struct AuraTripTests {
    private func model() async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: false)
        for _ in 0..<500 where app.patientId.isEmpty || app.revision == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    private func day(_ offset: Int, from today: String) throws -> String {
        try #require(LocalDates.addingDays(offset, to: today, zone: .current))
    }

    @Test func duringATripTheLocalNumberIsCalled() async throws {
        let app = try await model()
        #expect(app.currentTrip == nil)
        #expect(app.emergencyAbroad == nil)
        let today = app.today
        try await app.addTrip(
            country: "JP", firstDay: try day(-1, from: today), lastDay: try day(3, from: today),
            language: "ja")
        #expect(app.currentTrip?.country == "JP")
        #expect(app.emergencyNumber.number == "119")
        #expect(app.emergencyAbroad?.listed == true)
        #expect(app.emergencyAbroad?.also112 == false)
    }

    @Test func aNumberTypedForHomeIsNotUsedAbroad() async throws {
        let app = try await model()
        _ = await app.setSetting("planEmergencyNumber", .string("113"))
        #expect(app.emergencyNumber.number == "113")
        let today = app.today
        try await app.addTrip(
            country: "FR", firstDay: today, lastDay: try day(2, from: today), language: "fr")
        #expect(app.emergencyNumber.number == "15")
        #expect(app.emergencyAbroad?.also112 == true)
    }

    @Test func aTripThatIsNotAllowedIsRefused() async throws {
        let app = try await model()
        await #expect(throws: TripError.notAllowed(.lastBeforeFirst)) {
            try await app.addTrip(
                country: "ES", firstDay: "2027-07-10", lastDay: "2027-07-03", language: "es")
        }
        #expect(app.trips.isEmpty)
    }

    @Test func theKeptCardGoesStaleWhenThePlanChanges() async throws {
        let app = try await model()
        _ = await app.setSetting("planFirstAid", .string("Fake: turn on the side."))
        let trip = try await app.addTrip(
            country: "ES", firstDay: "2030-07-03", lastDay: "2030-07-10", language: "es")
        #expect(!app.tripIsReady(trip))
        let parts = app.travelCardParts.map {
            TripTranslation.Part(
                id: $0.id, title: $0.title, text: $0.text, translatedTitle: "Qué hacer",
                translatedText: "Falso")
        }
        #expect(
            await app.saveTripTranslation(
                trip.id,
                TripTranslation(
                    language: "es", madeAtMs: app.currentMs, heading: "Traducción automática",
                    parts: parts)))
        #expect(app.tripIsReady(try #require(app.trip(trip.id))))
        _ = await app.setSetting("planFirstAid", .string("Fake: a changed instruction."))
        #expect(!app.tripIsReady(try #require(app.trip(trip.id))))
    }

    @Test func aTripIsDeletedAndTravelsInABackup() async throws {
        let first = try await model()
        let trip = try await first.addTrip(
            country: "PT", firstDay: "2030-08-01", lastDay: "2030-08-05", language: "pt")
        let url = try await first.makeBackup(passphrase: "fake passphrase 123")
        let contents = try AuraAppModel.openBackup(at: url, passphrase: "fake passphrase 123")
        #expect(contents.perType[Trip.type] == 1)
        await first.deleteTrip(trip.id)
        #expect(first.trips.isEmpty)
    }
}

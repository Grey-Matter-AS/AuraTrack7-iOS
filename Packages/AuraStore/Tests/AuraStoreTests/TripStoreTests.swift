// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// Trips in the store (docs/spec/rules.md#trips): saved only when allowed, changed, translated,
/// and a trip this version cannot read kept and counted. Fake data only.
struct TripStoreTests {
    private static let base: Int64 = 1_800_000_000_000

    private func makeStore() throws -> RecordStore {
        try RecordStore.open(
            storage: MemoryRecordStorage(),
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)), now: { Self.base })
    }

    private let translation = TripTranslation(
        language: "es", madeAtMs: 1, heading: "Traducción automática",
        parts: [
            .init(
                id: "firstAid", title: "What to Do", text: "Fake", translatedTitle: "Qué hacer",
                translatedText: "Falso")
        ])

    @Test func aTripIsSavedInUpperCaseAndListedForItsPerson() async throws {
        let store = try makeStore()
        let trip = try await store.addTrip(
            patientId: "p1", country: "es", firstDay: "2027-07-03", lastDay: "2027-07-10",
            language: "", nowMs: Self.base)
        #expect(trip.country == "ES")
        #expect(await store.trips(patientId: "p1") == [trip])
        #expect(await store.trips(patientId: "p2").isEmpty)
        #expect(await store.counts().records[Trip.type] == 1)
    }

    @Test func aTripThatIsNotAllowedWritesNothing() async throws {
        let store = try makeStore()
        await #expect(throws: TripError.notAllowed(.lastBeforeFirst)) {
            try await store.addTrip(
                patientId: "p1", country: "ES", firstDay: "2027-07-10", lastDay: "2027-07-03",
                language: "", nowMs: Self.base)
        }
        #expect(await store.counts().records[Trip.type] == nil)
    }

    @Test func aNewCountryDropsTheTranslationButNewDaysKeepIt() async throws {
        let store = try makeStore()
        let trip = try await store.addTrip(
            patientId: "p1", country: "ES", firstDay: "2027-07-03", lastDay: "2027-07-10",
            language: "es", nowMs: Self.base)
        try await store.setTripTranslation(trip.id, translation)
        var stored = try #require(await store.trips(patientId: "p1").first)
        #expect(stored.translation == translation)

        try await store.changeTrip(
            stored, country: "ES", firstDay: "2027-07-04", lastDay: "2027-07-11", language: "es")
        stored = try #require(await store.trips(patientId: "p1").first)
        #expect(stored.firstDay == "2027-07-04")
        #expect(stored.translation == translation)

        try await store.changeTrip(
            stored, country: "PT", firstDay: "2027-07-04", lastDay: "2027-07-11", language: "pt")
        stored = try #require(await store.trips(patientId: "p1").first)
        #expect(stored.country == "PT")
        #expect(stored.translation == nil)
    }

    @Test func aTripThisVersionCannotReadIsKeptAndCounted() async throws {
        let store = try makeStore()
        try await store.create(
            type: Trip.type, id: "odd",
            values: [
                "patientId": .string("p1"), "country": .string("ES"),
                "firstDay": .string("2027-02-30"), "lastDay": .string("2027-03-02"),
            ])
        try await store.create(
            type: Trip.type, id: "older", values: ["patientId": .string("p1")])
        #expect(await store.unreadableTrips(patientId: "p1") == 2)
        #expect(await store.counts().records[Trip.type] == 2)
    }
}

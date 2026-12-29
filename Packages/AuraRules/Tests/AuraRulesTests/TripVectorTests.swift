// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraRules

/// trips.json: what a trip may hold, the current trip, the lists, the reminder before leaving,
/// the numbers abroad and whether the kept translation is current (docs/spec/rules.md#trips).
struct TripVectorTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("trips").count == 47) }

    private func trips(_ value: JSONValue?) -> [Trip] {
        (value?.arrayValue ?? []).compactMap { item in
            guard let fields = item.objectValue else { return nil }
            return Trip(
                id: fields["id"]?.stringValue ?? "", patientId: "p",
                country: fields["country"]?.stringValue ?? "",
                firstDay: fields["firstDay"]?.stringValue ?? "",
                lastDay: fields["lastDay"]?.stringValue ?? "", createdAtMs: 0)
        }
    }

    private func parts(_ value: JSONValue?) -> [TripRules.PlanPart] {
        (value?.arrayValue ?? []).compactMap { item in
            guard let fields = item.objectValue else { return nil }
            return TripRules.PlanPart(
                id: fields["id"]?.stringValue ?? "", title: fields["title"]?.stringValue ?? "",
                text: fields["text"]?.stringValue ?? "")
        }
    }

    private func auraJSON(_ value: JSONValue?) throws -> AuraJSON? {
        guard let value, !value.isNull else { return nil }
        return try JSONDecoder().decode(AuraJSON.self, from: JSONEncoder().encode(value))
    }

    @Test(arguments: Vectors.cases("trips"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        switch i["op"]?.stringValue {
        case "problem":
            let problem = TripRules.problem(
                country: i["country"]?.stringValue ?? "",
                firstDay: i["firstDay"]?.stringValue ?? "",
                lastDay: i["lastDay"]?.stringValue ?? "")
            #expect(problem?.rawValue == e["problem"]?.stringValue, "\(item.id)")
        case "current":
            let current = TripRules.current(trips(i["trips"]), today: i["today"]?.stringValue ?? "")
            #expect(current?.id == e["current"]?.stringValue, "\(item.id)")
        case "lists":
            let lists = TripRules.lists(trips(i["trips"]), today: i["today"]?.stringValue ?? "")
            func ids(_ key: String) -> [String] {
                (e[key]?.arrayValue ?? []).compactMap(\.stringValue)
            }
            #expect(lists.now.map(\.id) == ids("now"), "\(item.id)")
            #expect(lists.upcoming.map(\.id) == ids("upcoming"), "\(item.id)")
            #expect(lists.past.map(\.id) == ids("past"), "\(item.id)")
        case "reminder":
            let zone = Vectors.zone(i["timeZone"]?.stringValue)
            let trip = Trip(
                id: "t", patientId: "p", country: "ES",
                firstDay: i["firstDay"]?.stringValue ?? "",
                lastDay: i["firstDay"]?.stringValue ?? "", createdAtMs: 0)
            let at = TripRules.reminderAt(
                trip, nowMs: Vectors.instant(i["now"]?.stringValue ?? "", zone: zone), zone: zone)
            let expected = e["at"]?.stringValue.map { Vectors.instant($0, zone: zone) }
            #expect(at == expected, "\(item.id)")
        case "number":
            let result = TripRules.number(country: i["country"]?.stringValue ?? "")
            #expect(result.number == e["number"]?.stringValue, "\(item.id)")
            #expect(result.listed == e["listed"]?.boolValue, "\(item.id)")
            #expect(result.also112 == e["also112"]?.boolValue, "\(item.id)")
        case "translationCurrent":
            let translation = TripTranslation(json: try auraJSON(i["translation"]))
            let current = TripRules.isCurrent(
                translation, language: i["language"]?.stringValue ?? "", parts: parts(i["parts"]))
            #expect(current == e["current"]?.boolValue, "\(item.id)")
        default:
            Issue.record("\(item.id): unknown op")
        }
    }

    /// A trip and its translation are stored and read back the same.
    @Test func aTripRoundTrips() {
        let trip = Trip(
            id: "t", patientId: "p", country: "ES", firstDay: "2027-07-03",
            lastDay: "2027-07-10", language: "es",
            translation: TripTranslation(
                language: "es", madeAtMs: 5, heading: "Traducción automática",
                parts: [
                    .init(
                        id: "firstAid", title: "What to Do", text: "Fake", translatedTitle: "Qué",
                        translatedText: "Falso")
                ]), createdAtMs: 9)
        #expect(Trip(id: "t", fields: trip.fields) == trip)
    }

    /// Every listed number is digits only, and every country code is two capital letters.
    @Test func theNumberListIsWellFormed() {
        for (code, number) in EmergencyPlanContent.numbers {
            #expect(code.count == 2 && code.allSatisfy { ("A"..."Z").contains($0) }, "\(code)")
            #expect(!number.isEmpty && number.allSatisfy(\.isNumber), "\(code)")
        }
        #expect(EmergencyPlanContent.numbers.count == 93)
    }
}

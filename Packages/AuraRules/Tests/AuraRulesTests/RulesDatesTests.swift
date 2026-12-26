// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-dates.json: local calendar dates.
struct RulesDatesTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-dates").count == 9) }

    @Test(arguments: Vectors.cases("rules-dates"))
    func vector(_ item: VectorCase) throws {
        let zone = Vectors.zone(item.input["timeZone"]?.stringValue)
        let id = item.id
        switch item.input["op"]?.stringValue {
        case "dateKey":
            let text = try #require(item.input["instant"]?.stringValue)
            let ms = Vectors.instant(text, zone: zone)
            #expect(
                LocalDates.dateKey(ms: ms, zone: zone) == item.expected["dateKey"]?.stringValue,
                "\(id)")
            #expect(
                LocalDates.monthKey(ms: ms, zone: zone) == item.expected["monthKey"]?.stringValue,
                "\(id)")
        case "dayBounds":
            let date = try #require(item.input["date"]?.stringValue)
            let bounds = try #require(LocalDates.dayBounds(date, zone: zone))
            #expect(
                Vectors.utcString(bounds.startMs) == item.expected["startUtc"]?.stringValue, "\(id)"
            )
            #expect(
                Vectors.utcString(bounds.nextDayStartMs)
                    == item.expected["nextDayStartUtc"]?.stringValue,
                "\(id)")
            #expect(bounds.hours == item.expected["hours"]?.intValue, "\(id)")
        default:
            let text = try #require(item.input["text"]?.stringValue)
            let parsed = LocalDates.parseDate(text, zone: zone)
            #expect((parsed != nil) == item.expected["valid"]?.boolValue, "\(id)")
            #expect(
                parsed.map(Vectors.utcString) == item.expected["instantUtc"]?.stringValue, "\(id)")
        }
    }
}

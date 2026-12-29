// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// Trips on the travel card (N12.15, docs/spec/rules.md#trips): what a trip may hold, which trip
/// is current, the lists, the reminder before leaving, whether the kept translation still matches
/// the plan, and the number to call in the trip's country.
public enum TripRules {
    public static let maxDays = 365
    public static let reminderDaysBefore = 3
    public static let reminderTime = "10:00"

    /// Why a trip cannot be saved (rule 1).
    public enum Problem: String, Sendable, Equatable {
        case country, firstDay, lastDay, lastBeforeFirst, tooLong
    }

    private static let utc = TimeZone(identifier: "UTC") ?? .current

    /// Nil when the trip may be saved.
    public static func problem(country: String, firstDay: String, lastDay: String) -> Problem? {
        guard country.count == 2, country.allSatisfy({ ("A"..."Z").contains($0) }) else {
            return .country
        }
        guard let first = LocalDates.parseDate(firstDay, zone: utc) else { return .firstDay }
        guard let last = LocalDates.parseDate(lastDay, zone: utc) else { return .lastDay }
        guard last >= first else { return .lastBeforeFirst }
        guard days(from: first, to: last) <= maxDays else { return .tooLong }
        return nil
    }

    /// The trip's length in days, both ends counted.
    public static func length(_ trip: Trip) -> Int? {
        guard let first = LocalDates.parseDate(trip.firstDay, zone: utc),
            let last = LocalDates.parseDate(trip.lastDay, zone: utc)
        else { return nil }
        return days(from: first, to: last)
    }

    private static func days(from first: Int64, to last: Int64) -> Int {
        Int((last - first) / 86_400_000) + 1
    }

    /// Whether the trip covers `today` (`YYYY-MM-DD`). Days compare as text in this form.
    public static func covers(_ trip: Trip, today: String) -> Bool {
        trip.firstDay <= today && today <= trip.lastDay
    }

    /// The current trip (rule 2): of those covering today, the one that began later, then the
    /// later last day, then the id.
    public static func current(_ trips: [Trip], today: String) -> Trip? {
        trips.filter { readable($0) && covers($0, today: today) }.sorted(by: currentFirst).first
    }

    private static func currentFirst(_ a: Trip, _ b: Trip) -> Bool {
        if a.firstDay != b.firstDay { return a.firstDay > b.firstDay }
        if a.lastDay != b.lastDay { return a.lastDay > b.lastDay }
        return a.id < b.id
    }

    /// The trips list (rule 3). A trip with days this version cannot read is in none of the
    /// lists; the screen counts it.
    public static func lists(_ trips: [Trip], today: String) -> (
        now: [Trip], upcoming: [Trip], past: [Trip]
    ) {
        let usable = trips.filter(readable)
        let now = usable.filter { covers($0, today: today) }.sorted(by: currentFirst)
        let upcoming = usable.filter { $0.firstDay > today }.sorted {
            ($0.firstDay, $0.lastDay, $0.id) < ($1.firstDay, $1.lastDay, $1.id)
        }
        let past = usable.filter { $0.lastDay < today }.sorted {
            ($0.lastDay, $0.firstDay, $0.id) > ($1.lastDay, $1.firstDay, $1.id)
        }
        return (now, upcoming, past)
    }

    /// Whether this version can use the trip (its values are allowed).
    public static func readable(_ trip: Trip) -> Bool {
        problem(country: trip.country, firstDay: trip.firstDay, lastDay: trip.lastDay) == nil
    }

    /// When the reminder rings (rule 7): 10:00 three days before the first day, if still to come.
    public static func reminderAt(_ trip: Trip, nowMs: Int64, zone: TimeZone) -> Int64? {
        guard readable(trip),
            let day = LocalDates.addingDays(-reminderDaysBefore, to: trip.firstDay, zone: zone),
            let at = LocalDates.instant(day: day, time: reminderTime, zone: zone), at > nowMs
        else { return nil }
        return at
    }

    /// One part of the plan as the card shows it: an id, the heading and the text.
    public struct PlanPart: Sendable, Equatable {
        public var id: String
        public var title: String
        public var text: String

        public init(id: String, title: String, text: String) {
            self.id = id
            self.title = title
            self.text = text
        }
    }

    /// Whether the kept translation is current (rule 6): the trip's language, and the same parts
    /// with the same headings and texts as the plan now.
    public static func isCurrent(
        _ translation: TripTranslation?, language: String, parts: [PlanPart]
    ) -> Bool {
        guard let translation, !parts.isEmpty, translation.language == language,
            translation.parts.count == parts.count
        else { return false }
        return zip(translation.parts, parts).allSatisfy { kept, now in
            kept.id == now.id && kept.title == now.title && kept.text == now.text
        }
    }

    /// The number to call in a country (rule 4): the listed number, or 112 when the country is
    /// not listed; `also112` when 112 reaches emergency services there by law and the number
    /// shown is another one.
    public static func number(country: String) -> (number: String, listed: Bool, also112: Bool) {
        let code = country.uppercased()
        let listed = EmergencyPlanContent.numbers[code]
        let number = listed ?? EmergencyPlanContent.fallbackNumber
        return (
            number, listed != nil,
            EmergencyPlanContent.law112.contains(code)
                && number != EmergencyPlanContent.fallbackNumber
        )
    }
}

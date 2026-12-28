// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// The dose check (docs/spec/rules.md#checking-a-dose): doses worth a second look before saving,
/// a typing slip being the likely cause. It never says what a dose should be and never blocks:
/// the form asks, and the person may save as entered.
public enum DoseCheck {
    /// One dose that is very large for its unit, or far from what it was until now.
    public struct Flag: Sendable, Equatable {
        public enum Reason: String, Sendable { case aboveLimit, bigChange }
        /// The time, or `nil` for a "when needed" dose.
        public let time: String?
        public let dose: Double
        public let unit: String
        /// The dose at this time until now (only for a big change).
        public let until: Double?
        public let reason: Reason
    }

    /// The broad limit for one dose, per unit. No prescription comes near these: above them, a
    /// typing slip is the likely cause. Units not listed have no limit.
    public static let limits: [String: Double] = [
        "mg": 10_000, "g": 10, "mcg": 10_000_000, "ml": 100, "IU": 100_000,
    ]

    /// A change to more than this many times the dose until now, or under one this many'th of it.
    public static let changeFactor = 3.0

    /// The doses of `next` to ask about, in time order. `before` is the regimen until now (`nil`
    /// for a new medicine: only the limit applies).
    public static func check(before: Regimen?, next: Regimen) -> [Flag] {
        if next.frequency == "PRN" {
            let until = before.flatMap {
                $0.frequency == "PRN" && $0.unit == next.unit ? $0.dose : nil
            }
            return flag(time: nil, dose: next.dose, unit: next.unit, until: until).map { [$0] }
                ?? []
        }
        return next.scheduledTimes.sorted().compactMap { time in
            let unit = RegimenRules.slotUnit(next, time: time)
            var until: Double?
            if let before, before.frequency != "PRN", before.scheduledTimes.contains(time),
                RegimenRules.slotUnit(before, time: time) == unit
            {
                until = RegimenRules.slotDose(before, time: time)
            }
            return flag(
                time: time, dose: RegimenRules.slotDose(next, time: time), unit: unit, until: until)
        }
    }

    private static func flag(time: String?, dose: Double?, unit: String, until: Double?) -> Flag? {
        guard let dose, dose.isFinite else { return nil }
        if let limit = limits[unit], dose > limit {
            return Flag(time: time, dose: dose, unit: unit, until: nil, reason: .aboveLimit)
        }
        if let until, until > 0, dose != until,
            dose > until * changeFactor || dose < until / changeFactor
        {
            return Flag(time: time, dose: dose, unit: unit, until: until, reason: .bigChange)
        }
        return nil
    }
}

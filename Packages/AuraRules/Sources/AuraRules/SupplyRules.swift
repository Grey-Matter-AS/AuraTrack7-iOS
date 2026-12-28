// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// Medication supply (docs/spec/rules.md#medication-supply). The supply is counted in the
/// medication itself (mg, ml or IU), not in tablets, so half and quarter tablets, boxes of any size
/// and boxes of another strength all add up. Only doses marked taken count down; assumed and
/// missed doses do not.
public enum SupplyRules {
    /// What a unit measures. Amounts are only added within one kind.
    public enum Measure: Sendable, Equatable {
        case mass, volume, units
    }

    /// The unit's kind and its size in the kind's base (mg, ml, IU). nil for a unit this version
    /// does not convert.
    public static func base(_ unit: String) -> (measure: Measure, factor: Double)? {
        switch unit {
        case "mcg": (.mass, 0.001)
        case "mg": (.mass, 1)
        case "g": (.mass, 1000)
        case "ml": (.volume, 1)
        case "IU": (.units, 1)
        default: nil
        }
    }

    /// How much of the medication one supply entry holds, in the base of `doseUnit`'s kind; nil when
    /// it cannot be counted against that unit.
    public static func amount(_ entry: MedicationSupply, doseUnit: String) -> Double? {
        guard let dose = base(doseUnit), entry.count >= 0 else { return nil }
        if let strength = entry.strength {
            guard strength > 0, let unit = base(entry.strengthUnit), unit.measure == dose.measure
            else { return nil }
            return entry.count * strength * unit.factor
        }
        // Without a strength the pieces are the dose's own unit: only ml counts that way.
        guard entry.piece == "ml", dose.measure == .volume else { return nil }
        return entry.count
    }

    /// How many pieces one dose takes: ½ tablet for 125 mg from 250 mg tablets. nil without a
    /// strength or across kinds.
    public static func piecesPerDose(
        dose: Double, unit: String, strength: Double?, strengthUnit: String
    ) -> Double? {
        guard let strength, strength > 0, let d = base(unit), let s = base(strengthUnit),
            d.measure == s.measure
        else { return nil }
        return (dose * d.factor) / (strength * s.factor)
    }

    /// The supply now.
    public struct State: Sendable, Equatable {
        /// In the base of the medication's unit (mg, ml or IU). Below zero when more was taken
        /// than counted: shown as none left, with "count again".
        public var amount: Double
        public var measure: Measure
        /// Pieces left, when every entry counted since the last count has the same strength and
        /// piece; else nil (the days still count). Entries not counted do not take part.
        public var pieces: Double?
        public var piece: String?
        public var strength: Double?
        public var strengthUnit: String?
        /// Whole days left at the scheduled daily dose; nil for a "when needed" medication.
        public var daysLeft: Int?
        /// Entries that could not be counted (another kind of unit, an unknown kind): listed,
        /// never dropped.
        public var notCounted: Int
        public var needsCount: Bool { amount < 0 }
    }

    static let countedStatuses: Set<String> = ["taken", "early", "late"]

    /// The supply of one medication from its entries and dose logs; nil when it has no entries.
    public static func state(
        medication: Medication, entries: [MedicationSupply], logs: [DoseLog]
    ) -> State? {
        let unit = medication.regimen.unit
        guard let doseBase = base(unit) else { return nil }
        let mine = entries.filter { $0.medicationId == medication.id }
            .sorted { ($0.atMs, $0.id) < ($1.atMs, $1.id) }
        guard !mine.isEmpty else { return nil }
        // Start at the last count, or at the first entry with nothing.
        let startIndex = mine.lastIndex { $0.kind == "count" }
        let counted = startIndex.map { Array(mine[$0...]) } ?? mine
        let since = counted[0].atMs
        var amount = 0.0
        var notCounted = 0
        var used: [MedicationSupply] = []
        for entry in counted {
            guard entry.kind == "box" || entry.kind == "count",
                let value = Self.amount(entry, doseUnit: unit)
            else {
                notCounted += 1
                continue
            }
            amount += value
            used.append(entry)
        }
        // An entry of an unknown kind before the last count is still listed as not counted.
        if let startIndex {
            notCounted +=
                mine[..<startIndex].filter { $0.kind != "box" && $0.kind != "count" }.count
        }
        for log in logs
        where log.medicationId == medication.id && countedStatuses.contains(log.status)
            && log.takenAtMs > since
        {
            let logUnit = log.unitSnapshot.isEmpty ? unit : log.unitSnapshot
            guard let dose = log.doseSnapshot ?? medication.regimen.dose,
                let b = base(logUnit), b.measure == doseBase.measure
            else { continue }
            amount -= dose * b.factor
        }
        amount = (amount * 1000).rounded() / 1000

        // Pieces: only while every counted entry is the same strength and piece.
        var pieces: Double?
        var piece: String?
        var strength: Double?
        var strengthUnit: String?
        let shapes = Set(
            used.map { "\($0.piece)|\($0.strength.map { "\($0)" } ?? "-")|\($0.strengthUnit)" })
        if shapes.count == 1, let first = used.first {
            piece = first.piece
            strength = first.strength
            strengthUnit = first.strengthUnit
            if let s = first.strength, let sb = base(first.strengthUnit) {
                pieces = (amount / (s * sb.factor) * 100).rounded() / 100
            } else if first.piece == "ml" {
                pieces = amount
            }
        }
        return State(
            amount: amount, measure: doseBase.measure, pieces: pieces, piece: piece,
            strength: strength, strengthUnit: strengthUnit,
            daysLeft: daysLeft(amount: amount, regimen: medication.regimen),
            notCounted: notCounted)
    }

    /// The scheduled amount a day, in the base of the regimen's unit; nil for "when needed" or
    /// without a dose. Days of the week count as their share of a week.
    public static func dailyUse(_ regimen: Regimen) -> Double? {
        guard regimen.frequency != "PRN", let doseBase = base(regimen.unit) else { return nil }
        var total = 0.0
        for time in regimen.scheduledTimes {
            guard let dose = RegimenRules.slotDose(regimen, time: time),
                let b = base(RegimenRules.slotUnit(regimen, time: time)),
                b.measure == doseBase.measure
            else { continue }
            total += dose * b.factor
        }
        let share = regimen.scheduledDays.isEmpty ? 1 : Double(Set(regimen.scheduledDays).count) / 7
        let daily = total * share
        return daily > 0 ? daily : nil
    }

    /// Whole days left; 0 when none is left.
    public static func daysLeft(amount: Double, regimen: Regimen) -> Int? {
        guard let daily = dailyUse(regimen) else { return nil }
        return max(0, Int((amount / daily + 1e-9).rounded(.down)))
    }

    /// Whether the supply is low: days left at or under the reminder's days (0 is off).
    public static func isLow(_ state: State, reminderDays: Int) -> Bool {
        guard reminderDays > 0, let days = state.daysLeft else { return false }
        return days <= reminderDays
    }

    /// When to remind: the local 09:00 of the day the days left first reach `reminderDays`, or
    /// nil when it is off, already low (the app shows it at once) or "when needed".
    public static func reminderAt(
        _ state: State, reminderDays: Int, nowMs: Int64, zone: TimeZone
    ) -> Int64? {
        guard reminderDays > 0, let days = state.daysLeft, days > reminderDays else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let now = Date(timeIntervalSince1970: Double(nowMs) / 1000)
        let today = calendar.startOfDay(for: now)
        guard let day = calendar.date(byAdding: .day, value: days - reminderDays, to: today),
            let at = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
        else { return nil }
        return Int64(at.timeIntervalSince1970 * 1000)
    }
}

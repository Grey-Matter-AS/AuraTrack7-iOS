// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// Regimen history: default times, daily totals, what changed, the regimen at an instant
/// (docs/spec/rules.md#regimen-history).
public enum RegimenRules {
    public static func defaultTimes(frequency: String) -> [String] {
        switch frequency {
        case "OD": ["08:00"]
        case "BD": ["08:00", "20:00"]
        case "TDS": ["08:00", "14:00", "20:00"]
        case "QDS": ["08:00", "12:00", "16:00", "20:00"]
        default: []
        }
    }

    /// The slot's own dose if set, else the medication's dose.
    public static func slotDose(_ regimen: Regimen, time: String) -> Double? {
        regimen.slotDoses[time] ?? regimen.dose
    }

    public static func slotUnit(_ regimen: Regimen, time: String) -> String {
        regimen.slotUnits[time] ?? regimen.unit
    }

    /// Per unit, in the order the units first appear; doses in different units are never added.
    /// A PRN medicine has none. Sums round to 3 decimals.
    public static func dailyTotals(_ regimen: Regimen) -> [(unit: String, total: Double)] {
        guard regimen.frequency != "PRN" else { return [] }
        var order: [String] = []
        var sums: [String: Double] = [:]
        for time in regimen.scheduledTimes {
            // A time without a dose adds nothing.
            guard let dose = slotDose(regimen, time: time) else { continue }
            let unit = slotUnit(regimen, time: time)
            if sums[unit] == nil { order.append(unit) }
            sums[unit, default: 0] += dose
        }
        return order.map { ($0, (sums[$0, default: 0] * 1000).rounded() / 1000) }
    }

    /// The fields that differ, in the order of the spec.
    public static func diff(from: Regimen, to: Regimen) -> [String] {
        var fields: [String] = []
        if from.name != to.name { fields.append("name") }
        if from.activeIngredient.lowercased() != to.activeIngredient.lowercased() {
            fields.append("activeIngredient")
        }
        if from.form != to.form { fields.append("form") }
        if from.unit != to.unit { fields.append("unit") }
        if from.frequency != to.frequency { fields.append("frequency") }

        let shared = to.scheduledTimes.filter { from.scheduledTimes.contains($0) }
        if to.frequency == "PRN" || from.frequency == "PRN" || shared.isEmpty {
            if from.dose != to.dose { fields.append("dose") }
        } else {
            for time in shared where slotDose(from, time: time) != slotDose(to, time: time) {
                fields.append("slotDose:\(time)")
            }
        }
        let unitTimes = Set(from.slotUnits.keys).union(to.slotUnits.keys).sorted()
        for time in unitTimes where slotUnit(from, time: time) != slotUnit(to, time: time) {
            fields.append("slotUnit:\(time)")
        }
        if Set(from.scheduledTimes) != Set(to.scheduledTimes) { fields.append("scheduledTimes") }
        if Set(from.scheduledDays) != Set(to.scheduledDays) { fields.append("scheduledDays") }
        return fields
    }

    /// The regimen in force at an instant, or `nil` when none was. `changes` belong to this
    /// medication; they are ordered by `effectiveAt` then `recordedAt` here.
    public static func regimen(
        at atMs: Int64, medication: Medication, changes: [MedicationChange]
    ) -> Regimen? {
        let live: Regimen? = medication.active ? medication.regimen : nil
        let ordered = changes.sorted {
            ($0.effectiveAtMs, $0.recordedAtMs) < ($1.effectiveAtMs, $1.recordedAtMs)
        }
        guard let first = ordered.first, let last = ordered.last else {
            if let started = medication.startedAtMs, atMs < started { return nil }
            return live
        }
        if atMs < first.effectiveAtMs {
            if first.type == "started" { return nil }
            if let started = medication.startedAtMs, atMs < started { return nil }
            return first.from
        }
        guard let latest = ordered.last(where: { $0.effectiveAtMs <= atMs }) else { return nil }
        if latest.type == "stopped" { return nil }
        if latest == last { return live }
        return latest.to
    }
}

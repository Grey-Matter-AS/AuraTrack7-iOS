// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-regimen.json: default times, daily totals, what changed, the regimen in force.
struct RulesRegimenTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-regimen").count == 17) }

    @Test(arguments: Vectors.cases("rules-regimen"))
    func vector(_ item: VectorCase) throws {
        let id = item.id
        let zone = Vectors.zone(item.input["timeZone"]?.stringValue)
        switch item.input["op"]?.stringValue {
        case "defaultTimes":
            let frequency = try #require(item.input["frequency"]?.stringValue)
            #expect(
                RegimenRules.defaultTimes(frequency: frequency)
                    == item.expected["times"]?.arrayValue?.compactMap(\.stringValue), "\(id)")
        case "dailyTotals":
            let regimen = try #require(item.input["regimen"])
            let totals = RegimenRules.dailyTotals(Regimen(json: regimen))
            let expected = (item.expected["totals"]?.arrayValue ?? []).compactMap {
                pair -> String? in
                guard let parts = pair.arrayValue, parts.count == 2 else { return nil }
                return "\(parts[0].stringValue ?? "")=\(parts[1].doubleValue ?? -1)"
            }
            #expect(totals.map { "\($0.unit)=\($0.total)" } == expected, "\(id)")
        case "diff":
            let from = try #require(item.input["from"])
            let to = try #require(item.input["to"])
            let fields = RegimenRules.diff(from: Regimen(json: from), to: Regimen(json: to))
            #expect(
                fields == item.expected["fields"]?.arrayValue?.compactMap(\.stringValue), "\(id)")
        default:
            let medicationJSON = try #require(item.input["medication"])
            let medication = Medication(json: medicationJSON, zone: zone)
            let changes = (item.input["changes"]?.arrayValue ?? []).map {
                MedicationChange(json: $0, zone: zone)
            }
            let atText = try #require(item.input["at"]?.stringValue)
            let at = Vectors.instant(atText, zone: zone)
            let regimen = RegimenRules.regimen(at: at, medication: medication, changes: changes)
            #expect((regimen != nil) == item.expected["inForce"]?.boolValue, "\(id)")
            #expect(regimen?.dose == item.expected["dose"]?.doubleValue, "\(id)")
        }
    }
}

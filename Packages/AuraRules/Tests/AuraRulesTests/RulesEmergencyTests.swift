// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-emergency.json: the plan from the settings, and the state by elapsed time.
struct RulesEmergencyTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-emergency").count == 19) }

    @Test(arguments: Vectors.cases("rules-emergency"))
    func vector(_ item: VectorCase) throws {
        let plan = EmergencyPlan(EmergencySettings(json: item.input["settings"]))
        if let expected = item.expected["plan"] {
            #expect(plan.alertMinutes == expected["alertMinutes"]?.intValue, "\(item.id)")
            #expect(plan.alertSec == expected["alertSec"]?.intValue, "\(item.id)")
            #expect(plan.warnSec == expected["warnSec"]?.intValue, "\(item.id)")
            #expect(plan.clusterMinCount == expected["clusterMinCount"]?.intValue, "\(item.id)")
            #expect(
                plan.clusterWindowMinutes == expected["clusterWindowMinutes"]?.intValue,
                "\(item.id)")
            #expect(
                Int(plan.clusterWindowMs) == expected["clusterWindowMs"]?.intValue, "\(item.id)")
        } else {
            let elapsed = try #require(item.input["elapsedSec"]?.intValue)
            #expect(plan.state(elapsedSec: elapsed).rawValue == item.expected["state"]?.stringValue)
        }
    }
}

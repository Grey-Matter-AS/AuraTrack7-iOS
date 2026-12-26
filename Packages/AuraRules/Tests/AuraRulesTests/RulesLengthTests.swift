// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-length.json: lengths and the long-seizure rule.
struct RulesLengthTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-length").count == 15) }

    @Test(arguments: Vectors.cases("rules-length"))
    func vector(_ item: VectorCase) throws {
        let marks = try #require(item.input["phases"])
        let phases = SeizurePhases(
            startMs: 0, auraEndMs: marks["auraEndMs"]?.intValue.map(Int64.init),
            seizureEndMs: marks["seizureEndMs"]?.intValue.map(Int64.init),
            recoveryEndMs: marks["recoveryEndMs"]?.intValue.map(Int64.init))
        let lengths = SeizureLengths(phases)
        if let long = item.expected["long"]?.boolValue {
            let plan = EmergencyPlan(EmergencySettings(json: item.input["settings"]))
            let isStop = item.input["isEmergencyStop"]?.boolValue ?? false
            #expect(
                SeizureLengths.isLong(
                    seizureLengthSec: lengths.seizureLengthSec, isEmergencyStop: isStop, plan: plan)
                    == long, "\(item.id)")
            return
        }
        let e = item.expected
        #expect(lengths.seizureLengthSec == e["seizureLengthSec"]?.intValue, "\(item.id)")
        #expect(lengths.auraSec == e["auraSec"]?.intValue, "\(item.id)")
        #expect(lengths.recoverySec == e["recoverySec"]?.intValue, "\(item.id)")
        #expect(lengths.seizurePhaseSec == e["seizurePhaseSec"]?.intValue, "\(item.id)")
        #expect(lengths.totalSec == e["totalSec"]?.intValue, "\(item.id)")
    }
}

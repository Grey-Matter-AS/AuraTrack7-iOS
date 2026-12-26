// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-cluster.json: cluster counts, the warning at Start and the danger flags.
struct RulesClusterTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-cluster").count == 23) }

    @Test(arguments: Vectors.cases("rules-cluster"))
    func vector(_ item: VectorCase) throws {
        let plan = EmergencyPlan(EmergencySettings(json: item.input["settings"]))
        func seconds(_ value: JSONValue?) -> [Int64] {
            (value?.arrayValue ?? []).compactMap { $0.doubleValue }.map {
                Vectors.ms(fromSec: $0)
            }
        }
        if let starts = item.input["startsSec"] {
            let counts = Cluster.counts(startsMs: seconds(starts), plan: plan)
            #expect(
                counts == item.expected["counts"]?.arrayValue?.compactMap(\.intValue), "\(item.id)")
            #expect(
                Cluster.inCluster(counts: counts, plan: plan)
                    == item.expected["inCluster"]?.arrayValue?.compactMap(\.boolValue),
                "\(item.id)")
        } else if let now = item.input["nowSec"]?.doubleValue {
            let result = Cluster.warningAtStart(
                nowMs: Vectors.ms(fromSec: now),
                previousStartsMs: seconds(item.input["previousStartsSec"]), plan: plan)
            #expect(result.count == item.expected["count"]?.intValue, "\(item.id)")
            #expect(result.warn == item.expected["warn"]?.boolValue, "\(item.id)")
        } else {
            let seizures = (item.input["seizures"]?.arrayValue ?? []).map { json in
                ClusterInput(
                    id: json["id"]?.stringValue ?? "",
                    startMs: Vectors.ms(fromSec: json["startSec"]?.doubleValue ?? 0),
                    seizureLengthSec: json["seizureLengthSec"]?.intValue,
                    isEmergencyStop: json["isEmergencyStop"]?.boolValue ?? false)
            }
            let flags = Cluster.flags(for: seizures, plan: plan)
            let expected = item.expected["flags"]?.objectValue ?? [:]
            #expect(Set(flags.keys) == Set(expected.keys), "\(item.id)")
            for (id, value) in expected {
                #expect(
                    flags[id]?.flags.map(\.rawValue)
                        == value["flags"]?.arrayValue?.compactMap(\.stringValue), "\(item.id) \(id)"
                )
                #expect(
                    flags[id]?.clusterCount == value["clusterCount"]?.intValue, "\(item.id) \(id)")
            }
        }
    }
}

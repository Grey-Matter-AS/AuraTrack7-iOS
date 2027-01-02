// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-cluster.json: cluster counts, the warning at Start and the danger flags.
struct RulesClusterTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-cluster").count == 30) }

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
        } else if let now = item.input["nowSec"]?.doubleValue, let spans = item.input["previous"] {
            let previous = (spans.arrayValue ?? []).map { json in
                ClusterSpan(
                    startMs: Vectors.ms(fromSec: json["startSec"]?.doubleValue ?? 0),
                    endMs: json["endSec"]?.doubleValue.map { Vectors.ms(fromSec: $0) })
            }
            let result = Cluster.warningAtStart(
                nowMs: Vectors.ms(fromSec: now), previous: previous, plan: plan)
            #expect(result.count == item.expected["count"]?.intValue, "\(item.id)")
            #expect(result.warn == item.expected["warn"]?.boolValue, "\(item.id)")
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
                    isEmergencyStop: json["isEmergencyStop"]?.boolValue ?? false,
                    endMs: json["endSec"]?.doubleValue.map { Vectors.ms(fromSec: $0) })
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

/// Recorded Twice (D-35, story 5): records of one person whose times overlap.
struct RecordedTwiceTests {
    private func entry(_ id: String, _ start: Int64, _ end: Int64?, cancelled: Bool = false)
        -> History.Entry
    {
        History.Entry(
            id: id, startMs: start, status: "recorded", kindKey: nil, cancelled: cancelled,
            seizureLengthSec: nil, isEmergencyStop: false, endMs: end)
    }

    @Test func overlappingRecordsAreMarkedWithEachOther() {
        let marked = History.recordedTwice([
            entry("phone", 0, 90_000), entry("watch", 5_000, 92_000),
            entry("later", 600_000, 660_000),
        ])
        #expect(marked["phone"] == ["watch"])
        #expect(marked["watch"] == ["phone"])
        #expect(marked["later"] == nil)
    }

    @Test func backToBackCancelledAndUnendedRecordsAreNotMarked() {
        let marked = History.recordedTwice([
            entry("a", 0, 60_000), entry("b", 60_000, 120_000),
            entry("c", 200_000, nil), entry("d", 201_000, 260_000),
            entry("e", 300_000, 360_000), entry("f", 301_000, 350_000, cancelled: true),
        ])
        #expect(marked.isEmpty)
    }
}

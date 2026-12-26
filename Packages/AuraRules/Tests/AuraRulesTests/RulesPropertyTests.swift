// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Testing

@testable import AuraRules

/// Properties that must hold for any input, checked on many generated inputs. The generator is a
/// small fixed-seed one, so a failure can be repeated.
struct RulesPropertyTests {
    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    @Test func clusterCountsStayBetweenOneAndTheNumberOfSeizures() {
        var random = Generator(state: 7)
        for _ in 0..<300 {
            let plan = EmergencyPlan(
                EmergencySettings(
                    clusterMinCount: Int.random(in: 0...25, using: &random),
                    clusterWindowMinutes: Int.random(in: 0...60, using: &random)))
            let starts = (0..<Int.random(in: 0...12, using: &random)).map { _ in
                Int64.random(in: 0...7_200_000, using: &random)
            }
            let counts = Cluster.counts(startsMs: starts, plan: plan)
            #expect(counts.count == starts.count)
            #expect(counts.allSatisfy { (1...max(1, starts.count)).contains($0) })
            // The order of the input never changes a seizure's count.
            let reversed = Cluster.counts(startsMs: starts.reversed(), plan: plan)
            #expect(Array(reversed.reversed()) == counts)
        }
    }

    @Test func aLengthIsNeverNegativeAndNeverGuessed() {
        var random = Generator(state: 11)
        for _ in 0..<300 {
            func mark() -> Int64? {
                Bool.random(using: &random)
                    ? Int64.random(in: -100_000...900_000, using: &random) : nil
            }
            let phases = SeizurePhases(
                startMs: 0, auraEndMs: mark(), seizureEndMs: mark(), recoveryEndMs: mark())
            let lengths = SeizureLengths(phases)
            for length in [
                lengths.seizureLengthSec, lengths.auraSec, lengths.recoverySec,
                lengths.seizurePhaseSec, lengths.totalSec,
            ] {
                #expect((length ?? 0) >= 0)
            }
            if phases.seizureEndMs == nil { #expect(lengths.seizureLengthSec == nil) }
        }
    }

    @Test func applyingAnEventTwiceChangesNothing() {
        var random = Generator(state: 13)
        let start = RecordingEvent(
            id: "s", atMs: 0,
            kind: .start(seizureId: "z", patientId: "p", recordedBy: .person, timeZone: "UTC"))
        for _ in 0..<200 {
            var events = [start]
            for index in 0..<Int.random(in: 0...8, using: &random) {
                let kinds: [RecordingEvent.Kind] = [
                    .endAura(late: false), .endSeizure(late: false), .backToNormal(late: false),
                    .autoStop, .finish, .cancel, .quickNote(label: "n"),
                    .symptom(code: "c", phase: "aura"),
                ]
                events.append(
                    RecordingEvent(
                        id: "e\(index)", atMs: Int64.random(in: -5_000...900_000, using: &random),
                        kind: kinds.randomElement(using: &random)!))
            }
            let once = RecordingEngine.replay(events)
            let twice = RecordingEngine.replay(events + events)
            #expect(once == twice)
            // No mark is ever before an earlier one.
            if let s = once {
                let marks = [s.startMs, s.auraEndMs, s.seizureEndMs, s.recoveryEndMs].compactMap {
                    $0
                }
                #expect(marks == marks.sorted())
            }
        }
    }

    @Test func theAlertNeverComesAfterTheAutoStop() {
        for minutes in -3...30 {
            let plan = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: minutes))
            #expect(plan.alertSec < EmergencyPlan.autoStopSec)
            #expect(plan.warnSec <= plan.alertSec)
        }
    }
}

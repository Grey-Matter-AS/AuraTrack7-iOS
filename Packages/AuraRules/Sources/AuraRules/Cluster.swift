// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// A seizure as the danger flags see it.
public struct ClusterInput: Sendable, Equatable {
    public var id: String
    public var startMs: Int64
    public var seizureLengthSec: Int?
    public var isEmergencyStop: Bool

    public init(id: String, startMs: Int64, seizureLengthSec: Int?, isEmergencyStop: Bool) {
        self.id = id
        self.startMs = startMs
        self.seizureLengthSec = seizureLengthSec
        self.isEmergencyStop = isEmergencyStop
    }
}

public enum DangerFlag: String, Sendable, Equatable {
    case longDuration = "long_duration"
    case cluster
}

public struct DangerFlags: Sendable, Equatable {
    public let flags: [DangerFlag]
    /// Reported only when the seizure is part of a cluster, otherwise 0.
    public let clusterCount: Int

    public init(flags: [DangerFlag], clusterCount: Int) {
        self.flags = flags
        self.clusterCount = clusterCount
    }
}

/// Clusters and danger flags (docs/spec/rules.md#cluster).
public enum Cluster {
    /// For each start, in the order given: the most starts (itself included) that fit in one window
    /// of the plan's length while also containing it. Both ends of the window are inclusive.
    public static func counts(startsMs: [Int64], plan: EmergencyPlan) -> [Int] {
        startsMs.map { start in
            var best = 1
            // The best window can always start at one of the starts.
            for left in startsMs where left <= start && start <= left + plan.clusterWindowMs {
                let inside = startsMs.filter { $0 >= left && $0 <= left + plan.clusterWindowMs }
                best = max(best, inside.count)
            }
            return best
        }
    }

    public static func inCluster(counts: [Int], plan: EmergencyPlan) -> [Bool] {
        counts.map { $0 >= plan.clusterMinCount }
    }

    /// The warning when a recording is started: this recording plus the earlier starts within one
    /// window before now.
    public static func warningAtStart(
        nowMs: Int64, previousStartsMs: [Int64], plan: EmergencyPlan
    ) -> (count: Int, warn: Bool) {
        let recent = previousStartsMs.filter { $0 <= nowMs && $0 >= nowMs - plan.clusterWindowMs }
        let count = 1 + recent.count
        return (count, count >= plan.clusterMinCount)
    }

    /// The flags for each seizure id: `long_duration` first, then `cluster`.
    public static func flags(
        for seizures: [ClusterInput], plan: EmergencyPlan
    ) -> [String: DangerFlags] {
        let counts = counts(startsMs: seizures.map(\.startMs), plan: plan)
        var result: [String: DangerFlags] = [:]
        for (seizure, count) in zip(seizures, counts) {
            var flags: [DangerFlag] = []
            if SeizureLengths.isLong(
                seizureLengthSec: seizure.seizureLengthSec,
                isEmergencyStop: seizure.isEmergencyStop, plan: plan)
            {
                flags.append(.longDuration)
            }
            let isCluster = count >= plan.clusterMinCount
            if isCluster { flags.append(.cluster) }
            result[seizure.id] = DangerFlags(flags: flags, clusterCount: isCluster ? count : 0)
        }
        return result
    }
}

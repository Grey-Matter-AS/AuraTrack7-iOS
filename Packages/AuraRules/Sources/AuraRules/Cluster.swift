// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// A seizure as the danger flags see it.
public struct ClusterInput: Sendable, Equatable {
    public var id: String
    public var startMs: Int64
    public var seizureLengthSec: Int?
    public var isEmergencyStop: Bool
    /// When the record ended (its last phase), or nil when unknown. Records of one person whose
    /// times overlap are one seizure recorded twice (D-35) and count once.
    public var endMs: Int64?

    public init(
        id: String, startMs: Int64, seizureLengthSec: Int?, isEmergencyStop: Bool,
        endMs: Int64? = nil
    ) {
        self.id = id
        self.startMs = startMs
        self.seizureLengthSec = seizureLengthSec
        self.isEmergencyStop = isEmergencyStop
        self.endMs = endMs
    }
}

/// A record's time as the cluster rule sees it: its Start and, when known, its end.
public struct ClusterSpan: Sendable, Equatable {
    public var startMs: Int64
    public var endMs: Int64?

    public init(startMs: Int64, endMs: Int64?) {
        self.startMs = startMs
        self.endMs = endMs
    }

    /// A saved record's span: its last mark; a recording still running ends at the 12-minute stop
    /// at the latest.
    public init(phases: SeizurePhases, inProgress: Bool) {
        let marks = [phases.auraEndMs, phases.seizureEndMs, phases.recoveryEndMs].compactMap { $0 }
        startMs = phases.startMs
        if inProgress {
            endMs = phases.startMs + Int64(EmergencyPlan.autoStopSec) * 1000
        } else {
            endMs = marks.max()
        }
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

    /// Records of one person whose times overlap are one seizure (D-35, rules.md#cluster rule 6):
    /// for each span, in the order given, the index of its group. A record joins a group when its
    /// Start is before the latest known end of the records already in it (a Start at the very
    /// second another record ended is a new seizure). A record with no known end takes no later
    /// record into its group.
    public static func groups(_ spans: [ClusterSpan]) -> [Int] {
        let order = spans.indices.sorted {
            spans[$0].startMs != spans[$1].startMs
                ? spans[$0].startMs < spans[$1].startMs : $0 < $1
        }
        var result = [Int](repeating: 0, count: spans.count)
        var group = -1
        var reach: Int64?
        for index in order {
            let span = spans[index]
            if group >= 0, let end = reach, span.startMs < end {
                reach = max(end, span.endMs ?? end)
            } else {
                group += 1
                reach = span.endMs
            }
            result[index] = group
        }
        return result
    }

    /// Recorded Twice (D-35): for each record, the other records of its group (one seizure
    /// saved more than once, its times overlapping); empty for a record on its own.
    public static func recordedTwice(_ spans: [ClusterSpan]) -> [[Int]] {
        let group = groups(spans)
        var members: [Int: [Int]] = [:]
        for (index, value) in group.enumerated() { members[value, default: []].append(index) }
        return spans.indices.map { index in
            (members[group[index]] ?? []).filter { $0 != index }
        }
    }

    /// Counts with overlapping records counted once: each record gets the count of its group,
    /// whose Start is the group's earliest.
    public static func counts(spans: [ClusterSpan], plan: EmergencyPlan) -> [Int] {
        let group = groups(spans)
        var starts: [Int: Int64] = [:]
        for (index, span) in spans.enumerated() {
            starts[group[index]] = min(starts[group[index]] ?? span.startMs, span.startMs)
        }
        let keys = starts.keys.sorted()
        let byGroup = Dictionary(
            uniqueKeysWithValues: zip(
                keys, counts(startsMs: keys.map { starts[$0] ?? 0 }, plan: plan)))
        return group.map { byGroup[$0] ?? 1 }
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

    /// The warning at Start when earlier records may overlap (D-35): a record whose end is at or
    /// after `nowMs` (a recording still running on another device is passed with the 12-minute
    /// stop as its end) is this same seizure recorded twice and does not count; a record with no
    /// known end counts as before; overlapping earlier records count once.
    public static func warningAtStart(
        nowMs: Int64, previous: [ClusterSpan], plan: EmergencyPlan
    ) -> (count: Int, warn: Bool) {
        let earlier = previous.filter { span in
            guard span.startMs <= nowMs else { return false }
            guard let end = span.endMs else { return true }
            return end < nowMs
        }
        let group = groups(earlier)
        var starts: [Int: Int64] = [:]
        for (index, span) in earlier.enumerated() {
            starts[group[index]] = min(starts[group[index]] ?? span.startMs, span.startMs)
        }
        return warningAtStart(nowMs: nowMs, previousStartsMs: Array(starts.values), plan: plan)
    }

    /// The flags for each seizure id: `long_duration` first, then `cluster`.
    public static func flags(
        for seizures: [ClusterInput], plan: EmergencyPlan
    ) -> [String: DangerFlags] {
        let counts = counts(
            spans: seizures.map { ClusterSpan(startMs: $0.startMs, endMs: $0.endMs) }, plan: plan)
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

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The wellbeing check-in (docs/spec/rules.md#wellbeing): which factors are asked, cleaning the
/// answers, today's entry and the reminder, and what came on the same days as seizures. It shows
/// what came together; it never says what caused what.
public enum Wellbeing {
    /// The usual ten, from the catalogue.
    public static func usualFactors(_ catalogue: Catalogue) -> [WellbeingFactor] {
        catalogue.wellbeingFactors
    }

    /// The person's own list when they made one, otherwise the usual ten.
    public static func factors(own: [WellbeingFactor], usual: [WellbeingFactor])
        -> [WellbeingFactor]
    {
        own.isEmpty ? usual : own
    }

    /// A factor as the setting stores it: `{code, type, unit, label?}`.
    public static func factor(json: AuraJSON) -> WellbeingFactor? {
        guard let o = json.objectValue, let code = o["code"]?.stringValue,
            (1...120).contains(code.count), let type = o["type"]?.stringValue,
            ["boolean", "scale", "number"].contains(type)
        else { return nil }
        let unit = o["unit"]?.stringValue ?? ""
        let label = o["label"]?.stringValue
        guard unit.count <= 20, (label?.count ?? 0) <= 60 else { return nil }
        return WellbeingFactor(code: code, type: type, unit: unit, label: label)
    }

    public static func json(_ factor: WellbeingFactor) -> AuraJSON {
        var o: [String: AuraJSON] = [
            "code": .string(factor.code), "type": .string(factor.type),
            "unit": .string(factor.unit),
        ]
        if let label = factor.label, !label.isEmpty { o["label"] = .string(label) }
        return .object(o)
    }

    /// The answers kept: a yes; a scale step 1 to 3 (0 is "none", the same as no answer); an
    /// amount of 0 or more. Anything else, and answers to factors not asked, are left out.
    public static func clean(_ defs: [WellbeingFactor], _ raw: [String: FactorValue])
        -> [String: FactorValue]
    {
        var out: [String: FactorValue] = [:]
        for def in defs {
            guard let value = raw[def.code] else { continue }
            switch (def.type, value) {
            case ("boolean", .yes):
                out[def.code] = .yes
            case ("scale", .number(let n)) where n.isFinite:
                let step = n.rounded()
                if (1...3).contains(step) { out[def.code] = .number(step) }
            case ("number", .number(let n)) where n.isFinite && n >= 0:
                out[def.code] = .number(n)
            default:
                break
            }
        }
        return out
    }

    /// The entries of one local day, newest first.
    public static func entries(on day: String, _ entries: [WellbeingEntry]) -> [WellbeingEntry] {
        entries.filter { $0.dayKey == day }.sorted {
            ($0.recordedAtMs, $0.id) > ($1.recordedAtMs, $1.id)
        }
    }

    /// Whether today has no entry and the reminder time has come.
    public static func reminderDue(
        nowMs: Int64, time: String, entries: [WellbeingEntry], zone: TimeZone
    ) -> Bool {
        let today = LocalDates.dateKey(ms: nowMs, zone: zone)
        guard let at = LocalDates.instant(day: today, time: time, zone: zone) else { return false }
        return nowMs >= at && Self.entries(on: today, entries).isEmpty
    }

    /// The days to remind from `nowMs` on, at most `days` ahead: each day without an entry, at the
    /// time, if that moment is still to come.
    public static func reminderTimes(
        nowMs: Int64, time: String, entries: [WellbeingEntry], zone: TimeZone, days: Int = 7
    ) -> [Int64] {
        let today = LocalDates.dateKey(ms: nowMs, zone: zone)
        let covered = Set(entries.map(\.dayKey))
        return (0..<days).compactMap { offset in
            guard let day = LocalDates.addingDays(offset, to: today, zone: zone),
                !covered.contains(day),
                let at = LocalDates.instant(day: day, time: time, zone: zone), at > nowMs
            else { return nil }
            return at
        }
    }

    public struct MoodCount: Sendable, Equatable {
        public let code: String
        public let count: Int
    }

    /// How many entries had each mood, the commonest first, then by code.
    public static func moodCounts(_ entries: [WellbeingEntry]) -> [MoodCount] {
        Dictionary(grouping: entries, by: \.moodCode)
            .map { MoodCount(code: $0.key, count: $0.value.count) }
            .sorted { ($1.count, $0.code) < ($0.count, $1.code) }
    }

    public struct Group: Sendable, Equatable {
        public let days: Int
        /// Days the factor was present: a yes, a scale of 2 or more, an amount above 0.
        public let present: Int
        /// For a number factor, the average of the days that had an answer; otherwise `nil`.
        public let average: Double?
    }

    public struct FactorStat: Sendable, Equatable {
        public let code: String
        public let type: String
        public let seizureDays: Group
        public let otherDays: Group
    }

    /// For each factor, on days with an entry (the day's latest counts): how often it was present,
    /// and for numbers the average, on days with a seizure and on other days. Seizure days are the
    /// local days of the seizures' starts.
    public static func factorStats(
        defs: [WellbeingFactor], entries: [WellbeingEntry], seizureStartsMs: [Int64],
        zone: TimeZone
    ) -> [FactorStat] {
        let seizureDays = Set(seizureStartsMs.map { LocalDates.dateKey(ms: $0, zone: zone) })
        var latest: [String: WellbeingEntry] = [:]
        for entry in entries {
            if let have = latest[entry.dayKey],
                (have.recordedAtMs, have.id) >= (entry.recordedAtMs, entry.id)
            {
                continue
            }
            latest[entry.dayKey] = entry
        }
        let days = Array(latest.values)
        return defs.map { def in
            func group(_ wantSeizure: Bool) -> Group {
                let chosen = days.filter { seizureDays.contains($0.dayKey) == wantSeizure }
                let values = chosen.map { $0.factors[def.code] }
                let numbers = values.compactMap { value -> Double? in
                    if case .number(let n) = value { return n }
                    return nil
                }
                let present = values.filter { value in
                    switch (def.type, value) {
                    case ("boolean", .yes): true
                    case ("scale", .number(let n)): n >= 2
                    case ("number", .number(let n)): n > 0
                    default: false
                    }
                }.count
                let average =
                    def.type == "number" && !numbers.isEmpty
                    ? numbers.reduce(0, +) / Double(numbers.count) : nil
                return Group(days: chosen.count, present: present, average: average)
            }
            return FactorStat(
                code: def.code, type: def.type, seizureDays: group(true), otherDays: group(false))
        }
    }
}

/// The EEG diary (docs/spec/rules.md#eeg-diary).
public enum EegDiary {
    public static let presets = ["2h", "4h", "24h", "48h", "72h", "custom"]
    static let presetHours: [String: Double] = ["2h": 2, "4h": 4, "24h": 24, "48h": 48, "72h": 72]

    /// When a session is planned to end, or `nil` when no length was chosen.
    public static func plannedEnd(startMs: Int64, preset: String, customHours: Double?) -> Int64? {
        let hours = preset == "custom" ? customHours : presetHours[preset]
        guard let hours, hours > 0, hours.isFinite else { return nil }
        return startMs + Int64((hours * 3_600_000).rounded())
    }

    /// The session running for this person (one at a time; the earliest if there are more).
    public static func activeSession(_ sessions: [EegSession], patientId: String) -> EegSession? {
        sessions.filter { $0.patientId == patientId && $0.isActive }
            .min { ($0.startMs, $0.id) < ($1.startMs, $1.id) }
    }

    /// An activity started and not stopped.
    public static func runningActivity(_ activities: [EegActivity], sessionId: String)
        -> EegActivity?
    {
        activities.first {
            $0.sessionId == sessionId && $0.kind == EegActivity.activity && $0.endMs == nil
        }
    }

    /// What the link sweep needs of a seizure.
    public struct SeizureInput: Sendable, Equatable {
        public let id: String
        public let patientId: String
        public let startMs: Int64
        public let seizureEndMs: Int64?
        public let cancelled: Bool
        /// Already tied to a session.
        public let eegSessionId: String?

        public init(
            id: String, patientId: String, startMs: Int64, seizureEndMs: Int64? = nil,
            cancelled: Bool = false, eegSessionId: String? = nil
        ) {
            self.id = id
            self.patientId = patientId
            self.startMs = startMs
            self.seizureEndMs = seizureEndMs
            self.cancelled = cancelled
            self.eegSessionId = eegSessionId
        }

        var lengthSec: Int? { SeizureLengths.seconds(from: startMs, to: seizureEndMs) }
    }

    public struct Link: Sendable, Equatable {
        public let seizureId: String
        public let sessionId: String
        public let reference: EegActivity
    }

    public struct Stop: Sendable, Equatable {
        public let activityId: String
        public let endMs: Int64
        public let durationSec: Int
    }

    public struct Refresh: Sendable, Equatable {
        public let activityId: String
        public let endMs: Int64?
        public let durationSec: Int?
    }

    public struct Plan: Sendable, Equatable {
        public let links: [Link]
        public let stops: [Stop]
        public let refreshes: [Refresh]
        public var isEmpty: Bool { links.isEmpty && stops.isEmpty && refreshes.isEmpty }
    }

    /// Seizures that began during a session and are not tied to it yet each get a reference; an
    /// activity running at that moment stops at the seizure's start (F-214, F-583). A reference
    /// whose seizure changed catches up. Safe to run again. Cancelled seizures are not tied.
    public static func planLinks(
        sessions: [EegSession], activities: [EegActivity], seizures: [SeizureInput], nowMs: Int64
    ) -> Plan {
        var links: [Link] = []
        var refreshes: [Refresh] = []
        var stops: [String: Stop] = [:]
        var stopOrder: [String] = []
        for seizure in seizures.sorted(by: { ($0.startMs, $0.id) < ($1.startMs, $1.id) }) {
            if let reference = activities.first(where: {
                $0.kind == EegActivity.seizureReference && $0.linkedSeizureId == seizure.id
            }) {
                if reference.endMs != seizure.seizureEndMs
                    || reference.durationSec != seizure.lengthSec
                {
                    refreshes.append(
                        Refresh(
                            activityId: reference.id, endMs: seizure.seizureEndMs,
                            durationSec: seizure.lengthSec))
                }
                continue
            }
            if seizure.eegSessionId != nil || seizure.cancelled { continue }
            let at = seizure.startMs
            guard
                let session = sessions.filter({
                    $0.patientId == seizure.patientId && $0.startMs <= at
                        && at <= ($0.isActive ? nowMs : ($0.actualEndMs ?? $0.startMs))
                }).min(by: { ($0.startMs, $0.id) < ($1.startMs, $1.id) })
            else { continue }
            links.append(
                Link(
                    seizureId: seizure.id, sessionId: session.id,
                    reference: EegActivity(
                        patientId: seizure.patientId, sessionId: session.id,
                        kind: EegActivity.seizureReference, startMs: at,
                        endMs: seizure.seizureEndMs, durationSec: seizure.lengthSec,
                        linkedSeizureId: seizure.id)))
            for activity in activities
            where activity.sessionId == session.id && activity.kind == EegActivity.activity
                && activity.endMs == nil && activity.startMs <= at && stops[activity.id] == nil
            {
                stops[activity.id] = Stop(
                    activityId: activity.id, endMs: at,
                    durationSec: max(0, Int(((at - activity.startMs) + 500) / 1000)))
                stopOrder.append(activity.id)
            }
        }
        return Plan(links: links, stops: stopOrder.compactMap { stops[$0] }, refreshes: refreshes)
    }

    /// Whole seconds since a start, never negative.
    public static func elapsedSec(startMs: Int64, nowMs: Int64) -> Int {
        max(0, Int((nowMs - startMs) / 1000))
    }
}

/// The backup reminder (docs/spec/rules.md#backup-reminder).
public enum BackupReminder {
    public static let snoozeMs: Int64 = 3 * 86_400_000

    public struct State: Sendable, Equatable {
        public let due: Bool
        /// Whole days since the last backup, `nil` when there never was one.
        public let days: Int?
    }

    /// Due when the interval has passed since the last backup, or since the first use when there
    /// never was one; not while off or snoozed.
    public static func state(
        nowMs: Int64, enabled: Bool, intervalDays: Int, lastBackupMs: Int64, snoozedUntilMs: Int64,
        firstUseMs: Int64
    ) -> State {
        let day: Int64 = 86_400_000
        let days = lastBackupMs > 0 ? Int((nowMs - lastBackupMs) / day) : nil
        guard enabled, nowMs >= snoozedUntilMs else { return State(due: false, days: days) }
        let since = lastBackupMs > 0 ? lastBackupMs : firstUseMs
        let due = since > 0 && nowMs - since >= Int64(intervalDays) * day
        return State(due: due, days: days)
    }
}

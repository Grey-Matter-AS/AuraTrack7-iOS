// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The wellbeing check-in (docs/spec/rules.md#wellbeing): which factors are asked, cleaning the
/// answers, today's entry and the reminder, and what came on the same days as seizures. It shows
/// what came together; it never says what caused what.
public enum Wellbeing {
    /// The factors asked when the person made no list of their own: every catalogue factor but
    /// the extras and the menstrual cycle (that one follows the person's switch).
    public static func usualFactors(_ catalogue: Catalogue) -> [WellbeingFactor] {
        catalogue.wellbeingFactors.filter {
            !$0.extra && $0.group != WellbeingFactor.menstrualGroup
        }
    }

    /// The person's own list when they made one, otherwise the usual ones.
    public static func factors(own: [WellbeingFactor], usual: [WellbeingFactor])
        -> [WellbeingFactor]
    {
        own.isEmpty ? usual : own
    }

    /// The factors of a check-in, in group order (rules.md#wellbeing 1): the person's list (or the
    /// usual ones) without the menstrual cycle, then the menstrual cycle's factors when the person
    /// tracks it. Missed Medication is left out when the person has scheduled medications: it
    /// comes from the dose records instead (`missedMedicationDays`).
    public static func asked(
        own: [WellbeingFactor], catalogue: Catalogue, menstrualCycle: Bool,
        scheduledMedications: Bool
    ) -> [WellbeingFactor] {
        let list = factors(own: own, usual: usualFactors(catalogue)).filter {
            $0.group != WellbeingFactor.menstrualGroup
                && !(scheduledMedications && $0.code == WellbeingFactor.missedMedication)
        }
        let cycle =
            menstrualCycle
            ? catalogue.wellbeingFactors.filter { $0.group == WellbeingFactor.menstrualGroup } : []
        // Catalogue factors keep their catalogue group (an own list may hold them without one).
        let groups = Dictionary(
            catalogue.wellbeingFactors.map { ($0.code, $0.group) }, uniquingKeysWith: { a, _ in a })
        let placed = (list + cycle).map { factor -> WellbeingFactor in
            guard let group = groups[factor.code], group != factor.group else { return factor }
            return WellbeingFactor(
                code: factor.code, type: factor.type, unit: factor.unit, label: factor.label,
                group: group, extra: factor.extra)
        }
        let order = catalogue.wellbeingFactorGroups
        return placed.enumerated().sorted { a, b in
            let ga = order.firstIndex(of: a.element.group) ?? order.count
            let gb = order.firstIndex(of: b.element.group) ?? order.count
            return (ga, a.offset) < (gb, b.offset)
        }.map(\.element)
    }

    /// The scale step of a value from −3 to 3 (rounded and held in range).
    public static func scaleCode(_ value: Double, catalogue: Catalogue) -> String? {
        guard value.isFinite, catalogue.moods.count == 7 else { return nil }
        let step = Int(min(3, max(-3, value.rounded())))
        return catalogue.moods[step + 3]
    }

    /// A State of Mind's valence (−1 to 1) as a step of the scale: valence × 3, rounded (D5).
    public static func scaleCode(valence: Double, catalogue: Catalogue) -> String? {
        guard valence.isFinite else { return nil }
        return scaleCode(valence * 3, catalogue: catalogue)
    }

    /// −3 to 3 for a step of the scale; `nil` for any other code.
    public static func scaleValue(_ code: String, catalogue: Catalogue) -> Int? {
        catalogue.moods.firstIndex(of: code).map { $0 - 3 }
    }

    /// The feelings kept: known ones, once each, in catalogue order (rules.md#wellbeing 2).
    public static func cleanFeelings(_ raw: [String], catalogue: Catalogue) -> [String] {
        let chosen = Set(raw)
        return catalogue.feelings.filter { chosen.contains($0) }
    }

    /// The local days with a missed dose (a dose log `missed` for that day), for the automatic
    /// Missed Medication answer (rules.md#wellbeing 7).
    public static func missedMedicationDays(_ logs: [DoseLog]) -> Set<String> {
        Set(logs.filter { $0.status == "missed" }.compactMap(\.scheduledDay))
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

    /// The scale's spread: each of the seven steps in order, with how many entries chose it.
    public static func scaleCounts(_ entries: [WellbeingEntry], catalogue: Catalogue)
        -> [MoodCount]
    {
        let counts = Dictionary(grouping: entries, by: \.moodCode).mapValues(\.count)
        return catalogue.moods.map { MoodCount(code: $0, count: counts[$0] ?? 0) }
    }

    /// How many entries named each feeling, the commonest first, then by code; none left out.
    public static func feelingCounts(_ entries: [WellbeingEntry]) -> [MoodCount] {
        var counts: [String: Int] = [:]
        for entry in entries { for code in Set(entry.feelings) { counts[code, default: 0] += 1 } }
        return counts.map { MoodCount(code: $0.key, count: $0.value) }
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
    /// `missedDays`: when the person has scheduled medications, the days with a missed dose; Missed
    /// Medication is then read from them, not from the check-in.
    public static func factorStats(
        defs: [WellbeingFactor], entries: [WellbeingEntry], seizureStartsMs: [Int64],
        zone: TimeZone, missedDays: Set<String>? = nil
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
                let values = chosen.map { entry -> FactorValue? in
                    if def.code == WellbeingFactor.missedMedication, let missedDays {
                        return missedDays.contains(entry.dayKey) ? .yes : nil
                    }
                    return entry.factors[def.code]
                }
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

    /// The codes of the entries that are moments (Went to Bed, Woke Up): no length.
    public static func momentCodes(_ catalogue: Catalogue) -> Set<String> {
        Set(catalogue.eegActivities.filter(\.moment).map(\.code))
    }

    /// Entries still going: an activity with no end that is not a moment, oldest first
    /// (rules.md#eeg-diary 3). There may be more than one (eating and talking overlap).
    public static func openEntries(
        _ activities: [EegActivity], sessionId: String, momentCodes: Set<String> = []
    ) -> [EegActivity] {
        activities.filter {
            $0.sessionId == sessionId && $0.kind == EegActivity.activity && $0.endMs == nil
                && !momentCodes.contains($0.activityCode ?? "")
        }.sorted { ($0.startMs, $0.id) < ($1.startMs, $1.id) }
    }

    /// The first entry still going, if any.
    public static func runningActivity(
        _ activities: [EegActivity], sessionId: String, momentCodes: Set<String> = []
    ) -> EegActivity? {
        openEntries(activities, sessionId: sessionId, momentCodes: momentCodes).first
    }

    /// Whole seconds from a start to an end, rounded, never negative.
    public static func lengthSec(startMs: Int64, endMs: Int64) -> Int {
        max(0, Int((endMs - startMs + 500) / 1000))
    }

    /// An entry with a new end (or none): the length follows (rules.md#eeg-diary 7).
    public static func withEnd(_ entry: EegActivity, endMs: Int64?) -> EegActivity {
        var changed = entry
        changed.endMs = endMs.map { max($0, entry.startMs) }
        changed.durationSec = changed.endMs.map { lengthSec(startMs: entry.startMs, endMs: $0) }
        return changed
    }

    /// An entry with a new start: a given end stays where it is unless it would come before the
    /// start, then it moves with it; the length follows.
    public static func withStart(_ entry: EegActivity, startMs: Int64) -> EegActivity {
        var changed = entry
        changed.startMs = startMs
        return withEnd(changed, endMs: entry.endMs)
    }

    /// An entry with a new length: the end moves (rules.md#eeg-diary 7).
    public static func withLength(_ entry: EegActivity, seconds: Int) -> EegActivity {
        withEnd(entry, endMs: entry.startMs + Int64(max(0, seconds)) * 1000)
    }

    /// One line of the drawn timeline (rules.md#eeg-diary 8).
    public struct Bar: Sendable, Equatable {
        public let id: String
        public let kind: String
        public let startMs: Int64
        /// Where the bar is drawn to; equal to the start for a mark.
        public let endMs: Int64
        /// A moment, an event, or a seizure without an end: drawn as a mark.
        public let isMark: Bool
        /// The end was given (not taken from the next entry, the session's end or now).
        public let endGiven: Bool
        /// The row it is drawn on, from 0; overlapping bars sit on separate rows.
        public let lane: Int
    }

    /// The timeline of a session: every entry, oldest first, with where it is drawn to. An
    /// activity without an end lasts until the next activity starts, else to the session's end
    /// (or now while it runs). Moments and events are marks. Bars that overlap get separate lanes,
    /// each bar on the lowest free one; marks are on lane 0.
    public static func timeline(
        entries: [EegActivity], session: EegSession, nowMs: Int64, momentCodes: Set<String>
    ) -> [Bar] {
        let sorted = entries.filter { $0.sessionId == session.id }
            .sorted { ($0.startMs, $0.id) < ($1.startMs, $1.id) }
        let sessionEnd = session.isActive ? nowMs : (session.actualEndMs ?? nowMs)
        let activityStarts = sorted.filter { $0.kind == EegActivity.activity }.map(\.startMs)
        var laneEnds: [Int64] = []
        var bars: [Bar] = []
        for entry in sorted {
            let isMoment =
                entry.kind == EegActivity.activity
                && momentCodes.contains(entry.activityCode ?? "")
            let isMark =
                isMoment || entry.kind == EegActivity.event
                || (entry.kind == EegActivity.seizureReference && entry.endMs == nil)
            if isMark {
                bars.append(
                    Bar(
                        id: entry.id, kind: entry.kind, startMs: entry.startMs,
                        endMs: entry.startMs, isMark: true, endGiven: false, lane: 0))
                continue
            }
            let end: Int64
            let given: Bool
            if let endMs = entry.endMs {
                end = max(endMs, entry.startMs)
                given = true
            } else {
                let next = activityStarts.first { $0 > entry.startMs }
                end = max(entry.startMs, next ?? sessionEnd)
                given = false
            }
            let lane: Int
            if let free = laneEnds.firstIndex(where: { $0 <= entry.startMs }) {
                lane = free
                laneEnds[free] = end
            } else {
                lane = laneEnds.count
                laneEnds.append(end)
            }
            bars.append(
                Bar(
                    id: entry.id, kind: entry.kind, startMs: entry.startMs, endMs: end,
                    isMark: false, endGiven: given, lane: lane))
        }
        return bars
    }

    /// A moment in the recorder's time: the phone's plus the stored difference (D10).
    public static func recorderMs(_ phoneMs: Int64, offsetSec: Int) -> Int64 {
        phoneMs + Int64(offsetSec) * 1000
    }

    /// The difference, in whole seconds, between the time the recorder shows (seconds since
    /// midnight) and the phone's local time at `phoneMs`: the nearest one, at most 12 hours either
    /// way, so a recorder a few minutes behind just before midnight is minutes, not a day, off.
    public static func recorderOffset(phoneMs: Int64, recorderSecondsOfDay: Int, zone: TimeZone)
        -> Int
    {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let date = Date(timeIntervalSince1970: Double(phoneMs) / 1000)
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let phone = (parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0)
        var diff = (recorderSecondsOfDay - phone) % 86_400
        if diff >= 43_200 { diff -= 86_400 }
        if diff < -43_200 { diff += 86_400 }
        return diff
    }

    /// The doses taken during a session, from the dose records (D9): taken, early, late or
    /// assumed, from the session's start to its end (or now), oldest first.
    public static func doses(in session: EegSession, logs: [DoseLog], nowMs: Int64) -> [DoseLog] {
        let end = session.isActive ? nowMs : (session.actualEndMs ?? nowMs)
        return logs.filter {
            $0.patientId == session.patientId
                && ["taken", "early", "late", "assumed"].contains($0.status)
                && $0.takenAtMs >= session.startMs && $0.takenAtMs <= end
        }.sorted { ($0.takenAtMs, $0.id) < ($1.takenAtMs, $1.id) }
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
    /// activity running at that moment (not a moment) stops at the seizure's start (F-214, F-583). A reference
    /// whose seizure changed catches up. Safe to run again. Cancelled seizures are not tied.
    public static func planLinks(
        sessions: [EegSession], activities: [EegActivity], seizures: [SeizureInput], nowMs: Int64,
        momentCodes: Set<String> = []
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
                && !momentCodes.contains(activity.activityCode ?? "")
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

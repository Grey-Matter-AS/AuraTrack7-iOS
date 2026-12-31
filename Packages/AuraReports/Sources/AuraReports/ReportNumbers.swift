// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

/// A period of local days, both ends included (docs/spec/reports.md#the-period).
public struct ReportPeriod: Sendable, Equatable {
    public let from: String
    public let to: String
    public let zone: TimeZone

    /// `nil` when a day is not a real `YYYY-MM-DD` or `to` is before `from`.
    public init?(from: String, to: String, zone: TimeZone) {
        guard LocalDates.parseDate(from, zone: zone) != nil,
            LocalDates.parseDate(to, zone: zone) != nil, from <= to
        else { return nil }
        self.from = from
        self.to = to
        self.zone = zone
    }

    /// Every day of the period, in order.
    public var days: [String] {
        var result: [String] = []
        var day = from
        while day <= to {
            result.append(day)
            guard let next = LocalDates.addingDays(1, to: day, zone: zone) else { break }
            day = next
        }
        return result
    }

    public var dayCount: Int { days.count }

    public func contains(day: String) -> Bool { day >= from && day <= to }

    public func contains(ms: Int64) -> Bool {
        contains(day: LocalDates.dateKey(ms: ms, zone: zone))
    }

    /// The same number of days, ending the day before `from`.
    public var before: ReportPeriod? {
        guard let end = LocalDates.addingDays(-1, to: from, zone: zone),
            let start = LocalDates.addingDays(-dayCount, to: from, zone: zone)
        else { return nil }
        return ReportPeriod(from: start, to: end, zone: zone)
    }
}

/// What a report is made from: one person's records, the plan, the period.
public struct ReportInput: Sendable {
    public var period: ReportPeriod
    /// Every seizure of the person (all time: clusters and the period before need them).
    public var seizures: [SeizureRecord]
    public var plan: EmergencyPlan
    public var medications: [Medication]
    public var medicationChanges: [MedicationChange]
    public var doseLogs: [DoseLog]
    public var wellbeing: [WellbeingEntry]
    public var questions: [DoctorQuestion]
    /// Seizure records of this person this version cannot read (D-18): stated, never hidden.
    public var unreadableSeizures: Int

    public init(
        period: ReportPeriod, seizures: [SeizureRecord], plan: EmergencyPlan = EmergencyPlan(),
        medications: [Medication] = [], medicationChanges: [MedicationChange] = [],
        doseLogs: [DoseLog] = [], wellbeing: [WellbeingEntry] = [],
        questions: [DoctorQuestion] = [], unreadableSeizures: Int = 0
    ) {
        self.period = period
        self.seizures = seizures
        self.plan = plan
        self.medications = medications
        self.medicationChanges = medicationChanges
        self.doseLogs = doseLogs
        self.wellbeing = wellbeing
        self.questions = questions
        self.unreadableSeizures = unreadableSeizures
    }
}

/// A code with how often it occurred.
public struct CodeCount: Sendable, Equatable {
    public let code: String
    public let count: Int

    public init(code: String, count: Int) {
        self.code = code
        self.count = count
    }

    /// Count descending, then code (docs/spec/reports.md).
    static func ranked(_ counts: [String: Int], limit: Int? = nil) -> [CodeCount] {
        let sorted = counts.map { CodeCount(code: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.code < $1.code }
        return limit.map { Array(sorted.prefix($0)) } ?? sorted
    }
}

/// The doses of one medication in the period (docs/spec/reports.md#doses).
public struct DoseNumbers: Sendable, Equatable {
    public let medicationId: String
    public var taken = 0
    public var early = 0
    public var late = 0
    public var assumed = 0
    public var missed = 0

    public init(medicationId: String) { self.medicationId = medicationId }

    /// Taken, early or late, of those marked or missed; assumed doses are never in it.
    public var takenPercent: Int? {
        let marked = taken + early + late
        let divisor = marked + missed
        guard divisor > 0 else { return nil }
        return Int((Double(marked) * 100 / Double(divisor)).rounded(.toNearestOrAwayFromZero))
    }
}

/// Recovery times of the seizures that have one, in seconds.
public struct RecoveryNumbers: Sendable, Equatable {
    public let median: Int
    public let shortest: Int
    public let longest: Int
    public let count: Int
}

/// Seizures in the 28 days before a medication change and in the 28 days from it.
public struct ChangeEffect: Sendable, Equatable {
    public let changeId: String
    public let before: Int
    public let after: Int
}

public enum Confidence: String, Sendable, Equatable {
    case high, medium, low
}

/// The neurologist report's numbers (R-1, docs/spec/reports.md#the-numbers-r-1).
public struct ReportNumbers: Sendable, Equatable {
    public var periodDays = 0
    public var seizures = 0
    public var daysWithSeizures = 0
    public var averageLengthSec: Int?
    public var longestLengthSec: Int?
    public var types = 0
    public var prolongedMinutes = 5
    public var prolonged = 0
    public var autoStopped = 0
    public var inCluster = 0
    public var previousPeriodSeizures = 0
    public var firstHalf = 0
    public var secondHalf = 0
    /// Every day of the period (`code` is the day) with its count, zeros included.
    public var perDay: [CodeCount] = []
    public var awareness: [String: Int] = ["preserved": 0, "impaired": 0, "unknown": 0]
    public var triggers: [CodeCount] = []
    public var findings: [CodeCount] = []
    public var symptoms: [CodeCount] = []
    public var kinds: [CodeCount] = []
    // For the neurologist and the surgical team (docs/spec/reports.md, native additions).
    /// Seizures per 28 days, one decimal.
    public var per28Days = 0.0
    public var changePercent: Int?
    public var longestFreeDays = 0
    public var lastSeizureDay: String?
    public var bilateralTonicClonic = 0
    public var timeOfDay: [String: Int] = ["night": 0, "morning": 0, "afternoon": 0, "evening": 0]
    public var firstSigns: [CodeCount] = []
    public var firstSignSide: [String: Int] = [
        "left": 0, "right": 0, "both": 0, "notGiven": 0,
    ]
    public var withAura = 0
    public var recovery: RecoveryNumbers?
    public var withVideo = 0
    public var inEegSession = 0
    public var changeEffects: [ChangeEffect] = []
    // Data quality.
    public var fully = 0
    public var partly = 0
    public var noDetails = 0
    public var confidence: Confidence?
    public var cancelled = 0
    public var stillRecording = 0
    public var unreadable = 0
    // Doses, wellbeing, questions.
    public var doses: [DoseNumbers] = []
    public var rescueUses = 0
    public var wellbeingEntries = 0
    public var wellbeingDays = 0
    /// The scale's spread: each of the seven steps in order with its count (zeros too), when
    /// there are check-ins; a step this version does not know comes after them.
    public var moods: [CodeCount] = []
    /// Feelings by count, the commonest first, then by code.
    public var feelings: [CodeCount] = []
    public var openQuestions: [DoctorQuestion] = []

    public init() {}
}

/// Numbers and rows from records (docs/spec/reports.md). Pure: no clock, store or screen.
public enum ReportData {
    /// The seizures that count in a period: neither cancelled nor still recording.
    public static func counted(_ seizures: [SeizureRecord], in period: ReportPeriod)
        -> [SeizureRecord]
    {
        seizures.filter {
            !$0.cancelled && $0.status != "in_progress" && period.contains(ms: $0.start.atMs)
        }
        .sorted { ($0.start.atMs, $0.id) < ($1.start.atMs, $1.id) }
    }

    public static func lengthSec(_ seizure: SeizureRecord) -> Int? {
        SeizureLengths(seizure.phases).seizureLengthSec
    }

    public static func isProlonged(_ seizure: SeizureRecord, plan: EmergencyPlan) -> Bool {
        SeizureLengths.isLong(
            seizureLengthSec: lengthSec(seizure), isEmergencyStop: seizure.isEmergencyStop,
            plan: plan)
    }

    /// The day a dose log belongs to: its slot's day, or the day it was taken.
    public static func day(of log: DoseLog, zone: TimeZone) -> String {
        log.scheduledDay ?? LocalDates.dateKey(ms: log.takenAtMs, zone: zone)
    }

    public static func neurologist(_ input: ReportInput) -> ReportNumbers {
        let period = input.period
        let zone = period.zone
        var n = ReportNumbers()
        let counted = counted(input.seizures, in: period)
        n.periodDays = period.dayCount
        n.seizures = counted.count
        n.prolongedMinutes = input.plan.alertMinutes
        n.unreadable = input.unreadableSeizures
        let inPeriod = input.seizures.filter { period.contains(ms: $0.start.atMs) }
        n.cancelled = inPeriod.filter(\.cancelled).count
        n.stillRecording = inPeriod.filter { !$0.cancelled && $0.status == "in_progress" }.count

        let days = counted.map { LocalDates.dateKey(ms: $0.start.atMs, zone: zone) }
        n.daysWithSeizures = Set(days).count
        let lengths = counted.compactMap(lengthSec)
        if !lengths.isEmpty {
            n.averageLengthSec = Int(
                (Double(lengths.reduce(0, +)) / Double(lengths.count)).rounded(
                    .toNearestOrAwayFromZero))
            n.longestLengthSec = lengths.max()
        }
        let kinds = counted.compactMap(History.kindKey)
        n.kinds = CodeCount.ranked(Dictionary(kinds.map { ($0, 1) }, uniquingKeysWith: +))
        n.types = Set(kinds).count
        n.prolonged = counted.filter { isProlonged($0, plan: input.plan) }.count
        n.autoStopped = counted.filter(\.isEmergencyStop).count

        let flags = History.dangerFlags(input.seizures.map(History.Entry.init), plan: input.plan)
        n.inCluster = counted.filter { flags[$0.id]?.flags.contains(.cluster) == true }.count
        if let before = period.before {
            n.previousPeriodSeizures = Self.counted(input.seizures, in: before).count
        }
        let perDay = Dictionary(days.map { ($0, 1) }, uniquingKeysWith: +)
        let allDays = period.days
        n.perDay = allDays.map { CodeCount(code: $0, count: perDay[$0] ?? 0) }
        let half = allDays.count / 2
        n.firstHalf = allDays.prefix(half).reduce(0) { $0 + (perDay[$1] ?? 0) }
        n.secondHalf = n.seizures - n.firstHalf

        for seizure in counted {
            let key = seizure.ilae2025.flatMap(Ilae.consciousness)?.rawValue ?? "unknown"
            n.awareness[key, default: 0] += 1
        }
        n.triggers = CodeCount.ranked(tally(counted.map { Set($0.triggerCodes) }), limit: 5)
        n.findings = CodeCount.ranked(
            tally(counted.map { Set($0.afterFindings.map(\.code)) }), limit: 5)
        n.symptoms = CodeCount.ranked(tally(counted.map { Set($0.symptoms.map(\.code)) }))

        for seizure in counted {
            switch seizure.status {
            case "complete":
                if History.kindKey(seizure) != nil { n.fully += 1 } else { n.partly += 1 }
            default: n.noDetails += 1
            }
        }
        if n.seizures > 0 {
            let share = Double(n.fully) / Double(n.seizures)
            n.confidence = share >= 0.8 ? .high : share >= 0.5 ? .medium : .low
        }

        var doses: [String: DoseNumbers] = [:]
        let rescue = Set(input.medications.filter(\.isRescue).map(\.id))
        for log in input.doseLogs where period.contains(day: day(of: log, zone: zone)) {
            var numbers = doses[log.medicationId] ?? DoseNumbers(medicationId: log.medicationId)
            switch log.status {
            case "taken": numbers.taken += 1
            case "early": numbers.early += 1
            case "late": numbers.late += 1
            case "assumed": numbers.assumed += 1
            case "missed": numbers.missed += 1
            default: break
            }
            doses[log.medicationId] = numbers
            if rescue.contains(log.medicationId), ["taken", "early", "late"].contains(log.status) {
                n.rescueUses += 1
            }
        }
        n.doses = doses.values.sorted { $0.medicationId < $1.medicationId }

        let checkIns = input.wellbeing.filter { period.contains(day: $0.dayKey) }
        n.wellbeingEntries = checkIns.count
        n.wellbeingDays = Set(checkIns.map(\.dayKey)).count
        n.moods = scaleSpread(checkIns)
        n.feelings = CodeCount.ranked(
            Dictionary(
                checkIns.flatMap { Set($0.feelings) }.map { ($0, 1) }, uniquingKeysWith: +))
        n.openQuestions = input.questions.filter(\.isOpen)
            .sorted { ($0.createdAtMs, $0.id) < ($1.createdAtMs, $1.id) }
        clinical(&n, counted: counted, days: days, input: input)
        return n
    }

    static let bilateralTypes: Set<String> = [
        "focal_to_bilateral_tonic_clonic", "unknown_bilateral_tonic_clonic", "g.tonic_clonic",
    ]

    /// `left`, `right`, `both` or `notGiven` from a symptom's places and direction (N8c): only
    /// sides that were marked count, never a guess.
    public static func side(_ entry: SymptomEntry) -> String {
        let sides = Set(entry.places.compactMap(\.side) + [entry.direction].compactMap { $0 })
            .intersection([BodyPlace.left, BodyPlace.right])
        switch sides.count {
        case 2: return "both"
        case 1: return sides.first ?? "notGiven"
        default: return "notGiven"
        }
    }

    /// The native additions (docs/spec/reports.md#for-the-neurologist-and-the-surgical-team).
    private static func clinical(
        _ n: inout ReportNumbers, counted: [SeizureRecord], days: [String], input: ReportInput
    ) {
        let zone = input.period.zone
        if n.periodDays > 0 {
            n.per28Days =
                (Double(n.seizures) * 28 / Double(n.periodDays) * 10).rounded(
                    .toNearestOrAwayFromZero) / 10
        }
        if n.previousPeriodSeizures > 0 {
            n.changePercent = Int(
                (Double(n.seizures - n.previousPeriodSeizures) * 100
                    / Double(n.previousPeriodSeizures)).rounded(.toNearestOrAwayFromZero))
        }
        var run = 0
        var longest = 0
        let seizureDays = Set(days)
        for day in input.period.days {
            if seizureDays.contains(day) {
                run = 0
            } else {
                run += 1
                longest = max(longest, run)
            }
        }
        n.longestFreeDays = longest
        n.lastSeizureDay = days.last
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var firstSigns: [String: Int] = [:]
        var recoveries: [Int] = []
        for seizure in counted {
            if let type = seizure.ilae2025.flatMap(Ilae.type), bilateralTypes.contains(type) {
                n.bilateralTonicClonic += 1
            }
            let hour = calendar.component(
                .hour, from: Date(timeIntervalSince1970: Double(seizure.start.atMs) / 1000))
            let part =
                hour >= 22 || hour < 6
                ? "night" : hour < 12 ? "morning" : hour < 18 ? "afternoon" : "evening"
            n.timeOfDay[part, default: 0] += 1
            if let first = seizure.symptoms.min(by: { ($0.order, $0.id) < ($1.order, $1.id) }) {
                firstSigns[first.code, default: 0] += 1
                n.firstSignSide[side(first), default: 0] += 1
            }
            if seizure.auraEnd != nil
                || seizure.symptoms.contains(where: { $0.phase == SymptomPhase.aura.rawValue })
            {
                n.withAura += 1
            }
            if let recovery = SeizureLengths(seizure.phases).recoverySec {
                recoveries.append(recovery)
            }
            if seizure.video != nil { n.withVideo += 1 }
            if seizure.stored["eegSessionId"]?.stringValue != nil { n.inEegSession += 1 }
        }
        n.firstSigns = CodeCount.ranked(firstSigns, limit: 5)
        if !recoveries.isEmpty {
            let sorted = recoveries.sorted()
            let middle = sorted.count / 2
            let median =
                sorted.count % 2 == 1
                ? sorted[middle]
                : Int(
                    (Double(sorted[middle - 1] + sorted[middle]) / 2).rounded(
                        .toNearestOrAwayFromZero))
            n.recovery = RecoveryNumbers(
                median: median, shortest: sorted[0], longest: sorted[sorted.count - 1],
                count: sorted.count)
        }
        let all = input.seizures.filter { !$0.cancelled && $0.status != "in_progress" }
        // 28 calendar days either side, by the calendar (never 24-hour steps).
        func moved(_ ms: Int64, _ days: Int) -> Int64 {
            let date = Date(timeIntervalSince1970: Double(ms) / 1000)
            let result = calendar.date(byAdding: .day, value: days, to: date) ?? date
            return Int64((result.timeIntervalSince1970 * 1000).rounded())
        }
        n.changeEffects = input.medicationChanges
            .filter { input.period.contains(ms: $0.effectiveAtMs) }
            .sorted { ($0.effectiveAtMs, $0.id) < ($1.effectiveAtMs, $1.id) }
            .map { change in
                let at = change.effectiveAtMs
                return ChangeEffect(
                    changeId: change.id,
                    before: all.filter { $0.start.atMs >= moved(at, -28) && $0.start.atMs < at }
                        .count,
                    after: all.filter { $0.start.atMs >= at && $0.start.atMs < moved(at, 28) }
                        .count)
            }
    }

    /// How many seizures had each code (a code once per seizure).
    private static func tally(_ sets: [Set<String>]) -> [String: Int] {
        var counts: [String: Int] = [:]
        for set in sets { for code in set { counts[code, default: 0] += 1 } }
        return counts
    }

    // MARK: R-2, R-3, R-4

    /// The event log: counted seizures oldest first, and the medication changes in the period.
    public static func eventLog(_ input: ReportInput) -> (
        seizures: [SeizureRecord], changes: [MedicationChange]
    ) {
        (
            counted(input.seizures, in: input.period),
            input.medicationChanges.filter { input.period.contains(ms: $0.effectiveAtMs) }
                .sorted { ($0.effectiveAtMs, $0.id) < ($1.effectiveAtMs, $1.id) }
        )
    }

    /// The month's days (`YYYY-MM-DD`) with their counted seizures, every day of the month listed.
    public static func monthlyDiary(month: String, seizures: [SeizureRecord], zone: TimeZone)
        -> [(day: String, seizures: [SeizureRecord])]?
    {
        guard month.count == 7, let first = LocalDates.parseDate("\(month)-01", zone: zone) else {
            return nil
        }
        var days: [String] = []
        var day = LocalDates.dateKey(ms: first, zone: zone)
        while day.hasPrefix(month) {
            days.append(day)
            guard let next = LocalDates.addingDays(1, to: day, zone: zone) else { break }
            day = next
        }
        guard let last = days.last, let period = ReportPeriod(from: days[0], to: last, zone: zone)
        else { return nil }
        let counted = counted(seizures, in: period)
        let byDay = Dictionary(grouping: counted) {
            LocalDates.dateKey(ms: $0.start.atMs, zone: zone)
        }
        return days.map { ($0, byDay[$0] ?? []) }
    }

    /// The check-in scale's steps, in order, from the shipped catalogue.
    static let scale: [String] = (try? Catalogue.bundled())?.moods ?? []

    static func scaleSpread(_ checkIns: [WellbeingEntry]) -> [CodeCount] {
        guard !checkIns.isEmpty else { return [] }
        let counts = Dictionary(checkIns.map { ($0.moodCode, 1) }, uniquingKeysWith: +)
        let unknown = counts.filter { !scale.contains($0.key) }
        return scale.map { CodeCount(code: $0, count: counts[$0] ?? 0) }
            + CodeCount.ranked(unknown)
    }

    /// One EEG session in time order: its activities and the seizures whose Start falls inside it.
    public enum EegLine: Sendable, Equatable {
        case activity(EegActivity)
        case seizure(SeizureRecord)

        public var atMs: Int64 {
            switch self {
            case .activity(let activity): activity.startMs
            case .seizure(let seizure): seizure.start.atMs
            }
        }
    }

    public static func eegDiary(
        session: EegSession, activities: [EegActivity], seizures: [SeizureRecord], nowMs: Int64
    ) -> [EegLine] {
        let end = session.actualEndMs ?? session.plannedEndMs ?? nowMs
        let lines =
            activities.filter { $0.sessionId == session.id }.map(EegLine.activity)
            + seizures.filter {
                !$0.cancelled && $0.start.atMs >= session.startMs && $0.start.atMs <= end
            }.map(EegLine.seizure)
        return lines.sorted { $0.atMs < $1.atMs }
    }
}

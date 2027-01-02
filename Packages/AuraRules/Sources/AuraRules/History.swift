// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// What History shows: kinds, the list and its filters and pages, the bars of the trend chart, the
/// average and upper limit, the period, and the timeline (docs/spec/history.md). All pure, so the
/// same numbers feed the screens and, later, the reports.
public enum History {
    // MARK: Kind

    /// `profile:<id>`, else `ilae2025:<type>`, else `nil` (not classified).
    public static func kindKey(profileId: String?, ilae: IlaeAnswers?) -> String? {
        if let profileId { return "profile:\(profileId)" }
        return ilae.flatMap(Ilae.type).map { "ilae2025:\($0)" }
    }

    public static func kindKey(_ seizure: SeizureRecord) -> String? {
        kindKey(profileId: seizure.profile?.id, ilae: seizure.ilae2025)
    }

    /// Only the times were saved, or it has no kind.
    public static func needsDetails(status: String, kindKey: String?) -> Bool {
        status == "recorded" || kindKey == nil
    }

    public struct Kind: Sendable, Equatable, Hashable {
        public let key: String
        public let name: String
    }

    /// The kinds that occur, for the filter and the colours: profiles first in their order (named
    /// as they are now), a profile that is gone after them (named as saved), then ILAE types; by
    /// name within each.
    /// - Parameters:
    ///   - keys: each seizure's kind key and the profile name it was saved with.
    ///   - profiles: the profiles in their order (`position`).
    ///   - typeName: the name of an ILAE 2025 type code.
    public static func kinds(
        of keys: [(key: String?, savedName: String?)],
        profiles: [(id: String, name: String)],
        typeName: (String) -> String
    ) -> [Kind] {
        var named: [String: String] = [:]
        for (key, savedName) in keys {
            guard let key, named[key] == nil else { continue }
            if key.hasPrefix("profile:") {
                named[key] = savedName ?? String(key.dropFirst("profile:".count))
            } else {
                named[key] = typeName(String(key.dropFirst("ilae2025:".count)))
            }
        }
        for profile in profiles where named["profile:\(profile.id)"] != nil {
            named["profile:\(profile.id)"] = profile.name
        }
        func rank(_ key: String) -> Int {
            guard key.hasPrefix("profile:") else { return profiles.count + 1 }
            return profiles.firstIndex { "profile:\($0.id)" == key } ?? profiles.count
        }
        return named.map { Kind(key: $0.key, name: $0.value) }.sorted {
            let (a, b) = (rank($0.key), rank($1.key))
            if a != b { return a < b }
            let byName = $0.name.localizedCompare($1.name)
            return byName == .orderedSame ? $0.key < $1.key : byName == .orderedAscending
        }
    }

    /// Slot 1 for no kind; then 2 to 8, repeating after seven kinds.
    public static func series(of key: String?, in kinds: [String]) -> Int {
        guard let key, let index = kinds.firstIndex(of: key) else { return 1 }
        return index % 7 + 2
    }

    // MARK: List

    public enum KindFilter: Sendable, Equatable, Hashable {
        case all
        case notClassified
        case kind(String)
    }

    public struct Filters: Sendable, Equatable, Hashable {
        public var kind: KindFilter = .all
        /// From and To: a local day `YYYY-MM-DD` or moment `YYYY-MM-DDTHH:mm`, or empty for no
        /// limit (docs/spec/history.md#list 2).
        public var from = ""
        public var to = ""
        public var needsDetails = false

        public init(
            kind: KindFilter = .all, from: String = "", to: String = "", needsDetails: Bool = false
        ) {
            self.kind = kind
            self.from = from
            self.to = to
            self.needsDetails = needsDetails
        }

        public var isActive: Bool { self != Filters() }
    }

    /// A seizure as the list and the charts see it.
    public struct Entry: Sendable, Equatable, Identifiable {
        public var id: String
        public var startMs: Int64
        public var status: String
        public var kindKey: String?
        public var cancelled: Bool
        public var seizureLengthSec: Int?
        public var isEmergencyStop: Bool
        /// The record's last mark, for the cluster rule's overlap (D-35); nil when unknown.
        public var endMs: Int64?

        public init(
            id: String, startMs: Int64, status: String = "complete", kindKey: String? = nil,
            cancelled: Bool = false, seizureLengthSec: Int? = nil, isEmergencyStop: Bool = false,
            endMs: Int64? = nil
        ) {
            self.endMs = endMs
            self.id = id
            self.startMs = startMs
            self.status = status
            self.kindKey = kindKey
            self.cancelled = cancelled
            self.seizureLengthSec = seizureLengthSec
            self.isEmergencyStop = isEmergencyStop
        }

        public var span: ClusterSpan { ClusterSpan(startMs: startMs, endMs: endMs) }

        public init(_ seizure: SeizureRecord) {
            self.init(
                id: seizure.id, startMs: seizure.phases.startMs, status: seizure.status,
                kindKey: History.kindKey(seizure), cancelled: seizure.cancelled,
                seizureLengthSec: SeizureLengths(seizure.phases).seizureLengthSec,
                isEmergencyStop: seizure.isEmergencyStop,
                endMs: ClusterSpan(
                    phases: seizure.phases, inProgress: seizure.status == "in_progress"
                ).endMs)
        }

        public var needsDetails: Bool { History.needsDetails(status: status, kindKey: kindKey) }
    }

    /// Newest first; the same start by id.
    /// Recorded Twice (D-35): each record of one person whose times overlap another's, with the
    /// ids of the others. Cancelled recordings take no part. Pass one person's entries.
    public static func recordedTwice(_ entries: [Entry]) -> [String: [String]] {
        let shown = entries.filter { !$0.cancelled }
        let others = Cluster.recordedTwice(shown.map(\.span))
        var result: [String: [String]] = [:]
        for (index, entry) in shown.enumerated() where !others[index].isEmpty {
            result[entry.id] = others[index].map { shown[$0].id }
        }
        return result
    }

    public static func newestFirst(_ entries: [Entry]) -> [Entry] {
        entries.sorted { $0.startMs != $1.startMs ? $0.startMs > $1.startMs : $0.id < $1.id }
    }

    /// The entries that pass every filter, in the order given. Days are the local day of the start.
    public static func filter(_ entries: [Entry], _ filters: Filters, zone: TimeZone) -> [Entry] {
        entries.filter { entry in
            switch filters.kind {
            case .all: break
            case .notClassified: if entry.kindKey != nil { return false }
            case .kind(let key): if entry.kindKey != key { return false }
            }
            if filters.needsDetails && !entry.needsDetails { return false }
            if let from = limit(filters.from, zone: zone), entry.startMs < from.startMs {
                return false
            }
            if let to = limit(filters.to, zone: zone), entry.startMs >= to.endMs { return false }
            return true
        }
    }

    /// A From or To limit: a local day (`YYYY-MM-DD`, the whole day) or a local moment
    /// (`YYYY-MM-DDTHH:mm`, the whole minute). Empty or unreadable: no limit.
    static func limit(_ text: String, zone: TimeZone) -> (startMs: Int64, endMs: Int64)? {
        guard !text.isEmpty else { return nil }
        let parts = text.split(separator: "T", maxSplits: 1).map(String.init)
        if parts.count == 2 {
            guard let start = LocalDates.instant(day: parts[0], time: parts[1], zone: zone) else {
                return nil
            }
            return (start, start + 60_000)
        }
        return LocalDates.dayBounds(text, zone: zone).map { ($0.startMs, $0.nextDayStartMs) }
    }

    /// The moment text for a From or To picker, to the minute.
    public static func moment(_ ms: Int64, zone: TimeZone) -> String {
        let day = LocalDates.dateKey(ms: ms, zone: zone)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents(
            [.hour, .minute], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return String(format: "%@T%02d:%02d", day, parts.hour ?? 0, parts.minute ?? 0)
    }

    public struct Page: Sendable, Equatable {
        /// The positions shown, 0-based, within the list.
        public let range: Range<Int>
        /// 1-based, kept within the pages that exist.
        public let page: Int
        public let pages: Int
    }

    public static let pageSizes = 5...100
    public static let defaultPageSize = 20

    public static func page(count: Int, page: Int, size: Int) -> Page {
        let per = max(1, size)
        let pages = max(1, (count + per - 1) / per)
        let at = min(pages, max(1, page))
        let start = min(count, (at - 1) * per)
        return Page(range: start..<min(count, start + per), page: at, pages: pages)
    }

    // MARK: Bars

    public enum BarSize: String, Sendable, Equatable {
        case day, week, month
    }

    /// Days up to 45, weeks up to 200, then months.
    public static func barSize(days: Double) -> BarSize {
        days <= 45 ? .day : days <= 200 ? .week : .month
    }

    public struct Bar: Sendable, Equatable {
        /// The first local day of the bar.
        public let day: String
        public let startMs: Int64
        public var count: Int
        /// Seizures at or over the alert time, or stopped by the emergency rule.
        public var long: Int
    }

    /// The first day of the day, week (Monday) or month that holds `day`.
    public static func barStart(_ day: String, size: BarSize, zone: TimeZone) -> String {
        switch size {
        case .day:
            return day
        case .month:
            return String(day.prefix(8)) + "01"
        case .week:
            let weekday = LocalDates.weekday(of: day, zone: zone) ?? 1
            return LocalDates.addingDays(-((weekday + 6) % 7), to: day, zone: zone) ?? day
        }
    }

    private static func nextBar(_ day: String, size: BarSize, zone: TimeZone) -> String? {
        switch size {
        case .day: return LocalDates.addingDays(1, to: day, zone: zone)
        case .week: return LocalDates.addingDays(7, to: day, zone: zone)
        case .month:
            guard let year = Int(day.prefix(4)), let month = Int(day.dropFirst(5).prefix(2))
            else { return nil }
            return month == 12
                ? String(format: "%04d-01-01", year + 1)
                : String(format: "%04d-%02d-01", year, month + 1)
        }
    }

    /// Every bar from the one holding `fromMs` to the one holding `toMs`, the empty ones too. A
    /// bar the period cuts into counts all its seizures. Cancelled seizures are not counted.
    public static func bars(
        _ entries: [Entry], fromMs: Int64, toMs: Int64, size: BarSize, plan: EmergencyPlan,
        zone: TimeZone
    ) -> [Bar] {
        var bars: [Bar] = []
        var day = barStart(LocalDates.dateKey(ms: fromMs, zone: zone), size: size, zone: zone)
        while let start = LocalDates.parseDate(day, zone: zone), start <= toMs {
            bars.append(Bar(day: day, startMs: start, count: 0, long: 0))
            guard let next = nextBar(day, size: size, zone: zone) else { break }
            day = next
        }
        let index = Dictionary(
            bars.enumerated().map { ($1.day, $0) }, uniquingKeysWith: { first, _ in first })
        for entry in entries where !entry.cancelled {
            let key = barStart(
                LocalDates.dateKey(ms: entry.startMs, zone: zone), size: size, zone: zone)
            guard let at = index[key] else { continue }
            bars[at].count += 1
            if SeizureLengths.isLong(
                seizureLengthSec: entry.seizureLengthSec, isEmergencyStop: entry.isEmergencyStop,
                plan: plan)
            {
                bars[at].long += 1
            }
        }
        return bars
    }

    // MARK: Average and upper limit

    /// The average per bar (only with at least one seizure) and the upper limit, average +
    /// 3√average (only with 7 bars or more and an average above 0).
    public static func lines(counts: [Int]) -> (average: Double?, limit: Double?) {
        let total = counts.reduce(0, +)
        guard total > 0, !counts.isEmpty else { return (nil, nil) }
        let average = Double(total) / Double(counts.count)
        let limit = counts.count >= 7 ? average + 3 * average.squareRoot() : nil
        return (average, limit)
    }

    // MARK: Danger flags

    /// The danger flags of counted seizures (cancelled ones are not counted and get none).
    public static func dangerFlags(_ entries: [Entry], plan: EmergencyPlan) -> [String: DangerFlags]
    {
        let counted = entries.filter { !$0.cancelled }.sorted {
            $0.startMs != $1.startMs ? $0.startMs < $1.startMs : $0.id < $1.id
        }
        var flags = Cluster.flags(
            for: counted.map {
                ClusterInput(
                    id: $0.id, startMs: $0.startMs, seizureLengthSec: $0.seizureLengthSec,
                    isEmergencyStop: $0.isEmergencyStop, endMs: $0.endMs)
            }, plan: plan)
        for entry in entries where entry.cancelled {
            flags[entry.id] = DangerFlags(flags: [], clusterCount: 0)
        }
        return flags
    }

    // MARK: Period

    public enum View: String, Sendable, Equatable, Hashable {
        case trend, timeline

        public var steps: [Int] { self == .trend ? [7, 14, 30, 91, 182, 365] : [1, 7, 30, 91] }
        public var firstStep: Int { self == .trend ? 2 : 1 }
    }

    /// The period a chart shows: a number of days ending at the end of a local day, or a From–To
    /// period of one's own. − + ◀ ▶ Today each clear From–To.
    public struct Period: Sendable, Equatable, Hashable {
        public let view: View
        public private(set) var step: Int
        /// The last day shown, `YYYY-MM-DD`.
        public private(set) var lastDay: String
        public private(set) var custom: ClosedRange<Int64>?
        public let zone: TimeZone

        public init(view: View, today: String, zone: TimeZone) {
            self.view = view
            step = view.firstStep
            lastDay = today
            self.zone = zone
        }

        /// The days of the step, or of a From–To period rounded up.
        public var days: Int {
            guard let custom else { return view.steps[step] }
            return max(
                1, Int((Double(custom.upperBound - custom.lowerBound) / 86_400_000).rounded(.up)))
        }

        /// The length in days, not rounded (for the bar size).
        public var span: Double {
            guard let custom else { return Double(view.steps[step]) }
            return Double(custom.upperBound - custom.lowerBound) / 86_400_000
        }

        public var firstDay: String {
            LocalDates.addingDays(-(days - 1), to: lastDay, zone: zone) ?? lastDay
        }

        public var fromMs: Int64 {
            custom?.lowerBound ?? LocalDates.parseDate(firstDay, zone: zone) ?? 0
        }

        /// The last instant of the last day (or To).
        public var toMs: Int64 {
            custom?.upperBound
                ?? ((LocalDates.dayBounds(lastDay, zone: zone)?.nextDayStartMs ?? 1) - 1)
        }

        public var canZoomOut: Bool { custom != nil || step < view.steps.count - 1 }
        public var canZoomIn: Bool { custom != nil || step > 0 }
        public func canGoLater(today: String) -> Bool { custom != nil || lastDay < today }

        public mutating func zoomOut() {
            if custom == nil { step = min(view.steps.count - 1, step + 1) }
            custom = nil
        }

        public mutating func zoomIn() {
            if custom == nil { step = max(0, step - 1) }
            custom = nil
        }

        /// ◀ (-1) or ▶ (+1): half the days, at least one; never past today.
        public mutating func move(_ direction: Int, today: String) {
            // Half the days, a half rounded up.
            let by = max(1, (days + 1) / 2)
            custom = nil
            let moved = LocalDates.addingDays(direction * by, to: lastDay, zone: zone) ?? lastDay
            lastDay = min(moved, today)
        }

        public mutating func goToday(_ today: String) {
            custom = nil
            lastDay = today
        }

        /// A From–To period; refused (false) unless To is after From.
        @discardableResult
        public mutating func setCustom(fromMs: Int64, toMs: Int64) -> Bool {
            guard toMs > fromMs else { return false }
            custom = fromMs...toMs
            return true
        }

        public mutating func clearCustom() { custom = nil }
    }

    // MARK: Timeline

    public enum Zoom: String, Sendable, Equatable {
        case day, week, month, quarter
    }

    public static func zoom(days: Double) -> Zoom {
        days <= 1.5 ? .day : days <= 10 ? .week : days <= 45 ? .month : .quarter
    }

    public struct BetweenInput: Sendable, Equatable {
        public var id: String
        public var atMs: Int64
        public var code: String
        public init(id: String, atMs: Int64, code: String) {
            self.id = id
            self.atMs = atMs
            self.code = code
        }
    }

    public struct ChangeInput: Sendable, Equatable {
        public var id: String
        public var atMs: Int64
        public var isBaseline: Bool
        public var medicationId: String
        public var name: String
        public var type: String
        public init(
            id: String, atMs: Int64, isBaseline: Bool, medicationId: String, name: String,
            type: String
        ) {
            self.id = id
            self.atMs = atMs
            self.isBaseline = isBaseline
            self.medicationId = medicationId
            self.name = name
            self.type = type
        }
    }

    public struct DoseInput: Sendable, Equatable {
        public var id: String
        public var atMs: Int64
        public var status: String
        public var medicationId: String
        public init(id: String, atMs: Int64, status: String, medicationId: String) {
            self.id = id
            self.atMs = atMs
            self.status = status
            self.medicationId = medicationId
        }
    }

    public enum ItemKind: String, Sendable, Equatable {
        case seizure, between, medication, missed
    }

    public struct Item: Sendable, Equatable, Identifiable {
        public let kind: ItemKind
        public let id: String
        public let atMs: Int64
        /// The seizure entry, a between-seizures code, or a medicine (id, name, change type).
        public let entry: Entry?
        public let code: String?
        public let medicationId: String?
        public let name: String?
        public let change: String?
    }

    /// Everything from `fromMs` to `toMs`, both inclusive, in time order (then by id): counted
    /// seizures, between-seizures entries, medicine changes (not the baseline), and missed doses of
    /// this patient's medicines.
    public static func timelineItems(
        seizures: [Entry], between: [BetweenInput], changes: [ChangeInput], doses: [DoseInput],
        medications: [String: String], fromMs: Int64, toMs: Int64
    ) -> [Item] {
        let within = { (at: Int64) in at >= fromMs && at <= toMs }
        var items: [Item] = []
        for seizure in seizures where !seizure.cancelled && within(seizure.startMs) {
            items.append(
                Item(
                    kind: .seizure, id: seizure.id, atMs: seizure.startMs, entry: seizure,
                    code: nil, medicationId: nil, name: nil, change: nil))
        }
        for entry in between where within(entry.atMs) {
            items.append(
                Item(
                    kind: .between, id: entry.id, atMs: entry.atMs, entry: nil, code: entry.code,
                    medicationId: nil, name: nil, change: nil))
        }
        for change in changes where !change.isBaseline && within(change.atMs) {
            items.append(
                Item(
                    kind: .medication, id: change.id, atMs: change.atMs, entry: nil, code: nil,
                    medicationId: change.medicationId, name: change.name, change: change.type))
        }
        for dose in doses
        where dose.status == "missed" && within(dose.atMs) && medications[dose.medicationId] != nil
        {
            items.append(
                Item(
                    kind: .missed, id: dose.id, atMs: dose.atMs, entry: nil, code: nil,
                    medicationId: dose.medicationId, name: medications[dose.medicationId],
                    change: nil))
        }
        return items.sorted { $0.atMs != $1.atMs ? $0.atMs < $1.atMs : $0.id < $1.id }
    }

    /// One circle on the timeline: the seizures of one local day (one seizure in the day zoom).
    public struct Circle: Sendable, Equatable, Identifiable {
        /// The earliest seizure's id: the circle opens it.
        public let first: String
        public let ids: [String]
        /// The mean of the starts.
        public let atMs: Int64
        public var count: Int { ids.count }
        /// 0 to 1: the longest seizure's length against 12 minutes (no end counts as 0).
        public let size: Double
        public let series: Int
        /// Some seizure in it has no end.
        public let open: Bool
        public let long: Bool
        public var id: String { first }

        /// In points: larger for longer seizures, never too small for its number.
        public var radius: Double { max(count > 9 ? 9 : 7.5, 4 + size * 9) }
    }

    public static func size(seconds: Int?) -> Double { min(1, Double(seconds ?? 0) / 720) }

    /// Same-day seizures share one circle; in the day zoom each has its own. In time order.
    public static func circles(
        _ entries: [Entry], zoom: Zoom, kinds: [String], plan: EmergencyPlan, zone: TimeZone
    ) -> [Circle] {
        var groups: [String: [Entry]] = [:]
        for entry in entries where !entry.cancelled {
            let key = zoom == .day ? entry.id : LocalDates.dateKey(ms: entry.startMs, zone: zone)
            groups[key, default: []].append(entry)
        }
        let circles = groups.values.map { found -> Circle in
            let members = found.sorted {
                $0.startMs != $1.startMs ? $0.startMs < $1.startMs : $0.id < $1.id
            }
            var longest = members[0]
            for member in members.dropFirst()
            where size(seconds: member.seizureLengthSec) > size(seconds: longest.seizureLengthSec) {
                longest = member
            }
            let mean = members.reduce(0.0) { $0 + Double($1.startMs) } / Double(members.count)
            return Circle(
                first: members[0].id, ids: members.map(\.id), atMs: Int64(mean.rounded()),
                size: size(seconds: longest.seizureLengthSec),
                series: series(of: longest.kindKey, in: kinds),
                open: members.contains { $0.seizureLengthSec == nil },
                long: members.contains {
                    SeizureLengths.isLong(
                        seizureLengthSec: $0.seizureLengthSec, isEmergencyStop: $0.isEmergencyStop,
                        plan: plan)
                })
        }
        return circles.sorted { $0.atMs != $1.atMs ? $0.atMs < $1.atMs : $0.first < $1.first }
    }

    /// The lane of each circle (0 or 1), in the order given (time order): a circle closer than 4
    /// points to the one before it steps down to lane 1 when that one is in lane 0.
    public static func lanes(x: [Double], radii: [Double]) -> [Int] {
        var lanes: [Int] = []
        for index in x.indices {
            guard index > 0 else {
                lanes.append(0)
                continue
            }
            let overlaps = x[index] - x[index - 1] < radii[index] + radii[index - 1] + 4
            lanes.append(overlaps && lanes[index - 1] == 0 ? 1 : 0)
        }
        return lanes
    }
}

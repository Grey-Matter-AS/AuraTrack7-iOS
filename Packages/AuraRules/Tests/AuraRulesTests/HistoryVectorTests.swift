// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraRules

/// History's vectors (docs/spec/history.md, `history.json`).
@Suite struct HistoryVectorTests {
    static let cases = Vectors.cases("history")

    @Test func theFileHasCases() {
        #expect(Self.cases.count >= 50)
    }

    @Test(arguments: cases)
    func historyCase(_ vector: VectorCase) throws {
        let input = vector.input
        let expected = vector.expected
        let zone = Vectors.zone(input["zone"]?.stringValue)
        let id = vector.id
        switch input["op"]?.stringValue {
        case "kind":
            let key = History.kindKey(
                profileId: input["profile"]?["id"]?.stringValue,
                ilae: IlaeAnswers(json: input["ilae2025"]))
            #expect(key == expected["key"]?.stringValue, "\(id)")
            let needs = History.needsDetails(
                status: input["status"]?.stringValue ?? "", kindKey: key)
            #expect(needs == expected["needsDetails"]?.boolValue, "\(id)")
        case "kinds":
            let names = input["typeNames"]?.objectValue ?? [:]
            let keys = (input["seizures"]?.arrayValue ?? []).map {
                seizure -> (key: String?, savedName: String?) in
                (
                    History.kindKey(
                        profileId: seizure["profile"]?["id"]?.stringValue,
                        ilae: IlaeAnswers(json: seizure["ilae2025"])),
                    seizure["profile"]?["name"]?.stringValue
                )
            }
            let profiles = (input["profiles"]?.arrayValue ?? [])
                .sorted { ($0["position"]?.intValue ?? 0) < ($1["position"]?.intValue ?? 0) }
                .map { (id: $0["id"]?.stringValue ?? "", name: $0["name"]?.stringValue ?? "") }
            let kinds = History.kinds(of: keys, profiles: profiles) {
                names[$0]?.stringValue ?? $0
            }
            let order = kinds.map(\.key)
            let got: [JSONValue] = kinds.map {
                .object([
                    "key": .string($0.key), "name": .string($0.name),
                    "series": .int(History.series(of: $0.key, in: order)),
                ])
            }
            #expect(got == expected["kinds"]?.arrayValue, "\(id)")
            #expect(History.series(of: nil, in: order) == expected["noKindSeries"]?.intValue)
        case "list":
            let entries = (input["seizures"]?.arrayValue ?? []).map { Self.entry($0, zone: zone) }
            let filters = Self.filters(input["filters"])
            let got = History.filter(History.newestFirst(entries), filters, zone: zone).map(\.id)
            #expect(got == Self.strings(expected["ids"]), "\(id)")
        case "page":
            let count = input["count"]?.intValue ?? 0
            let page = History.page(
                count: count, page: input["page"]?.intValue ?? 1,
                size: input["size"]?.intValue ?? 20)
            #expect(page.page == expected["page"]?.intValue, "\(id)")
            #expect(page.pages == expected["pages"]?.intValue, "\(id)")
            let items = Array(1...max(1, count))[page.range.clamped(to: 0..<count)]
            #expect(Array(items) == (expected["items"]?.arrayValue ?? []).compactMap(\.intValue))
        case "barSize":
            let size = History.barSize(days: input["days"]?.doubleValue ?? 0)
            #expect(size.rawValue == expected["size"]?.stringValue, "\(id)")
        case "bars":
            let entries = (input["seizures"]?.arrayValue ?? []).map { Self.entry($0, zone: zone) }
            let bars = History.bars(
                entries, fromMs: Self.instant(input["from"], zone),
                toMs: Self.instant(input["to"], zone),
                size: History.BarSize(rawValue: input["size"]?.stringValue ?? "") ?? .day,
                plan: EmergencyPlan(EmergencySettings(json: input["plan"])), zone: zone)
            let got: [JSONValue] = bars.map {
                .object(["day": .string($0.day), "count": .int($0.count), "long": .int($0.long)])
            }
            #expect(got == expected["bars"]?.arrayValue, "\(id)")
        case "lines":
            let lines = History.lines(
                counts: (input["counts"]?.arrayValue ?? []).compactMap(\.intValue))
            Self.expectClose(lines.average, expected["average"], id)
            Self.expectClose(lines.limit, expected["limit"], id)
        case "period":
            try periodCase(input, expected, zone: zone, id: id)
        case "zoom":
            let zoom = History.zoom(days: input["days"]?.doubleValue ?? 0)
            #expect(zoom.rawValue == expected["zoom"]?.stringValue, "\(id)")
        case "timeline":
            let seizures = (input["seizures"]?.arrayValue ?? []).map { Self.entry($0, zone: zone) }
            let between = (input["between"]?.arrayValue ?? []).map {
                History.BetweenInput(
                    id: $0["id"]?.stringValue ?? "", atMs: Self.instant($0["at"], zone),
                    code: $0["code"]?.stringValue ?? "")
            }
            let changes = (input["changes"]?.arrayValue ?? []).map {
                History.ChangeInput(
                    id: $0["id"]?.stringValue ?? "", atMs: Self.instant($0["at"], zone),
                    isBaseline: $0["isBaseline"]?.boolValue ?? false,
                    medicationId: $0["medicationId"]?.stringValue ?? "",
                    name: $0["name"]?.stringValue ?? "", type: $0["type"]?.stringValue ?? "")
            }
            let doses = (input["doses"]?.arrayValue ?? []).map {
                History.DoseInput(
                    id: $0["id"]?.stringValue ?? "", atMs: Self.instant($0["at"], zone),
                    status: $0["status"]?.stringValue ?? "",
                    medicationId: $0["medicationId"]?.stringValue ?? "")
            }
            let medications = Dictionary(
                uniqueKeysWithValues: Self.strings(input["medications"]).map { ($0, $0) })
            let items = History.timelineItems(
                seizures: seizures, between: between, changes: changes, doses: doses,
                medications: medications, fromMs: Self.instant(input["from"], zone),
                toMs: Self.instant(input["to"], zone))
            let got: [JSONValue] = items.map {
                .object(["kind": .string($0.kind.rawValue), "id": .string($0.id)])
            }
            #expect(got == expected["items"]?.arrayValue, "\(id)")
        case "circles":
            let entries = (input["seizures"]?.arrayValue ?? []).map { Self.entry($0, zone: zone) }
            let circles = History.circles(
                entries, zoom: History.Zoom(rawValue: input["zoom"]?.stringValue ?? "") ?? .week,
                kinds: Self.strings(input["kinds"]), plan: EmergencyPlan(), zone: zone)
            let want = expected["circles"]?.arrayValue ?? []
            #expect(circles.count == want.count, "\(id)")
            for (circle, expected) in zip(circles, want) {
                #expect(circle.first == expected["first"]?.stringValue, "\(id)")
                #expect(circle.atMs == Self.instant(expected["at"], zone), "\(id)")
                #expect(circle.count == expected["count"]?.intValue, "\(id)")
                Self.expectClose(circle.size, expected["size"], id)
                #expect(circle.series == expected["series"]?.intValue, "\(id)")
                #expect(circle.open == expected["open"]?.boolValue, "\(id)")
                #expect(circle.long == expected["long"]?.boolValue, "\(id)")
            }
        case "lanes":
            let circles = input["circles"]?.arrayValue ?? []
            let radii = circles.map {
                History.Circle(
                    first: "", ids: Array(repeating: "", count: $0["count"]?.intValue ?? 1),
                    atMs: 0, size: $0["size"]?.doubleValue ?? 0, series: 1, open: false,
                    long: false
                ).radius
            }
            let want = (expected["radii"]?.arrayValue ?? []).compactMap(\.doubleValue)
            #expect(radii == want, "\(id)")
            let lanes = History.lanes(
                x: circles.compactMap { $0["x"]?.doubleValue }, radii: radii)
            #expect(lanes == (expected["lanes"]?.arrayValue ?? []).compactMap(\.intValue))
        case "danger":
            let entries = (input["seizures"]?.arrayValue ?? []).map { Self.entry($0, zone: zone) }
            let flags = History.dangerFlags(
                entries, plan: EmergencyPlan(EmergencySettings(json: input["plan"])))
            for (key, want) in expected["flags"]?.objectValue ?? [:] {
                #expect(
                    flags[key]?.flags.map(\.rawValue) == Self.strings(want), "\(id) \(key)")
            }
        default:
            Issue.record("\(id): unknown op")
        }
    }

    private func periodCase(
        _ input: JSONValue, _ expected: JSONValue, zone: TimeZone, id: String
    ) throws {
        let now = Self.instant(input["today"], zone)
        let today = LocalDates.dateKey(ms: now, zone: zone)
        let view = History.View(rawValue: input["view"]?.stringValue ?? "") ?? .trend
        var period = History.Period(view: view, today: today, zone: zone)
        if let custom = input["custom"] {
            let set = period.setCustom(
                fromMs: Self.instant(custom["from"], zone), toMs: Self.instant(custom["to"], zone))
            #expect(set == expected["valid"]?.boolValue, "\(id)")
            if set {
                Self.expectClose(period.span, expected["span"], id)
                #expect(period.days == expected["days"]?.intValue, "\(id)")
            }
            return
        }
        for action in Self.strings(input["actions"]) {
            switch action {
            case "zoomOut": period.zoomOut()
            case "zoomIn": period.zoomIn()
            case "earlier": period.move(-1, today: today)
            case "later": period.move(1, today: today)
            case "today": period.goToday(today)
            default: Issue.record("\(id): unknown action \(action)")
            }
        }
        #expect(period.days == expected["days"]?.intValue, "\(id)")
        #expect(period.firstDay == expected["firstDay"]?.stringValue, "\(id)")
        #expect(period.lastDay == expected["lastDay"]?.stringValue, "\(id)")
        #expect(period.fromMs == LocalDates.parseDate(period.firstDay, zone: zone))
    }

    // MARK: Reading the cases

    static func strings(_ value: JSONValue?) -> [String] {
        (value?.arrayValue ?? []).compactMap(\.stringValue)
    }

    /// A local `2026-12-01T08:00:00`, optionally with `.999` milliseconds.
    static func instant(_ value: JSONValue?, _ zone: TimeZone) -> Int64 {
        let text = value?.stringValue ?? ""
        let parts = text.split(separator: "T")
        guard parts.count == 2 else { return 0 }
        let time = parts[1].split(separator: ".")
        let fields = time[0].split(separator: ":")
        let base =
            LocalDates.instant(
                day: String(parts[0]), time: "\(fields[0]):\(fields[1])", zone: zone) ?? 0
        let seconds = fields.count > 2 ? Int64(fields[2]) ?? 0 : 0
        let millis = time.count > 1 ? Int64(time[1]) ?? 0 : 0
        return base + seconds * 1000 + millis
    }

    static func entry(_ json: JSONValue, zone: TimeZone) -> History.Entry {
        let key =
            json["kindKey"]?.stringValue
            ?? History.kindKey(
                profileId: json["profile"]?["id"]?.stringValue,
                ilae: IlaeAnswers(json: json["ilae2025"]))
        return History.Entry(
            id: json["id"]?.stringValue ?? "", startMs: instant(json["start"], zone),
            status: json["status"]?.stringValue ?? "complete", kindKey: key,
            cancelled: json["cancelled"]?.boolValue ?? false,
            seizureLengthSec: json["seconds"]?.intValue,
            isEmergencyStop: json["emergencyStop"]?.boolValue ?? false)
    }

    static func filters(_ json: JSONValue?) -> History.Filters {
        let kind: History.KindFilter =
            switch json?["type"]?.stringValue {
            case nil: .all
            case "none": .notClassified
            case let key?: .kind(key)
            }
        return History.Filters(
            kind: kind, from: json?["from"]?.stringValue ?? "",
            to: json?["to"]?.stringValue ?? "",
            needsDetails: json?["needsDetails"]?.boolValue ?? false)
    }

    static func expectClose(_ got: Double?, _ want: JSONValue?, _ id: String) {
        guard let wanted = want?.doubleValue else {
            #expect(got == nil, "\(id)")
            return
        }
        guard let got else {
            Issue.record("\(id): nothing, expected \(wanted)")
            return
        }
        #expect(abs(got - wanted) < 0.000_001, "\(id): \(got) vs \(wanted)")
    }
}

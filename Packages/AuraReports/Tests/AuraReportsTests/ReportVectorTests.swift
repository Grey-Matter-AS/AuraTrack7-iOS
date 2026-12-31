// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraVectors
import Foundation
import Testing

@testable import AuraReports

/// Reading the vectors; a file that cannot be read fails the run.
enum Vectors {
    static func cases(_ area: String) -> [VectorCase] {
        (try? VectorLibrary.load(area: area))?.cases ?? []
    }

    static func zone(_ name: String?) -> TimeZone {
        name.flatMap { TimeZone(identifier: $0) } ?? TimeZone(identifier: "UTC")!
    }

    /// `2026-06-15T22:30:00Z`, or a local `2026-06-15T08:05` in `zone`.
    static func instant(_ text: String, zone: TimeZone) -> Int64 {
        if text.hasSuffix("Z") {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            return Int64((formatter.date(from: text)!.timeIntervalSince1970 * 1000).rounded())
        }
        // Local `HH:MM` or `HH:MM:SS`: the seconds are added to the minute.
        let parts = text.split(separator: "T")
        let clock = parts[1].split(separator: ":")
        let minute = LocalDates.instant(
            day: String(parts[0]), time: "\(clock[0]):\(clock[1])", zone: zone)!
        return minute + Int64(clock.count > 2 ? Int(clock[2])! * 1000 : 0)
    }

    static func aura(_ value: JSONValue?) -> AuraJSON? {
        guard let value else { return nil }
        return try? JSONDecoder().decode(AuraJSON.self, from: JSONEncoder().encode(value))
    }

    /// A fake seizure from the compact form the report vectors use.
    static func seizure(_ s: JSONValue, zone: TimeZone) -> SeizureRecord {
        let start = instant(s["start"]?.stringValue ?? "", zone: zone)
        func mark(_ sec: Int?) -> AuraJSON {
            guard let sec else { return .null }
            return .object(["at": .int(Int(start) + sec * 1000), "source": .string("timed")])
        }
        let length = s["lengthSec"]?.intValue ?? s["seizureEndSec"]?.intValue
        var ilae: AuraJSON = .null
        var profile: AuraJSON = .null
        let kind = s["kind"]?.stringValue
        if let kind, kind.hasPrefix("profile:") {
            profile = .object(["id": .string(String(kind.dropFirst(8))), "name": .string("P")])
        }
        if let answers = aura(s["ilae"]) {
            ilae = answers
        } else if kind?.hasPrefix("ilae:") == true || s["recall"] != nil || s["responsive"] != nil {
            var o: [String: AuraJSON] = [:]
            if let kind, kind.hasPrefix("ilae:") { o["class"] = .string(String(kind.dropFirst(5))) }
            if let recall = s["recall"]?.stringValue { o["recall"] = .string(recall) }
            if let responsive = s["responsive"]?.stringValue {
                o["responsive"] = .string(responsive)
            }
            ilae = .object(o)
        }
        let symptoms: [AuraJSON] = (s["symptoms"]?.arrayValue ?? []).enumerated().map {
            index, item in
            .object([
                "id": .string("s\(index)"), "code": aura(item["code"]) ?? .null,
                "places": aura(item["places"]) ?? .array([]),
                "direction": aura(item["direction"]) ?? .null, "moment": .int(index),
                "order": .int(index),
                "sincePrevious": .object(["kind": .string("unknown"), "ms": .null]),
                "isFirst": .bool(index == 0), "phase": aura(item["phase"]) ?? .null,
            ])
        }
        let findings: [AuraJSON] = (s["findings"]?.arrayValue ?? []).map {
            .object([
                "code": aura($0["code"]) ?? .null, "customLabel": .null,
                "places": aura($0["places"]) ?? .array([]),
            ])
        }
        let fields: [String: AuraJSON] = [
            "patientId": .string("p1"),
            "timeZone": .string(s["timeZone"]?.stringValue ?? zone.identifier),
            "phases": .object([
                "start": mark(0), "auraEnd": mark(s["auraEndSec"]?.intValue),
                "seizureEnd": mark(length), "recoveryEnd": mark(s["recoveryEndSec"]?.intValue),
            ]),
            "status": .string(s["status"]?.stringValue ?? "complete"),
            "cancelled": .bool(s["cancelled"]?.boolValue ?? false),
            "isEmergencyStop": .bool(s["emergencyStop"]?.boolValue ?? false),
            "ilae2025": ilae, "profile": profile, "symptoms": .array(symptoms),
            "afterFindings": .array(findings), "spread": aura(s["spread"]) ?? .null,
            "triggerCodes": aura(s["triggers"]) ?? .array([]),
            "notes": .string(s["notes"]?.stringValue ?? ""),
            "prodromeSecondsBefore": s["prodromeSec"]?.intValue.map { .int($0) } ?? .null,
            "recordedBy": .string(s["recordedBy"]?.stringValue ?? "self"),
            "isManualEntry": .bool(false), "recordedWhileLocked": .bool(false), "video": .null,
        ]
        return SeizureRecord(id: s["id"]?.stringValue ?? "", fields: fields)!
    }
}

/// reports.json: the same data always gives the same numbers (docs/spec/reports.md).
struct ReportVectorTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("reports").count == 38) }

    private func input(_ i: JSONValue) -> ReportInput? {
        let zone = Vectors.zone(i["zone"]?.stringValue)
        guard
            let period = ReportPeriod(
                from: i["from"]?.stringValue ?? "", to: i["to"]?.stringValue ?? "", zone: zone)
        else { return nil }
        let seizures = (i["seizures"]?.arrayValue ?? []).map { Vectors.seizure($0, zone: zone) }
        let rescue = Set((i["rescue"]?.arrayValue ?? []).compactMap(\.stringValue))
        let medicationIds = Set(
            (i["doses"]?.arrayValue ?? []).compactMap { $0["medicationId"]?.stringValue })
        let medications = medicationIds.sorted().map {
            Medication(
                id: $0,
                regimen: Regimen(
                    name: $0, dose: 1, unit: "mg", frequency: "OD",
                    scheduledTimes: ["08:00"]), isRescue: rescue.contains($0))
        }
        let doses = (i["doses"]?.arrayValue ?? []).enumerated().map { index, d in
            DoseLog(
                id: "d\(index)", medicationId: d["medicationId"]?.stringValue ?? "",
                scheduledTime: d["scheduledDay"]?.stringValue == nil ? nil : "08:00",
                scheduledDay: d["scheduledDay"]?.stringValue,
                takenAtMs: Vectors.instant(d["takenAt"]?.stringValue ?? "", zone: zone),
                status: d["status"]?.stringValue ?? "")
        }
        let wellbeing = (i["wellbeing"]?.arrayValue ?? []).enumerated().map { index, w in
            WellbeingEntry(
                id: "w\(index)", patientId: "p1", recordedAtMs: 0,
                dayKey: w["day"]?.stringValue ?? "", moodCode: w["mood"]?.stringValue ?? "",
                feelings: (w["feelings"]?.arrayValue ?? []).compactMap(\.stringValue))
        }
        let questions = (i["questions"]?.arrayValue ?? []).map { q in
            DoctorQuestion(
                id: q["id"]?.stringValue ?? "", patientId: "p1", text: "Fake question",
                createdAtMs: Int64(q["createdAtMs"]?.intValue ?? 0),
                answeredAtMs: q["answered"]?.boolValue == true ? 9_000 : nil)
        }
        let changes = (i["changes"]?.arrayValue ?? []).map { c in
            MedicationChange(
                id: c["id"]?.stringValue ?? "", type: "changed",
                effectiveAtMs: Vectors.instant(c["effectiveAt"]?.stringValue ?? "", zone: zone),
                recordedAtMs: 0)
        }
        return ReportInput(
            period: period, seizures: seizures,
            plan: EmergencyPlan(
                EmergencySettings(emergencyAlertMinutes: i["alertMinutes"]?.intValue)),
            medications: medications, medicationChanges: changes, doseLogs: doses,
            wellbeing: wellbeing,
            questions: questions)
    }

    private func pairs(_ counts: [CodeCount]) -> [JSONValue] {
        counts.map { .array([.string($0.code), .int($0.count)]) }
    }

    private func optional(_ value: Int?) -> JSONValue { value.map(JSONValue.int) ?? .null }

    @Test(arguments: Vectors.cases("reports"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        switch i["op"]?.stringValue {
        case "period":
            let zone = Vectors.zone(i["zone"]?.stringValue)
            let period = ReportPeriod(
                from: i["from"]?.stringValue ?? "", to: i["to"]?.stringValue ?? "", zone: zone)
            #expect((period != nil) == e["valid"]?.boolValue, "\(id)")
        case "month":
            let zone = Vectors.zone(i["zone"]?.stringValue)
            let seizures = (i["seizures"]?.arrayValue ?? []).map {
                Vectors.seizure($0, zone: zone)
            }
            let days = try #require(
                ReportData.monthlyDiary(
                    month: i["month"]?.stringValue ?? "", seizures: seizures, zone: zone))
            #expect(days.count == e["days"]?.intValue, "\(id)")
            let with = days.filter { !$0.seizures.isEmpty }.map {
                JSONValue.array([.string($0.day), .int($0.seizures.count)])
            }
            #expect(JSONValue.array(with) == e["withSeizures"], "\(id)")
        case "numbers":
            let made = try #require(input(i), "\(id)")
            let n = ReportData.neurologist(made)
            var actual: [String: JSONValue] = [
                "periodDays": .int(n.periodDays), "seizures": .int(n.seizures),
                "daysWithSeizures": .int(n.daysWithSeizures),
                "averageLengthSec": optional(n.averageLengthSec),
                "longestLengthSec": optional(n.longestLengthSec), "types": .int(n.types),
                "prolonged": .int(n.prolonged), "prolongedMinutes": .int(n.prolongedMinutes),
                "autoStopped": .int(n.autoStopped), "inCluster": .int(n.inCluster),
                "previousPeriodSeizures": .int(n.previousPeriodSeizures),
                "firstHalf": .int(n.firstHalf), "secondHalf": .int(n.secondHalf),
                "perDay": .array(pairs(n.perDay)), "triggers": .array(pairs(n.triggers)),
                "fully": .int(n.fully), "partly": .int(n.partly), "noDetails": .int(n.noDetails),
                "confidence": n.confidence.map { .string($0.rawValue) } ?? .null,
                "cancelled": .int(n.cancelled), "stillRecording": .int(n.stillRecording),
                "rescueUses": .int(n.rescueUses), "wellbeingEntries": .int(n.wellbeingEntries),
                "wellbeingDays": .int(n.wellbeingDays), "moods": .array(pairs(n.moods)),
                "feelings": .array(pairs(n.feelings)),
                "openQuestions": .array(n.openQuestions.map { .string($0.id) }),
                "awareness": .object(n.awareness.mapValues { .int($0) }),
            ]
            actual["doses"] = .array(
                n.doses.map {
                    .object([
                        "medicationId": .string($0.medicationId), "taken": .int($0.taken),
                        "early": .int($0.early), "late": .int($0.late),
                        "assumed": .int($0.assumed), "missed": .int($0.missed),
                        "takenPercent": optional($0.takenPercent),
                    ])
                })
            actual["per28Days"] = .double(n.per28Days)
            actual["changePercent"] = optional(n.changePercent)
            actual["longestFreeDays"] = .int(n.longestFreeDays)
            actual["lastSeizureDay"] = n.lastSeizureDay.map(JSONValue.string) ?? .null
            actual["bilateralTonicClonic"] = .int(n.bilateralTonicClonic)
            actual["timeOfDay"] = .object(n.timeOfDay.mapValues { .int($0) })
            actual["firstSigns"] = .array(pairs(n.firstSigns))
            actual["firstSignSide"] = .object(n.firstSignSide.mapValues { .int($0) })
            actual["withAura"] = .int(n.withAura)
            actual["recovery"] =
                n.recovery.map {
                    .object([
                        "median": .int($0.median), "shortest": .int($0.shortest),
                        "longest": .int($0.longest), "count": .int($0.count),
                    ])
                } ?? .null
            actual["changeEffects"] = .array(
                n.changeEffects.map {
                    .object([
                        "changeId": .string($0.changeId), "before": .int($0.before),
                        "after": .int($0.after),
                    ])
                })
            // Only the numbers a case lists are checked; a whole number written as 2.0 is 2.
            for (key, wanted) in e.objectValue ?? [:] {
                if case .double(let value)? = actual[key], let number = wanted.doubleValue {
                    #expect(abs(value - number) < 0.0001, "\(id) \(key)")
                    continue
                }
                #expect(actual[key] == wanted, "\(id) \(key)")
            }
        default:
            Issue.record("\(id): unknown op")
        }
    }
}

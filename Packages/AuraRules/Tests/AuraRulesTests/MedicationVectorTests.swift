// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraRules

/// The medication vectors (docs/spec/rules.md, changing a medication, the day's doses and dose
/// reminders; `medications.json`).
@Suite struct MedicationVectorTests {
    static let cases = Vectors.cases("medications")

    @Test func theFileHasCases() {
        #expect(Self.cases.count >= 40)
    }

    @Test(arguments: cases)
    func medicationCase(_ vector: VectorCase) throws {
        let input = vector.input
        let expected = vector.expected
        let zone = Vectors.zone(input["timeZone"]?.stringValue)
        let id = vector.id
        func at(_ value: JSONValue?) -> Int64? {
            value?.stringValue.map { Vectors.instant($0, zone: zone) }
        }
        func local(_ ms: Int64?) -> JSONValue {
            guard let ms else { return .null }
            let date = Date(timeIntervalSince1970: Double(ms) / 1000)
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return .string(
                String(
                    format: "%04d-%02d-%02dT%02d:%02d", c.year!, c.month!, c.day!, c.hour!,
                    c.minute!))
        }
        let medications = (input["medications"]?.arrayValue ?? []).map {
            Medication(json: $0, zone: zone)
        }
        let changes = (input["changes"]?.arrayValue ?? []).map {
            MedicationChange(json: $0, zone: zone)
        }
        let logs = (input["logs"]?.arrayValue ?? []).map { Self.log($0, zone: zone) }

        switch input["op"]?.stringValue {
        case "plan":
            let before = input["before"].flatMap {
                $0.isNull ? nil : Medication(json: $0, zone: zone)
            }
            let nextJSON = try #require(input["next"])
            let next = MedicationChanges.Next(
                regimen: Regimen(json: nextJSON),
                isRescue: nextJSON["isRescue"]?.boolValue ?? false,
                showInEmergency: nextJSON["showInEmergency"]?.boolValue ?? false,
                reminderEnabled: nextJSON["reminderEnabled"]?.boolValue ?? false)
            let result = MedicationChanges.plan(
                before: before, next: next, type: input["type"]?.stringValue ?? "",
                effectiveAtMs: at(input["effectiveAt"]) ?? 0,
                recordedAtMs: at(input["recordedAt"]) ?? 0,
                note: input["note"]?.stringValue ?? "", patientId: "p1")
            switch result {
            case .failure(let problem):
                #expect(problem.rawValue == expected["problem"]?.stringValue, "\(id)")
            case .success(let plan):
                #expect(expected["problem"] == nil, "\(id): expected a problem")
                #expect(
                    (plan.isNew ? "create" : "update") == expected["action"]?.stringValue,
                    "\(id)")
                if let wanted = expected["id"]?.stringValue {
                    #expect(plan.medication.id == wanted, "\(id)")
                }
                #expect(plan.medication.active == expected["active"]?.boolValue, "\(id)")
                #expect(local(plan.medication.startedAtMs) == expected["startedAt"], "\(id)")
                #expect(local(plan.medication.stoppedAtMs) == expected["stoppedAt"], "\(id)")
                #expect(plan.medication.name == expected["name"]?.stringValue, "\(id)")
                let change = try #require(expected["change"])
                #expect(plan.change.type == change["type"]?.stringValue, "\(id)")
                #expect(
                    plan.change.from.map { JSONValue.string($0.name) } ?? .null == change["from"],
                    "\(id)")
                #expect(
                    plan.change.to.map { JSONValue.string($0.name) } ?? .null == change["to"],
                    "\(id)")
                #expect(
                    plan.change.changedFields
                        == (change["changedFields"]?.arrayValue ?? []).compactMap(\.stringValue),
                    "\(id)")
                if let length = expected["noteLength"]?.intValue {
                    #expect(plan.change.note.count == length, "\(id)")
                }
                #expect(plan.change.isBaseline == false, "\(id)")
            }
        case "rename":
            let reason = try #require(
                MedicationChanges.RenameReason(rawValue: input["reason"]?.stringValue ?? ""))
            #expect(MedicationChanges.type(renaming: reason) == expected["type"]?.stringValue)
        case "rows":
            let rows = DoseDay.rows(
                day: input["day"]?.stringValue ?? "", medications: medications, changes: changes,
                logs: logs, nowMs: at(input["now"]) ?? 0, zone: zone)
            let got: [JSONValue] = rows.map {
                .object([
                    "time": .string($0.time), "medicationId": .string($0.medicationId),
                    "state": .string($0.state), "dose": $0.dose.map(JSONValue.number) ?? .null,
                    "unit": .string($0.unit),
                ])
            }
            #expect(got == expected["rows"]?.arrayValue, "\(id)")
        case "taken":
            let medication = Medication(json: try #require(input["medication"]), zone: zone)
            let day = input["day"]?.stringValue ?? ""
            let row = try #require(
                DoseDay.rows(
                    day: day, medications: [medication], changes: [], logs: [], nowMs: 0,
                    zone: zone
                ).first { $0.time == input["time"]?.stringValue })
            let log = DoseDay.taken(row, takenAtMs: at(input["at"]) ?? 0, patientId: "p1")
            #expect(log.status == expected["status"]?.stringValue, "\(id)")
            #expect(log.scheduledTime == expected["scheduledTime"]?.stringValue, "\(id)")
            #expect(log.doseSnapshot == expected["dose"]?.doubleValue, "\(id)")
            #expect(log.unitSnapshot == expected["unit"]?.stringValue, "\(id)")
        case "extra":
            let medication = Medication(json: try #require(input["medication"]), zone: zone)
            let log = DoseDay.extra(
                medication, takenAtMs: 0, amount: input["amount"]?.doubleValue)
            #expect(log.status == expected["status"]?.stringValue, "\(id)")
            #expect(log.scheduledTime == nil, "\(id)")
            #expect(log.doseSnapshot == expected["dose"]?.doubleValue, "\(id)")
            #expect(log.unitSnapshot == expected["unit"]?.stringValue, "\(id)")
        case "grid":
            let days = DoseDay.grid(
                fromDay: input["from"]?.stringValue ?? "", toDay: input["to"]?.stringValue ?? "",
                medications: medications, changes: changes, logs: logs,
                nowMs: at(input["now"]) ?? 0, zone: zone)
            let got: [JSONValue] = days.map {
                .object(["day": .string($0.day), "times": .array($0.rows.map { .string($0.time) })])
            }
            #expect(got == expected["days"]?.arrayValue, "\(id)")
        case "adherence":
            let counts = DoseDay.adherence(logs)
            let got = counts.mapValues { a -> JSONValue in
                .object([
                    "taken": .int(a.taken), "late": .int(a.late), "assumed": .int(a.assumed),
                    "missed": .int(a.missed),
                ])
            }
            #expect(JSONValue.object(got) == expected, "\(id)")
        case "reminders":
            let reminders = DoseReminders.upcoming(
                nowMs: at(input["now"]) ?? 0, medications: medications, changes: changes,
                logs: logs, zone: zone, days: input["days"]?.intValue ?? DoseReminders.days,
                limit: input["limit"]?.intValue ?? DoseReminders.limit)
            let got: [JSONValue] = reminders.map {
                .object([
                    "day": .string($0.day), "time": .string($0.time),
                    "patientId": .string($0.patientId),
                    "medicationIds": .array($0.medicationIds.map(JSONValue.string)),
                ])
            }
            #expect(got == expected["reminders"]?.arrayValue, "\(id)")
        default:
            Issue.record("\(id): unknown op")
        }
    }

    static func log(_ json: JSONValue, zone: TimeZone) -> DoseLog {
        DoseLog(
            medicationId: json["medicationId"]?.stringValue ?? "",
            scheduledTime: json["scheduledTime"]?.stringValue,
            takenAtMs: Vectors.instant(json["takenAt"]?.stringValue ?? "", zone: zone),
            status: json["status"]?.stringValue ?? "taken")
    }
}

extension JSONValue {
    /// Numbers as the case files write them: whole numbers as integers.
    static func number(_ value: Double) -> JSONValue {
        if let whole = Int(exactly: value) { return .int(whole) }
        return .double(value)
    }
}

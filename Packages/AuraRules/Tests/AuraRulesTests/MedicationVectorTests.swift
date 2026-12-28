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
        #expect(Self.cases.count >= 84)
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
            #expect(log.scheduledDay == day, "\(id) the day is stored")
            if let want = expected["scheduledDay"]?.stringValue {
                #expect(log.scheduledDay == want, "\(id)")
            }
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
                    "taken": .int(a.taken), "early": .int(a.early), "late": .int(a.late),
                    "assumed": .int(a.assumed),
                    "missed": .int(a.missed),
                ])
            }
            #expect(JSONValue.object(got) == expected, "\(id)")
        case "far":
            let far = DoseRules.isFar(
                slotMs: at(input["slot"]) ?? 0, nowMs: at(input["now"]) ?? 0)
            #expect(far == expected["far"]?.boolValue, "\(id)")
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
        case "check":
            let before = input["before"].flatMap { $0.isNull ? nil : Regimen(json: $0) }
            let next = Regimen(json: try #require(input["next"]))
            let flags = DoseCheck.check(before: before, next: next)
            // Whole numbers are ints in the file.
            func num(_ d: Double) -> JSONValue { d == d.rounded() ? .int(Int(d)) : .double(d) }
            let got: [JSONValue] = flags.map {
                .object([
                    "time": $0.time.map(JSONValue.string) ?? .null, "dose": num($0.dose),
                    "unit": .string($0.unit), "until": $0.until.map(num) ?? .null,
                    "reason": .string($0.reason.rawValue),
                ])
            }
            #expect(got == expected["flags"]?.arrayValue, "\(id)")
        case "supply":
            let medication = try #require(medications.first)
            let entries = (input["supply"]?.arrayValue ?? []).map { Self.supply($0, zone: zone) }
            let state = try #require(
                SupplyRules.state(medication: medication, entries: entries, logs: logs))
            let reminderDays = input["reminderDays"]?.intValue ?? 7
            let now = at(input["now"]) ?? 0
            let got: JSONValue = .object([
                "amount": .number(state.amount),
                "pieces": state.pieces.map(JSONValue.number) ?? .null,
                "daysLeft": state.daysLeft.map { .int($0) } ?? .null,
                "notCounted": .int(state.notCounted),
                "needsCount": .bool(state.needsCount),
                "low": .bool(SupplyRules.isLow(state, reminderDays: reminderDays)),
                "reminderAt": local(
                    SupplyRules.reminderAt(
                        state, reminderDays: reminderDays, nowMs: now, zone: zone)),
            ])
            #expect(got == expected, "\(id)")
        case "piecesPerDose":
            let got = (input["items"]?.arrayValue ?? []).map { item -> JSONValue in
                SupplyRules.piecesPerDose(
                    dose: item["dose"]?.doubleValue ?? 0, unit: item["unit"]?.stringValue ?? "",
                    strength: item["strength"]?.doubleValue,
                    strengthUnit: item["strengthUnit"]?.stringValue ?? ""
                ).map(JSONValue.number) ?? .null
            }
            #expect(got == expected["pieces"]?.arrayValue, "\(id)")
        default:
            Issue.record("\(id): unknown op")
        }
    }

    static func log(_ json: JSONValue, zone: TimeZone) -> DoseLog {
        DoseLog(
            medicationId: json["medicationId"]?.stringValue ?? "",
            scheduledTime: json["scheduledTime"]?.stringValue,
            scheduledDay: json["scheduledDay"]?.stringValue,
            takenAtMs: Vectors.instant(json["takenAt"]?.stringValue ?? "", zone: zone),
            status: json["status"]?.stringValue ?? "taken",
            doseSnapshot: json["dose"]?.doubleValue, unitSnapshot: json["unit"]?.stringValue ?? "")
    }

    static func supply(_ json: JSONValue, zone: TimeZone) -> MedicationSupply {
        MedicationSupply(
            id: json["id"]?.stringValue ?? "",
            medicationId: json["medicationId"]?.stringValue ?? "",
            kind: json["kind"]?.stringValue ?? "",
            atMs: Vectors.instant(json["at"]?.stringValue ?? "", zone: zone),
            count: json["count"]?.doubleValue ?? 0, strength: json["strength"]?.doubleValue,
            strengthUnit: json["strengthUnit"]?.stringValue ?? "",
            piece: json["piece"]?.stringValue ?? "")
    }
}

extension JSONValue {
    /// Numbers as the case files write them: whole numbers as integers.
    static func number(_ value: Double) -> JSONValue {
        if let whole = Int(exactly: value) { return .int(whole) }
        return .double(value)
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

// The medicine records as stored (docs/spec/data-model.md#record-types): read from and written to
// record fields. Writing gives only the fields this version knows; the store keeps any others.

extension AuraJSON {
    /// A number: whole numbers as integers, the way the other apps write them.
    public static func number(_ value: Double) -> AuraJSON {
        if let whole = Int(exactly: value) { return .int(whole) }
        return .double(value)
    }

    public static func number(_ value: Double?) -> AuraJSON { value.map(number) ?? .null }

    public static func instant(_ ms: Int64?) -> AuraJSON { ms.map { .int(Int($0)) } ?? .null }

    var instantValue: Int64? { intValue.map(Int64.init) }
}

extension Regimen {
    /// Reads a regimen from a record or a change record's `from`/`to`. `nil` without a name and a
    /// frequency (not a regimen this version can read).
    public init?(fields: [String: AuraJSON]) {
        guard let name = fields["name"]?.stringValue,
            let frequency = fields["frequency"]?.stringValue
        else { return nil }
        self.init(
            name: name, activeIngredient: fields["activeIngredient"]?.stringValue ?? "",
            form: fields["form"]?.stringValue, dose: fields["dose"]?.doubleValue,
            unit: fields["unit"]?.stringValue ?? "",
            slotDoses: (fields["slotDoses"]?.objectValue ?? [:]).compactMapValues(\.doubleValue),
            slotUnits: (fields["slotUnits"]?.objectValue ?? [:]).compactMapValues(\.stringValue),
            frequency: frequency,
            scheduledTimes: (fields["scheduledTimes"]?.arrayValue ?? []).compactMap(\.stringValue),
            scheduledDays: (fields["scheduledDays"]?.arrayValue ?? []).compactMap(\.intValue))
    }

    public init?(json: AuraJSON?) {
        guard let object = json?.objectValue else { return nil }
        self.init(fields: object)
    }

    public var fields: [String: AuraJSON] {
        [
            "name": .string(name), "activeIngredient": .string(activeIngredient),
            "form": .optional(form), "dose": .number(dose), "unit": .string(unit),
            "slotDoses": .object(slotDoses.mapValues { .number($0) }),
            "slotUnits": .object(slotUnits.mapValues(AuraJSON.string)),
            "frequency": .string(frequency),
            "scheduledTimes": .array(scheduledTimes.map(AuraJSON.string)),
            "scheduledDays": .array(scheduledDays.map(AuraJSON.int)),
        ]
    }

    public var json: AuraJSON { .object(fields) }
}

extension Medication {
    public init?(id: String, fields: [String: AuraJSON]) {
        guard let regimen = Regimen(fields: fields) else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", regimen: regimen,
            isRescue: fields["isRescue"]?.boolValue ?? false,
            showInEmergency: fields["showInEmergency"]?.boolValue ?? false,
            reminderEnabled: fields["reminderEnabled"]?.boolValue ?? false,
            active: fields["active"]?.boolValue ?? true,
            startedAtMs: fields["startedAt"]?.instantValue,
            stoppedAtMs: fields["stoppedAt"]?.instantValue)
    }

    public var fields: [String: AuraJSON] {
        regimen.fields.merging(
            [
                "patientId": .string(patientId), "isRescue": .bool(isRescue),
                "showInEmergency": .bool(showInEmergency),
                "reminderEnabled": .bool(reminderEnabled), "active": .bool(active),
                "startedAt": .instant(startedAtMs), "stoppedAt": .instant(stoppedAtMs),
            ], uniquingKeysWith: { $1 })
    }
}

extension MedicationChange {
    public init?(id: String, fields: [String: AuraJSON]) {
        guard let medicationId = fields["medicationId"]?.stringValue,
            let type = fields["type"]?.stringValue,
            let effective = fields["effectiveAt"]?.instantValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", medicationId: medicationId,
            medicationName: fields["medicationName"]?.stringValue ?? "", type: type,
            effectiveAtMs: effective,
            recordedAtMs: fields["recordedAt"]?.instantValue ?? effective,
            from: Regimen(json: fields["from"]), to: Regimen(json: fields["to"]),
            changedFields: (fields["changedFields"]?.arrayValue ?? []).compactMap(\.stringValue),
            note: fields["note"]?.stringValue ?? "",
            isBaseline: fields["isBaseline"]?.boolValue ?? false)
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "medicationId": .string(medicationId),
            "medicationName": .string(medicationName), "type": .string(type),
            "effectiveAt": .instant(effectiveAtMs), "recordedAt": .instant(recordedAtMs),
            "from": from?.json ?? .null, "to": to?.json ?? .null,
            "changedFields": .array(changedFields.map(AuraJSON.string)),
            "note": .string(note), "isBaseline": .bool(isBaseline),
        ]
    }
}

extension DoseLog {
    public init?(id: String, fields: [String: AuraJSON]) {
        guard let medicationId = fields["medicationId"]?.stringValue,
            let taken = fields["takenAt"]?.instantValue,
            let status = fields["status"]?.stringValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", medicationId: medicationId,
            scheduledTime: fields["scheduledTime"]?.stringValue,
            scheduledDay: fields["scheduledDay"]?.stringValue, takenAtMs: taken, status: status,
            note: fields["note"]?.stringValue ?? "",
            doseSnapshot: fields["doseSnapshot"]?.doubleValue,
            unitSnapshot: fields["unitSnapshot"]?.stringValue ?? "")
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "medicationId": .string(medicationId),
            "scheduledTime": .optional(scheduledTime), "scheduledDay": .optional(scheduledDay),
            "takenAt": .instant(takenAtMs),
            "status": .string(status), "note": .string(note),
            "doseSnapshot": .number(doseSnapshot), "unitSnapshot": .string(unitSnapshot),
        ]
    }
}

extension MedicationSupply {
    public init?(id: String, fields: [String: AuraJSON]) {
        guard let medicationId = fields["medicationId"]?.stringValue,
            let kind = fields["kind"]?.stringValue,
            let at = fields["at"]?.instantValue,
            let count = fields["count"]?.doubleValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", medicationId: medicationId,
            kind: kind, atMs: at, count: count, strength: fields["strength"]?.doubleValue,
            strengthUnit: fields["strengthUnit"]?.stringValue ?? "",
            piece: fields["piece"]?.stringValue ?? "", note: fields["note"]?.stringValue ?? "")
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "medicationId": .string(medicationId),
            "kind": .string(kind), "at": .instant(atMs), "count": .number(count),
            "strength": .number(strength), "strengthUnit": .string(strengthUnit),
            "piece": .string(piece), "note": .string(note),
        ]
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

// The people, wellbeing, EEG diary, setting and own-code records as stored
// (docs/spec/data-model.md#record-types), read from and written to record fields in one shape.
// Writing gives only the fields this version knows; the store keeps any others (D-18).

/// A person whose seizures are recorded on this device.
public struct Patient: Sendable, Equatable, Identifiable {
    public static let type = "patient"
    public var id: String
    public var name: String
    /// A calendar day, `YYYY-MM-DD`, or `nil`.
    public var dateOfBirth: String?
    public var emergencyContact: String
    public var emergencyPhone: String
    /// The colour as the PWA writes it: a hex code such as `#1d4ed8`.
    public var color: String
    /// The body figure shown on the 3D map (N8c), never a sex or gender: `figure_1` or
    /// `figure_2`. A value this version does not know is kept and shown as `figure_1`.
    public var bodyFigure: String

    public static let figures = ["figure_1", "figure_2"]

    public init(
        id: String = "", name: String, dateOfBirth: String? = nil, emergencyContact: String = "",
        emergencyPhone: String = "", color: String = PatientColor.all[0].hex,
        bodyFigure: String = Patient.figures[0]
    ) {
        self.id = id
        self.name = name
        self.dateOfBirth = dateOfBirth
        self.emergencyContact = emergencyContact
        self.emergencyPhone = emergencyPhone
        self.color = color
        self.bodyFigure = bodyFigure
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let name = fields["name"]?.stringValue else { return nil }
        self.init(
            id: id, name: name, dateOfBirth: fields["dateOfBirth"]?.stringValue,
            emergencyContact: fields["emergencyContact"]?.stringValue ?? "",
            emergencyPhone: fields["emergencyPhone"]?.stringValue ?? "",
            color: fields["color"]?.stringValue ?? "",
            bodyFigure: fields["bodyFigure"]?.stringValue ?? Patient.figures[0])
    }

    /// A person's own records carry their id as `patientId`, the person record too.
    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(id), "name": .string(name), "dateOfBirth": .optional(dateOfBirth),
            "emergencyContact": .string(emergencyContact),
            "emergencyPhone": .string(emergencyPhone), "color": .string(color),
            "bodyFigure": .string(bodyFigure),
        ]
    }

    /// The figure to draw: the stored one when this version has it, else the first.
    public var shownFigure: String {
        Self.figures.contains(bodyFigure) ? bodyFigure : Self.figures[0]
    }

    /// "Sam, 555 0100", or whichever of the two there is.
    public var emergencyContactLine: String {
        [emergencyContact, emergencyPhone].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// The colours that tell people apart, each dark enough for white text (4.5:1 or more). The PWA's
/// list: the record keeps the hex code.
public struct PatientColor: Sendable, Equatable {
    public let code: String
    public let hex: String

    public static let all: [PatientColor] = [
        .init(code: "blue", hex: "#1d4ed8"), .init(code: "teal", hex: "#0f766e"),
        .init(code: "green", hex: "#15803d"), .init(code: "amber", hex: "#b45309"),
        .init(code: "red", hex: "#b91c1c"), .init(code: "pink", hex: "#be185d"),
        .init(code: "purple", hex: "#7e22ce"), .init(code: "slate", hex: "#475569"),
    ]

    /// The colour of a stored hex code; an unknown one is kept on the record and shown as the first.
    public static func of(hex: String) -> PatientColor {
        all.first { $0.hex.lowercased() == hex.lowercased() } ?? all[0]
    }
}

/// A factor's answer at a check-in: yes, or a number (a scale step 1 to 3, or an amount).
public enum FactorValue: Sendable, Equatable {
    case yes
    case number(Double)

    init?(json: AuraJSON) {
        if json.boolValue == true {
            self = .yes
        } else if let number = json.doubleValue {
            self = .number(number)
        } else {
            return nil
        }
    }

    var json: AuraJSON {
        switch self {
        case .yes: .bool(true)
        case .number(let value): .number(value)
        }
    }
}

/// A wellbeing check-in (F-551, N12d): where on the scale, the feelings, the factors, notes.
public struct WellbeingEntry: Sendable, Equatable, Identifiable {
    public static let type = "wellbeingEntry"
    /// What came from Apple Health instead of being chosen by hand (`fromHealth`).
    public static let healthMood = "moodCode"
    public var id: String
    public var patientId: String
    public var recordedAtMs: Int64
    /// The local day it belongs to, `YYYY-MM-DD`.
    public var dayKey: String
    /// A step of the scale, `mood.scale.very_unpleasant` to `mood.scale.very_pleasant`.
    public var moodCode: String
    /// Feeling codes, in catalogue order, may be empty.
    public var feelings: [String]
    public var factors: [String: FactorValue]
    public var notes: String
    /// What was read from Apple Health: `moodCode` and factor codes (N12d D5).
    public var fromHealth: [String]

    public init(
        id: String = "", patientId: String, recordedAtMs: Int64, dayKey: String, moodCode: String,
        feelings: [String] = [], factors: [String: FactorValue] = [:], notes: String = "",
        fromHealth: [String] = []
    ) {
        self.id = id
        self.patientId = patientId
        self.recordedAtMs = recordedAtMs
        self.dayKey = dayKey
        self.moodCode = moodCode
        self.feelings = feelings
        self.factors = factors
        self.notes = notes
        self.fromHealth = fromHealth
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let at = fields["recordedAt"]?.instantValue,
            let day = fields["dayKey"]?.stringValue,
            let mood = fields["moodCode"]?.stringValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", recordedAtMs: at,
            dayKey: day, moodCode: mood,
            feelings: (fields["feelings"]?.arrayValue ?? []).compactMap(\.stringValue),
            factors: (fields["factors"]?.objectValue ?? [:]).compactMapValues(
                FactorValue.init(json:)),
            notes: fields["notes"]?.stringValue ?? "",
            fromHealth: (fields["fromHealth"]?.arrayValue ?? []).compactMap(\.stringValue))
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "recordedAt": .instant(recordedAtMs),
            "dayKey": .string(dayKey), "moodCode": .string(moodCode),
            "feelings": .array(feelings.map(AuraJSON.string)),
            "factors": .object(factors.mapValues(\.json)), "notes": .string(notes),
            "fromHealth": .array(fromHealth.map(AuraJSON.string)),
        ]
    }
}

/// An EEG session (F-581).
public struct EegSession: Sendable, Equatable, Identifiable {
    public static let type = "eegSession"
    public var id: String
    public var patientId: String
    public var startMs: Int64
    public var plannedEndMs: Int64?
    public var actualEndMs: Int64?
    /// `2h`, `4h`, `24h`, `48h`, `72h` or `custom`; kept as text (an unknown one is kept).
    public var durationPreset: String
    public var customHours: Double?
    public var title: String
    public var notes: String
    /// `active` or `completed`.
    public var status: String
    /// The EEG recorder's clock minus the phone's, in seconds, from the clock check at the start
    /// (N12d D10); `nil` when it was not checked.
    public var recorderOffsetSec: Int?

    public init(
        id: String = "", patientId: String, startMs: Int64, plannedEndMs: Int64? = nil,
        actualEndMs: Int64? = nil, durationPreset: String = "", customHours: Double? = nil,
        title: String = "", notes: String = "", status: String = "active",
        recorderOffsetSec: Int? = nil
    ) {
        self.id = id
        self.patientId = patientId
        self.startMs = startMs
        self.plannedEndMs = plannedEndMs
        self.actualEndMs = actualEndMs
        self.durationPreset = durationPreset
        self.customHours = customHours
        self.title = title
        self.notes = notes
        self.status = status
        self.recorderOffsetSec = recorderOffsetSec
    }

    public var isActive: Bool { status == "active" }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let start = fields["startTime"]?.instantValue else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", startMs: start,
            plannedEndMs: fields["plannedEndTime"]?.instantValue,
            actualEndMs: fields["actualEndTime"]?.instantValue,
            durationPreset: fields["durationPreset"]?.stringValue ?? "",
            customHours: fields["customHours"]?.doubleValue,
            title: fields["title"]?.stringValue ?? "", notes: fields["notes"]?.stringValue ?? "",
            status: fields["status"]?.stringValue ?? "completed",
            recorderOffsetSec: fields["recorderOffsetSec"]?.intValue)
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "startTime": .instant(startMs),
            "plannedEndTime": .instant(plannedEndMs), "actualEndTime": .instant(actualEndMs),
            "durationPreset": .string(durationPreset), "customHours": .number(customHours),
            "title": .string(title), "notes": .string(notes), "status": .string(status),
            "recorderOffsetSec": recorderOffsetSec.map(AuraJSON.int) ?? .null,
        ]
    }
}

/// An entry in an EEG session's timeline (F-582, F-583, N12d D8 and D11): what was happening (a
/// start and an end that is optional), something felt (an event), or a seizure that happened then.
public struct EegActivity: Sendable, Equatable, Identifiable {
    public static let type = "eegActivity"
    public static let activity = "activity"
    public static let event = "event"
    public static let seizureReference = "seizure_reference"
    public var id: String
    public var patientId: String
    public var sessionId: String
    public var kind: String
    public var activityCode: String?
    /// The person's own words when no code fits ("Other").
    public var customText: String
    /// How the person felt: a step of the check-in's scale, or `nil`.
    public var moodCode: String?
    /// Feeling codes, as in the check-in.
    public var feelings: [String]
    public var notes: String
    public var startMs: Int64
    /// When it ended; `nil` for a moment, or for an entry that lasts until the next one.
    public var endMs: Int64?
    public var durationSec: Int?
    public var linkedSeizureId: String?
    /// For an event: what was felt, from the seizure editor's symptom codes.
    public var symptomCodes: [String]
    /// For an event: whether the recorder's event button was pressed; `nil` when not said.
    public var eventButton: Bool?

    public init(
        id: String = "", patientId: String, sessionId: String, kind: String = EegActivity.activity,
        activityCode: String? = nil, customText: String = "", moodCode: String? = nil,
        feelings: [String] = [], notes: String = "", startMs: Int64, endMs: Int64? = nil,
        durationSec: Int? = nil, linkedSeizureId: String? = nil, symptomCodes: [String] = [],
        eventButton: Bool? = nil
    ) {
        self.id = id
        self.patientId = patientId
        self.sessionId = sessionId
        self.kind = kind
        self.activityCode = activityCode
        self.customText = customText
        self.moodCode = moodCode
        self.feelings = feelings
        self.notes = notes
        self.startMs = startMs
        self.endMs = endMs
        self.durationSec = durationSec
        self.linkedSeizureId = linkedSeizureId
        self.symptomCodes = symptomCodes
        self.eventButton = eventButton
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let session = fields["sessionId"]?.stringValue,
            let start = fields["startTime"]?.instantValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", sessionId: session,
            kind: fields["kind"]?.stringValue ?? EegActivity.activity,
            activityCode: fields["activityCode"]?.stringValue,
            customText: fields["customText"]?.stringValue ?? "",
            moodCode: fields["moodCode"]?.stringValue,
            feelings: (fields["feelings"]?.arrayValue ?? []).compactMap(\.stringValue),
            notes: fields["notes"]?.stringValue ?? "", startMs: start,
            endMs: fields["endTime"]?.instantValue, durationSec: fields["durationSec"]?.intValue,
            linkedSeizureId: fields["linkedSeizureId"]?.stringValue,
            symptomCodes: (fields["symptomCodes"]?.arrayValue ?? []).compactMap(\.stringValue),
            eventButton: fields["eventButton"]?.boolValue)
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "sessionId": .string(sessionId), "kind": .string(kind),
            "activityCode": .optional(activityCode), "customText": .string(customText),
            "moodCode": .optional(moodCode), "feelings": .array(feelings.map(AuraJSON.string)),
            "notes": .string(notes), "startTime": .instant(startMs), "endTime": .instant(endMs),
            "durationSec": durationSec.map(AuraJSON.int) ?? .null,
            "linkedSeizureId": .optional(linkedSeizureId),
            "symptomCodes": .array(symptomCodes.map(AuraJSON.string)),
            "eventButton": eventButton.map(AuraJSON.bool) ?? .null,
        ]
    }
}

/// A setting as stored: which scope, which key, its value (docs/spec/rules.md#settings).
public struct SettingRecord: Sendable, Equatable, Identifiable {
    public static let type = "setting"
    public var id: String
    public var patientId: String
    /// The device that wrote it (for a device setting).
    public var deviceId: String
    public var scope: String
    public var key: String
    public var value: AuraJSON
    /// Orders settings by when they were written: the value's stamp, as text.
    public var order: String

    public init(
        id: String = "", patientId: String = "", deviceId: String = "", scope: String,
        key: String, value: AuraJSON, order: String = ""
    ) {
        self.id = id
        self.patientId = patientId
        self.deviceId = deviceId
        self.scope = scope
        self.key = key
        self.value = value
        self.order = order
    }

    public init?(id: String, fields: [String: AuraJSON], order: String) {
        guard let key = fields["key"]?.stringValue, let scope = fields["scope"]?.stringValue else {
            return nil
        }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "",
            deviceId: fields["deviceId"]?.stringValue ?? "", scope: scope, key: key,
            value: fields["value"] ?? .null, order: order)
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "deviceId": .string(deviceId),
            "scope": .string(scope), "key": .string(key), "value": value,
        ]
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// One symptom of a saved set or a profile's usual signs, with its phase.
public struct SignItem: Sendable, Hashable {
    public var code: String
    public var phase: String
    /// The usual places (N8c: a profile's usual pattern); empty when none were saved.
    public var places: [BodyPlace]
    public var direction: String?

    public init(code: String, phase: String, places: [BodyPlace] = [], direction: String? = nil) {
        self.code = code
        self.phase = phase
        self.places = places
        self.direction = direction
    }

    public init?(json: AuraJSON) {
        guard let o = json.objectValue, let code = o["code"]?.stringValue,
            let phase = o["phase"]?.stringValue
        else { return nil }
        self.init(
            code: code, phase: phase, places: BodyPlace.list(o["places"]),
            direction: o["direction"]?.stringValue)
    }

    public var json: AuraJSON {
        .object([
            "code": .string(code), "phase": .string(phase),
            "places": .array(places.map(\.json)), "direction": .optional(direction),
        ])
    }
}

/// A seizure profile (D-17): the person's own kind of seizure, with the ILAE answers and usual
/// signs it fills in (docs/spec/editor.md#profiles).
public struct SeizureProfile: Sendable, Equatable, Identifiable {
    public static let type = "seizureProfile"
    /// At most 12 per patient; more can arrive by sync and are all kept and shown.
    public static let maxCount = 12
    /// How many are shown in the editor's row; the rest are under "More".
    public static let inRow = 3
    public static let maxNameLength = 60

    public var id: String
    public var patientId: String
    public var name: String
    public var ilae: IlaeAnswers
    public var signs: [SignItem]
    /// The usual start and path (N8c); empty when none was saved.
    public var spread: SeizureSpread
    public var position: Int

    public init(
        id: String, patientId: String = "", name: String, ilae: IlaeAnswers = IlaeAnswers(),
        signs: [SignItem] = [], spread: SeizureSpread = .none, position: Int
    ) {
        self.id = id
        self.patientId = patientId
        self.name = name
        self.ilae = ilae
        self.signs = signs
        self.spread = spread
        self.position = position
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let name = fields["name"]?.stringValue else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", name: name,
            ilae: IlaeAnswers(json: fields["ilae"]) ?? IlaeAnswers(),
            signs: (fields["signs"]?.arrayValue ?? []).compactMap(SignItem.init(json:)),
            spread: SeizureSpread(json: fields["spread"]),
            position: fields["position"]?.intValue ?? 0)
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId),
            "name": .string(String(name.prefix(Self.maxNameLength))),
            "ilae": ilae.json, "signs": .array(signs.prefix(40).map(\.json)),
            "spread": spread.json,
            "position": .int(position),
        ]
    }

    /// Sorted by position (ties by id, the same order on every device).
    public static func ordered(_ profiles: [SeizureProfile]) -> [SeizureProfile] {
        profiles.sorted { ($0.position, $0.id) < ($1.position, $1.id) }
    }
}

/// A saved set of symptoms (F-304): one tap adds all of it. Not tied to a profile.
public struct SymptomSet: Sendable, Equatable, Identifiable {
    public static let type = "symptomSet"
    public static let maxItems = 40

    public var id: String
    public var patientId: String
    public var name: String
    public var items: [SignItem]

    public init(id: String, patientId: String = "", name: String, items: [SignItem]) {
        self.id = id
        self.patientId = patientId
        self.name = name
        self.items = items
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        let items = (fields["items"]?.arrayValue ?? []).compactMap(SignItem.init(json:))
        guard !items.isEmpty else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "",
            name: fields["name"]?.stringValue ?? "", items: items)
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId),
            "name": .string(String(name.prefix(FindingEntry.maxLabel))),
            "items": .array(items.prefix(Self.maxItems).map(\.json)),
        ]
    }
}

/// A Care Circle's own code: an own symptom, finding or trigger, shown as "added by you".
public struct CustomCode: Sendable, Equatable, Identifiable {
    public static let type = "customCode"

    public var id: String
    public var kind: String
    public var code: String
    public var label: String
    public var parentCode: String?

    public init(id: String, kind: String, code: String, label: String, parentCode: String? = nil) {
        self.id = id
        self.kind = kind
        self.code = code
        self.label = label
        self.parentCode = parentCode
    }

    /// A new own code: `custom.<id>`.
    public static func new(id: String, kind: String, label: String, parentCode: String? = nil)
        -> CustomCode
    {
        CustomCode(
            id: id, kind: kind, code: AuraCode.customPrefix + id,
            label: String(label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)),
            parentCode: parentCode)
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let kind = fields["kind"]?.stringValue, let code = fields["code"]?.stringValue,
            let label = fields["label"]?.stringValue
        else { return nil }
        self.init(
            id: id, kind: kind, code: code, label: label,
            parentCode: fields["parentCode"]?.stringValue)
    }

    public var fields: [String: AuraJSON] {
        [
            "kind": .string(kind), "code": .string(code), "label": .string(label),
            "parentCode": .optional(parentCode),
        ]
    }
}

/// A symptom between seizures (F-313): one symptom, when, where, and a note.
public struct InterictalEvent: Sendable, Equatable, Identifiable {
    public static let type = "interictalEvent"

    public var id: String
    public var patientId: String
    public var occurredAtMs: Int64
    public var timeZone: String
    public var symptomCode: String
    public var places: [BodyPlace]
    public var direction: String?
    public var notes: String
    public var recordedBy: String

    public init(
        id: String, patientId: String, occurredAtMs: Int64, timeZone: String,
        symptomCode: String, places: [BodyPlace] = [], direction: String? = nil,
        notes: String = "", recordedBy: String = "self"
    ) {
        self.id = id
        self.patientId = patientId
        self.occurredAtMs = occurredAtMs
        self.timeZone = timeZone
        self.symptomCode = symptomCode
        self.places = places
        self.direction = direction
        self.notes = notes
        self.recordedBy = recordedBy
    }

    public init?(id: String, fields: [String: AuraJSON]) {
        guard let at = fields["occurredAt"]?.intValue,
            let code = fields["symptomCode"]?.stringValue
        else { return nil }
        self.init(
            id: id, patientId: fields["patientId"]?.stringValue ?? "", occurredAtMs: Int64(at),
            timeZone: fields["timeZone"]?.stringValue ?? "UTC", symptomCode: code,
            places: BodyPlace.list(fields["places"]),
            direction: fields["direction"]?.stringValue, notes: fields["notes"]?.stringValue ?? "",
            recordedBy: fields["recordedBy"]?.stringValue ?? "self")
    }

    public var fields: [String: AuraJSON] {
        [
            "patientId": .string(patientId), "occurredAt": .int(Int(occurredAtMs)),
            "timeZone": .string(timeZone), "symptomCode": .string(symptomCode),
            "places": .array(places.map(\.json)), "direction": .optional(direction),
            "notes": .string(String(notes.prefix(5000))),
            "recordedBy": .string(recordedBy),
        ]
    }
}

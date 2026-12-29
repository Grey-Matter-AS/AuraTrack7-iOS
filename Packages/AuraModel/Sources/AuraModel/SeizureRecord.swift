// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// The four phases a symptom can belong to, in the order they happen (docs/spec/editor.md).
/// Warning signs (`prodrome`) come before the seizure and are not part of it.
public enum SymptomPhase: String, Sendable, Equatable, CaseIterable {
    case prodrome, aura, seizure, recovery
}

/// Where a phase mark came from: timed live, edited afterwards, or entered later.
public enum PhaseSource {
    public static let timed = "timed"
    public static let edited = "edited"
    public static let enteredLater = "entered-later"
    /// Start only: an estimated onset from a detection on the Watch, approximate (N9).
    public static let detected = "detected"
}

/// A place on the body as catalogue codes: the region, its side or sub-area, and a close-up part.
public struct BodyArea: Sendable, Hashable {
    public var region: String
    public var subRegion: String?
    public var part: String?

    public init(region: String, subRegion: String? = nil, part: String? = nil) {
        self.region = region
        self.subRegion = subRegion
        self.part = part
    }

    public init?(json: AuraJSON?) {
        guard let o = json?.objectValue, let region = o["region"]?.stringValue else { return nil }
        self.init(
            region: region, subRegion: o["subRegion"]?.stringValue, part: o["part"]?.stringValue)
    }

    public var json: AuraJSON {
        .object([
            "region": .string(region), "subRegion": .optional(subRegion), "part": .optional(part),
        ])
    }

    /// The most precise code: the part, else the side, else the region.
    public var deepestCode: String { part ?? subRegion ?? region }
}

/// One phase mark: an instant (epoch ms) and its source.
public struct PhaseMark: Sendable, Equatable {
    public var atMs: Int64
    public var source: String

    public init(atMs: Int64, source: String) {
        self.atMs = atMs
        self.source = source
    }

    public init?(json: AuraJSON?) {
        guard let o = json?.objectValue, let at = o["at"]?.intValue else { return nil }
        self.init(atMs: Int64(at), source: o["source"]?.stringValue ?? PhaseSource.timed)
    }

    public var json: AuraJSON { .object(["at": .int(Int(atMs)), "source": .string(source)]) }
}

/// How well the time from one symptom to the next is known.
public struct SymptomOffset: Sendable, Equatable {
    public static let exactKind = "exact"
    public static let approximateKind = "approximate"
    public static let unknownKind = "unknown"
    public static let unknown = SymptomOffset(kind: unknownKind, ms: nil)

    public var kind: String
    public var ms: Int64?

    public init(kind: String, ms: Int64?) {
        self.kind = kind
        self.ms = ms
    }

    public static func exact(_ ms: Int64) -> SymptomOffset { .init(kind: exactKind, ms: ms) }
    public static func approximate(_ ms: Int64) -> SymptomOffset {
        .init(kind: approximateKind, ms: ms)
    }

    public init(json: AuraJSON?) {
        let o = json?.objectValue
        self.init(
            kind: o?["kind"]?.stringValue ?? Self.unknownKind,
            ms: o?["ms"]?.intValue.map(Int64.init))
    }

    public var json: AuraJSON {
        .object(["kind": .string(kind), "ms": ms.map { .int(Int($0)) } ?? .null])
    }
}

/// A symptom on the seizure timeline (docs/spec/editor.md#entries).
public struct SymptomEntry: Sendable, Equatable, Identifiable {
    public var id: String
    public var code: String
    public var area: BodyArea?
    /// Symptoms with the same moment share one leader line.
    public var moment: Int
    public var order: Int
    public var sincePrevious: SymptomOffset
    public var isFirst: Bool
    /// The phase code as stored; a phase this version does not know is kept as text.
    public var phase: String

    public init(
        id: String, code: String, area: BodyArea? = nil, moment: Int, order: Int,
        sincePrevious: SymptomOffset, isFirst: Bool, phase: String
    ) {
        self.id = id
        self.code = code
        self.area = area
        self.moment = moment
        self.order = order
        self.sincePrevious = sincePrevious
        self.isFirst = isFirst
        self.phase = phase
    }

    public init?(json: AuraJSON) {
        guard let o = json.objectValue, let code = o["code"]?.stringValue,
            let phase = o["phase"]?.stringValue
        else { return nil }
        let order = o["order"]?.intValue ?? 0
        self.init(
            id: o["id"]?.stringValue ?? "\(code)#\(order)", code: code,
            area: BodyArea(json: o["area"]),
            moment: o["moment"]?.intValue ?? order, order: order,
            sincePrevious: SymptomOffset(json: o["sincePrevious"]),
            isFirst: o["isFirst"]?.boolValue ?? false, phase: phase)
    }

    public var json: AuraJSON {
        .object([
            "id": .string(id), "code": .string(code), "area": area?.json ?? .null,
            "moment": .int(moment), "order": .int(order), "sincePrevious": sincePrevious.json,
            "isFirst": .bool(isFirst), "phase": .string(phase),
        ])
    }
}

/// An after-seizure finding; `customLabel` only for the person's own words (`after.custom`).
public struct FindingEntry: Sendable, Equatable {
    public static let customCode = "after.custom"
    public static let maxLabel = 120

    public var code: String
    public var customLabel: String?
    public var areas: [BodyArea]

    public init(code: String, customLabel: String? = nil, areas: [BodyArea] = []) {
        self.code = code
        self.customLabel = customLabel
        self.areas = areas
    }

    public init?(json: AuraJSON) {
        guard let o = json.objectValue, let code = o["code"]?.stringValue else { return nil }
        self.init(
            code: code, customLabel: o["customLabel"]?.stringValue,
            areas: (o["areas"]?.arrayValue ?? []).compactMap { BodyArea(json: $0) })
    }

    public var json: AuraJSON {
        .object([
            "code": .string(code), "customLabel": .optional(customLabel),
            "areas": .array(areas.map(\.json)),
        ])
    }
}

/// The profile a seizure was classified with, as it was then (D-17).
public struct ProfileSnapshot: Sendable, Equatable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    public init?(json: AuraJSON?) {
        guard let o = json?.objectValue, let id = o["id"]?.stringValue else { return nil }
        self.init(id: id, name: o["name"]?.stringValue ?? "")
    }

    public var json: AuraJSON { .object(["id": .string(id), "name": .string(name)]) }
}

/// A quick-note button tapped while recording.
public struct QuickNote: Sendable, Equatable {
    public var id: String
    public var atMs: Int64
    public var label: String

    public init(id: String, atMs: Int64, label: String) {
        self.id = id
        self.atMs = atMs
        self.label = label
    }

    public init?(json: AuraJSON) {
        guard let o = json.objectValue, let at = o["at"]?.intValue,
            let label = o["label"]?.stringValue
        else { return nil }
        self.init(id: o["id"]?.stringValue ?? "note#\(at)", atMs: Int64(at), label: label)
    }

    public var json: AuraJSON {
        .object(["id": .string(id), "at": .int(Int(atMs)), "label": .string(label)])
    }
}

extension IlaeAnswers {
    public init?(json: AuraJSON?) {
        guard let o = json?.objectValue else { return nil }
        self.init(
            seizureClass: o["class"]?.stringValue, recall: o["recall"]?.stringValue,
            responsive: o["responsive"]?.stringValue,
            bilateralTonicClonic: o["bilateralTonicClonic"]?.stringValue,
            observable: o["observable"]?.stringValue, generalized: o["generalized"]?.stringValue)
    }

    public var json: AuraJSON {
        .object([
            "class": .optional(seizureClass), "recall": .optional(recall),
            "responsive": .optional(responsive),
            "bilateralTonicClonic": .optional(bilateralTonicClonic),
            "observable": .optional(observable), "generalized": .optional(generalized),
        ])
    }
}

/// A `seizure` record read for the editor and the detail screen (docs/spec/data-model.md). It is
/// a view: fields this version does not know stay in the stored record untouched, because the
/// editor writes only the fields it changed.
public struct SeizureRecord: Sendable, Equatable, Identifiable {
    public static let type = "seizure"

    public var id: String
    /// The record's fields as stored, so an edit can keep what this version does not read
    /// (D-18): keys of objects it does not know and entries it cannot read.
    public var stored: [String: AuraJSON]
    public var patientId: String
    public var timeZone: String
    public var start: PhaseMark
    public var auraEnd: PhaseMark?
    public var seizureEnd: PhaseMark?
    public var recoveryEnd: PhaseMark?
    public var status: String
    public var ilae2025: IlaeAnswers?
    public var profile: ProfileSnapshot?
    public var symptoms: [SymptomEntry]
    public var afterFindings: [FindingEntry]
    public var prodromeSecondsBefore: Int?
    public var quickNotes: [QuickNote]
    public var triggerCodes: [String]
    public var notes: String
    public var recordedWhileLocked: Bool
    /// Timed on the Apple Watch and sent to the phone (N9 part 1).
    public var recordedOnWatch: Bool
    public var cancelled: Bool
    public var recoveryOngoing: Bool
    public var isManualEntry: Bool
    public var isEmergencyStop: Bool
    public var recordedBy: String
    /// The seizure's video, if one was linked (N13); the file stays on `video.deviceId`.
    public var video: SeizureVideo?

    public var phases: SeizurePhases {
        SeizurePhases(
            startMs: start.atMs, auraEndMs: auraEnd?.atMs, seizureEndMs: seizureEnd?.atMs,
            recoveryEndMs: recoveryEnd?.atMs)
    }

    /// `nil` when the record has no start mark (nothing can be shown without one).
    public init?(id: String, fields: [String: AuraJSON]) {
        stored = fields
        let phases = fields["phases"]?.objectValue
        guard let start = PhaseMark(json: phases?["start"]) else { return nil }
        func flag(_ name: String) -> Bool { fields[name]?.boolValue ?? false }
        self.id = id
        self.start = start
        auraEnd = PhaseMark(json: phases?["auraEnd"])
        seizureEnd = PhaseMark(json: phases?["seizureEnd"])
        recoveryEnd = PhaseMark(json: phases?["recoveryEnd"])
        patientId = fields["patientId"]?.stringValue ?? ""
        timeZone = fields["timeZone"]?.stringValue ?? "UTC"
        status = fields["status"]?.stringValue ?? "recorded"
        ilae2025 = IlaeAnswers(json: fields["ilae2025"])
        profile = ProfileSnapshot(json: fields["profile"])
        symptoms = (fields["symptoms"]?.arrayValue ?? []).compactMap(SymptomEntry.init(json:))
        afterFindings = (fields["afterFindings"]?.arrayValue ?? []).compactMap(
            FindingEntry.init(json:))
        prodromeSecondsBefore = fields["prodromeSecondsBefore"]?.intValue
        quickNotes = (fields["quickNotes"]?.arrayValue ?? []).compactMap(QuickNote.init(json:))
        triggerCodes = (fields["triggerCodes"]?.arrayValue ?? []).compactMap(\.stringValue)
        notes = fields["notes"]?.stringValue ?? ""
        recordedWhileLocked = flag("recordedWhileLocked")
        recordedOnWatch = flag("recordedOnWatch")
        cancelled = flag("cancelled")
        recoveryOngoing = flag("recoveryOngoing")
        isManualEntry = flag("isManualEntry")
        isEmergencyStop = flag("isEmergencyStop")
        recordedBy = fields["recordedBy"]?.stringValue ?? "self"
        video = SeizureVideo(json: fields["video"])
    }

    /// The fields every new seizure starts with that a recording does not fill in
    /// (D-18: every record has one shape).
    public static let emptyDetails: [String: AuraJSON] = [
        "ilae2025": .null, "profile": .null, "afterFindings": .array([]),
        "prodromeSecondsBefore": .null, "recoveryOngoing": .bool(false),
        "triggerCodes": .array([]), "notes": .string(""), "video": .null, "eegSessionId": .null,
        "place": .null, "heartRate": .null,
    ]
}

extension AuraJSON {
    /// A string, or `null` for none.
    public static func optional(_ text: String?) -> AuraJSON { text.map(AuraJSON.string) ?? .null }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var arrayValue: [AuraJSON]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        switch self {
        case .int(let value): Double(value)
        case .double(let value): value
        default: nil
        }
    }

    public var isNull: Bool { self == .null }
}

extension AuraJSON {
    /// Whether this stored value holds something `known` (this version's own reading of it)
    /// does not: keys, or list entries, a newer version wrote (D-18).
    public func hasKeys(beyond known: AuraJSON?) -> Bool {
        switch (self, known) {
        case (.object(let stored), .object(let mine)?):
            return stored.contains { key, value in
                // A stored null this version leaves out says nothing more.
                guard let read = mine[key] else { return value != .null }
                return value.hasKeys(beyond: read)
            }
        case (.object(let stored), _):
            return !stored.isEmpty
        case (.array(let stored), .array(let mine)?):
            return stored.count != mine.count
                || zip(stored, mine).contains { $0.hasKeys(beyond: $1) }
        default:
            return false
        }
    }

    /// This value written over `stored`, keeping what a newer version added there (D-18):
    /// - an object holding only plain values (one mark, one gap, the ILAE answers, an area)
    ///   keeps the stored keys this version does not set only while none of its own values
    ///   changed; once one changed, the stored extras may describe the old value, so the object
    ///   is written as this version knows it;
    /// - an object holding other objects or lists (a symptom entry, the four marks) keeps the
    ///   stored keys it does not set, and each of its parts follows these rules again.
    /// Anything else is replaced by this value.
    public func keepingUnknown(over stored: AuraJSON?) -> AuraJSON {
        guard case .object(let fresh) = self, case .object(let old)? = stored else { return self }
        let plain = fresh.values.allSatisfy {
            switch $0 {
            case .object, .array: false
            default: true
            }
        }
        if plain {
            return fresh.allSatisfy({ old[$0.key] == $0.value }) ? .object(old) : self
        }
        var merged = old
        for (key, value) in fresh { merged[key] = value.keepingUnknown(over: old[key]) }
        return .object(merged)
    }
}

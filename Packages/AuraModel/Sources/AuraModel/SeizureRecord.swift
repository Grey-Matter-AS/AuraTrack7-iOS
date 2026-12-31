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

/// A place on the body (N8c, docs/spec/editor.md#places): a catalogue part and, for a part
/// with sides, which side. The side comes from where the part was tapped; it is `nil` for a part
/// with no side (the nose) or when the side was not seen. A side this version does not know is
/// kept as written (D-18).
public struct BodyPlace: Sendable, Hashable {
    public static let left = "left"
    public static let right = "right"

    public var part: String
    public var side: String?

    public init(part: String, side: String? = nil) {
        self.part = part
        self.side = side
    }

    public init?(json: AuraJSON?) {
        guard let o = json?.objectValue, let part = o["part"]?.stringValue else { return nil }
        self.init(part: part, side: o["side"]?.stringValue)
    }

    public var json: AuraJSON { .object(["part": .string(part), "side": .optional(side)]) }

    public static func list(_ json: AuraJSON?) -> [BodyPlace] {
        (json?.arrayValue ?? []).compactMap { BodyPlace(json: $0) }
    }

    /// The words for this place: the part's label with its side ("Left Wrist"). `text` gives a
    /// code's label; the side labels hold `{part}`. A side this version does not know is shown
    /// with its code, so nothing is hidden.
    public func label(_ text: (String) -> String) -> String {
        Self.label(part: part, side: side, text)
    }

    public static func label(part: String, side: String?, _ text: (String) -> String) -> String {
        let name = text(part)
        switch side {
        case nil: return name
        case left, right, "both":
            return text("body.side.\(side ?? "")").replacingOccurrences(of: "{part}", with: name)
        case let other?: return "\(name) (\(other))"
        }
    }

    /// The places as read: a part marked on both sides reads once ("Eye, Both Sides"), in the
    /// order first marked.
    public static func labels(_ places: [BodyPlace], _ text: (String) -> String) -> [String] {
        var seen: [String: Set<String>] = [:]
        var order: [String] = []
        for place in places {
            if seen[place.part] == nil { order.append(place.part) }
            seen[place.part, default: []].insert(place.side ?? "")
        }
        return order.flatMap { part -> [String] in
            let sides = seen[part] ?? []
            if sides == [left, right] { return [label(part: part, side: "both", text)] }
            return places.filter { $0.part == part }.reduce(into: [BodyPlace]()) {
                if !$0.contains($1) { $0.append($1) }
            }.map { $0.label(text) }
        }
    }
}

/// One step of how a seizure spread (N8c): a place and, if given, the symptom it was.
public struct SpreadStep: Sendable, Hashable {
    public var place: BodyPlace
    /// The id of one of the seizure's symptoms (`SymptomEntry.id`), or `nil`.
    public var signId: String?

    public init(place: BodyPlace, signId: String? = nil) {
        self.place = place
        self.signId = signId
    }

    public init?(json: AuraJSON) {
        guard let place = BodyPlace(json: json) else { return nil }
        self.init(place: place, signId: json.objectValue?["signId"]?.stringValue)
    }

    public var json: AuraJSON {
        .object([
            "part": .string(place.part), "side": .optional(place.side),
            "signId": .optional(signId),
        ])
    }
}

/// Where a seizure started and how it spread (N8c): the first step is where it started; the
/// path may end by spreading to the whole body. Empty when not given.
public struct SeizureSpread: Sendable, Equatable {
    public static let none = SeizureSpread()

    public var steps: [SpreadStep]
    public var toWholeBody: Bool

    public init(steps: [SpreadStep] = [], toWholeBody: Bool = false) {
        self.steps = steps
        self.toWholeBody = toWholeBody
    }

    public init(json: AuraJSON?) {
        let o = json?.objectValue
        self.init(
            steps: (o?["steps"]?.arrayValue ?? []).compactMap(SpreadStep.init(json:)),
            toWholeBody: o?["toWholeBody"]?.boolValue ?? false)
    }

    public var json: AuraJSON {
        .object(["steps": .array(steps.map(\.json)), "toWholeBody": .bool(toWholeBody)])
    }

    /// Where it started, if given.
    public var start: BodyPlace? { steps.first?.place }
    public var isEmpty: Bool { steps.isEmpty && !toWholeBody }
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
    /// Where it showed (N8c); empty when not given or when the symptom asks no place.
    public var places: [BodyPlace]
    /// Which way, for a symptom that asks a direction: `left` or `right` (towards their left or
    /// right), or `nil` when not seen.
    public var direction: String?
    /// Symptoms with the same moment share one leader line.
    public var moment: Int
    public var order: Int
    public var sincePrevious: SymptomOffset
    public var isFirst: Bool
    /// The phase code as stored; a phase this version does not know is kept as text.
    public var phase: String

    public init(
        id: String, code: String, places: [BodyPlace] = [], direction: String? = nil,
        moment: Int, order: Int, sincePrevious: SymptomOffset, isFirst: Bool, phase: String
    ) {
        self.id = id
        self.code = code
        self.places = places
        self.direction = direction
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
            places: BodyPlace.list(o["places"]), direction: o["direction"]?.stringValue,
            moment: o["moment"]?.intValue ?? order, order: order,
            sincePrevious: SymptomOffset(json: o["sincePrevious"]),
            isFirst: o["isFirst"]?.boolValue ?? false, phase: phase)
    }

    public var json: AuraJSON {
        .object([
            "id": .string(id), "code": .string(code), "places": .array(places.map(\.json)),
            "direction": .optional(direction),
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
    public var places: [BodyPlace]

    public init(code: String, customLabel: String? = nil, places: [BodyPlace] = []) {
        self.code = code
        self.customLabel = customLabel
        self.places = places
    }

    public init?(json: AuraJSON) {
        guard let o = json.objectValue, let code = o["code"]?.stringValue else { return nil }
        self.init(
            code: code, customLabel: o["customLabel"]?.stringValue,
            places: BodyPlace.list(o["places"]))
    }

    public var json: AuraJSON {
        .object([
            "code": .string(code), "customLabel": .optional(customLabel),
            "places": .array(places.map(\.json)),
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
    /// Where it started and how it spread (N8c).
    public var spread: SeizureSpread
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
        spread = SeizureSpread(json: fields["spread"])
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
        "place": .null, "heartRate": .null, "spread": SeizureSpread.none.json,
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

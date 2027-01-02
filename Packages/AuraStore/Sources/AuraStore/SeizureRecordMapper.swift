// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

/// Turns a recording into the fields of a `seizure` record and back (docs/spec/data-model.md).
/// The saved events travel with the record (`recordingEvents`) so a recording can be rebuilt after
/// a crash by replaying them (docs/spec/recording.md).
public enum SeizureRecordMapper {
    public static let recordType = "seizure"

    // MARK: Events

    public static func json(_ event: RecordingEvent) -> AuraJSON {
        var object: [String: AuraJSON] = ["id": .string(event.id), "at": .int(Int(event.atMs))]
        switch event.kind {
        case .start(let seizureId, let patientId, let recordedBy, let timeZone):
            object["kind"] = .string("start")
            object["seizureId"] = .string(seizureId)
            object["patientId"] = .string(patientId)
            object["recordedBy"] = .string(recordedBy.rawValue)
            object["timeZone"] = .string(timeZone)
        case .endAura(let late):
            object["kind"] = .string("end_aura")
            object["late"] = .bool(late)
        case .endSeizure(let late):
            object["kind"] = .string("end_seizure")
            object["late"] = .bool(late)
        case .backToNormal(let late):
            object["kind"] = .string("back_to_normal")
            object["late"] = .bool(late)
        case .autoStop: object["kind"] = .string("auto_stop")
        case .finish: object["kind"] = .string("finish")
        case .cancel: object["kind"] = .string("cancel")
        case .quickNote(let label):
            object["kind"] = .string("quick_note")
            object["label"] = .string(label)
        case .symptom(let code, let phase):
            object["kind"] = .string("symptom")
            object["code"] = .string(code)
            object["phase"] = .string(phase)
        }
        return .object(object)
    }

    /// `nil` for an event this version cannot read; the caller keeps the record as it is.
    public static func event(_ json: AuraJSON) -> RecordingEvent? {
        guard let o = json.objectValue, let id = o["id"]?.stringValue, let at = o["at"]?.intValue,
            let kind = o["kind"]?.stringValue
        else { return nil }
        let late = o["late"].flatMap { if case .bool(let b) = $0 { b } else { nil } } ?? false
        let parsed: RecordingEvent.Kind?
        switch kind {
        case "start":
            guard let seizureId = o["seizureId"]?.stringValue,
                let patientId = o["patientId"]?.stringValue,
                let by = o["recordedBy"]?.stringValue.flatMap(RecordedBy.init(rawValue:)),
                let zone = o["timeZone"]?.stringValue
            else { return nil }
            parsed = .start(
                seizureId: seizureId, patientId: patientId, recordedBy: by, timeZone: zone)
        case "end_aura": parsed = .endAura(late: late)
        case "end_seizure": parsed = .endSeizure(late: late)
        case "back_to_normal": parsed = .backToNormal(late: late)
        case "auto_stop": parsed = .autoStop
        case "finish": parsed = .finish
        case "cancel": parsed = .cancel
        case "quick_note": parsed = o["label"]?.stringValue.map { .quickNote(label: $0) }
        case "symptom":
            parsed = o["code"]?.stringValue.flatMap { code in
                o["phase"]?.stringValue.map { .symptom(code: code, phase: $0) }
            }
        default: parsed = nil
        }
        return parsed.map { RecordingEvent(id: id, atMs: Int64(at), kind: $0) }
    }

    // MARK: Fields

    private static func mark(_ ms: Int64?, late: Bool) -> AuraJSON {
        guard let ms else { return .null }
        return .object(["at": .int(Int(ms)), "source": .string(late ? "entered-later" : "timed")])
    }

    /// A Start event made by a detection on the Watch (detection.md rule 9) has an id with this
    /// prefix, so every replay marks the Start `detected` (approximate) the same way.
    public static let detectedStartPrefix = "detected:"

    private static func startMark(_ session: RecordingSession, events: [RecordingEvent]) -> AuraJSON
    {
        let detected = events.contains {
            if case .start = $0.kind { return $0.id.hasPrefix(detectedStartPrefix) }
            return false
        }
        guard detected else { return mark(session.startMs, late: false) }
        return .object(["at": .int(Int(session.startMs)), "source": .string(PhaseSource.detected)])
    }

    /// The seizure fields for a running or finished recording. Status is `in_progress` until the
    /// recording ends, then `recorded` (it becomes `complete` once the person has looked at it).
    public static func fields(
        for session: RecordingSession, events: [RecordingEvent], recordedWhileLocked: Bool = false,
        recordedOnWatch: Bool = false
    ) -> [String: AuraJSON] {
        let phases: AuraJSON = .object([
            "start": startMark(session, events: events),
            "auraEnd": mark(session.auraEndMs, late: session.auraEndLate),
            "seizureEnd": mark(session.seizureEndMs, late: session.seizureEndLate),
            "recoveryEnd": mark(session.recoveryEndMs, late: session.recoveryEndLate),
        ])
        return [
            "patientId": .string(session.patientId),
            "recordedBy": .string(session.recordedBy.rawValue),
            "timeZone": .string(session.timeZone), "phases": phases,
            "status": .string(session.status == .running ? "in_progress" : "recorded"),
            "isEmergencyStop": .bool(session.autoStopped),
            "cancelled": .bool(session.status == .cancelled),
            "recordedWhileLocked": .bool(recordedWhileLocked),
            "recordedOnWatch": .bool(recordedOnWatch), "isManualEntry": .bool(false),
            "symptoms": .array(symptomEntries(session).map(\.json)),
            "quickNotes": .array(
                session.quickNotes.map {
                    QuickNote(
                        id: $0.id.isEmpty ? "note#\($0.atMs)" : $0.id, atMs: $0.atMs,
                        label: $0.label
                    )
                    .json
                }),
            "recordingEvents": .array(events.map(json)),
        ]
    }

    /// Symptoms tapped while recording, in the order tapped, each timed exactly from the one
    /// before (the first from Start) (docs/spec/editor.md#entries).
    static func symptomEntries(_ session: RecordingSession) -> [SymptomEntry] {
        let sorted = session.symptoms.enumerated().sorted {
            ($0.element.atMs, $0.offset) < ($1.element.atMs, $1.offset)
        }.map(\.element)
        return sorted.enumerated().map { index, symptom in
            let previous = index > 0 ? sorted[index - 1].atMs : session.startMs
            return SymptomEntry(
                id: symptom.id.isEmpty ? "symptom#\(index)" : symptom.id, code: symptom.code,
                moment: index, order: index, sincePrevious: .exact(max(0, symptom.atMs - previous)),
                isFirst: index == 0, phase: symptom.phase)
        }
    }

    /// The values for a new seizure record: the recording's fields and every detail field empty,
    /// so every record has one shape (D-18).
    public static func creating(_ fields: [String: AuraJSON]) -> [String: AuraJSON] {
        SeizureRecord.emptyDetails.merging(fields) { _, recorded in recorded }
    }

    /// The changes a replayed recording may make to a saved record. A replay never undoes what
    /// the person changed (docs/spec/editor.md#replay):
    /// - once the details are saved (`complete`), it adds its events and nothing else;
    /// - otherwise a field is written only while it still holds what the previous replay wrote
    ///   (worked out again from the events the record keeps). A field the person changed, such
    ///   as times fixed with "Save timing only" or `cancelled` after Discard, is left alone.
    ///   If the previous replay cannot be worked out, only the events are added.
    public static func updating(_ fields: [String: AuraJSON], saved: VersionedRecord)
        -> [String: AuraJSON]
    {
        var fields = fields
        // Events this version cannot read (a newer version's) stay, after the ones it can.
        if case .array(let events)? = fields["recordingEvents"],
            case .array(let stored)? = saved.fields["recordingEvents"]?.value
        {
            fields["recordingEvents"] = .array(events + stored.filter { event($0) == nil })
        }
        let eventsOnly = fields.filter { $0.key == "recordingEvents" }
        guard saved.fields["status"]?.value.stringValue != "complete" else { return eventsOnly }
        let known = events(of: saved)
        guard let previousSession = RecordingEngine.replay(known) else { return eventsOnly }
        let previous = Self.fields(
            for: previousSession, events: known,
            recordedWhileLocked: saved.fields["recordedWhileLocked"]?.value.boolValue ?? false,
            recordedOnWatch: saved.fields["recordedOnWatch"]?.value.boolValue ?? false)
        return fields.filter { key, _ in
            key == "recordingEvents" || saved.fields[key] == nil
                || saved.fields[key]?.value == previous[key]
        }
    }

    /// A seizure typed in afterwards (Log past seizure): every time entered later.
    public static func manualFields(
        patientId: String, timeZone: String, startMs: Int64, phases: SeizurePhases,
        prodromeSecondsBefore: Int = 0
    ) -> [String: AuraJSON] {
        let end = phases.seizureEndMs
        let prodrome = min(max(0, prodromeSecondsBefore), 7 * 24 * 3600)
        return creating([
            "prodromeSecondsBefore": prodrome > 0 ? .int(prodrome) : .null,
            "patientId": .string(patientId), "recordedBy": .string(RecordedBy.person.rawValue),
            "timeZone": .string(timeZone),
            "phases": .object([
                "start": mark(startMs, late: true), "auraEnd": mark(phases.auraEndMs, late: true),
                "seizureEnd": mark(end, late: true),
                "recoveryEnd": mark(phases.recoveryEndMs, late: true),
            ]),
            "status": .string("recorded"), "isEmergencyStop": .bool(false),
            "cancelled": .bool(false),
            "recordedWhileLocked": .bool(false), "recordedOnWatch": .bool(false),
            "isManualEntry": .bool(true),
            "symptoms": .array([]), "quickNotes": .array([]),
        ])
    }

    // MARK: Reading

    /// The events saved with a record, in order; events this version cannot read are skipped.
    public static func events(of record: VersionedRecord) -> [RecordingEvent] {
        guard case .array(let items)? = record.fields["recordingEvents"]?.value else { return [] }
        return items.compactMap(event)
    }

    /// The marks of a saved record, in milliseconds.
    public static func phases(of record: VersionedRecord) -> SeizurePhases? {
        guard let phases = record.fields["phases"]?.value.objectValue else { return nil }
        func at(_ name: String) -> Int64? {
            phases[name]?.objectValue?["at"]?.intValue.map(Int64.init)
        }
        guard let start = at("start") else { return nil }
        return SeizurePhases(
            startMs: start, auraEndMs: at("auraEnd"), seizureEndMs: at("seizureEnd"),
            recoveryEndMs: at("recoveryEnd"))
    }
}

/// What Home shows for one saved seizure.
public struct SeizureSummary: Sendable, Equatable, Identifiable {
    public let id: String
    public let startMs: Int64
    public let seizureLengthSec: Int?
    public let isEmergencyStop: Bool
    public let cancelled: Bool
    public let inProgress: Bool
    public let recordedWhileLocked: Bool
    public let isManualEntry: Bool
    /// The person has saved the details (status `complete`).
    public let isComplete: Bool
    /// Whose seizure it is (empty when the record names no one).
    public let patientId: String
    /// Its span for the cluster rule's overlap (D-35).
    public let span: ClusterSpan

    public init?(record: VersionedRecord) {
        guard record.type == SeizureRecordMapper.recordType, !record.isDeleted,
            let phases = SeizureRecordMapper.phases(of: record)
        else { return nil }
        func flag(_ name: String) -> Bool {
            if case .bool(let value)? = record.fields[name]?.value { return value }
            return false
        }
        id = record.id
        startMs = phases.startMs
        seizureLengthSec = SeizureLengths(phases).seizureLengthSec
        isEmergencyStop = flag("isEmergencyStop")
        cancelled = flag("cancelled")
        inProgress = record.fields["status"]?.value.stringValue == "in_progress"
        recordedWhileLocked = flag("recordedWhileLocked")
        isManualEntry = flag("isManualEntry")
        isComplete = record.fields["status"]?.value.stringValue == "complete"
        patientId = record.fields["patientId"]?.value.stringValue ?? ""
        span = ClusterSpan(phases: phases, inProgress: inProgress)
    }
}

extension RecordStore {
    /// The newest seizures first, with their danger flags. Cancelled recordings are listed too
    /// (nothing is hidden).
    public func recentSeizures(limit: Int, plan: EmergencyPlan) -> [(SeizureSummary, DangerFlags)] {
        let all = records(ofType: SeizureRecordMapper.recordType).compactMap(
            SeizureSummary.init(record:))
        // Clusters are counted per person: one person's seizures never count toward another's.
        var flags: [String: DangerFlags] = [:]
        let byPerson = Dictionary(grouping: all.filter { !$0.cancelled }, by: \.patientId)
        for seizures in byPerson.values {
            flags.merge(
                Cluster.flags(
                    for: seizures.map {
                        ClusterInput(
                            id: $0.id, startMs: $0.startMs, seizureLengthSec: $0.seizureLengthSec,
                            isEmergencyStop: $0.isEmergencyStop, endMs: $0.span.endMs)
                    }, plan: plan)
            ) { first, _ in first }
        }
        return all.sorted { $0.startMs > $1.startMs }.prefix(limit).map {
            ($0, flags[$0.id] ?? DangerFlags(flags: [], clusterCount: 0))
        }
    }
}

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

    /// The seizure fields for a running or finished recording. Status is `in_progress` until the
    /// recording ends, then `recorded` (it becomes `complete` once the person has looked at it).
    public static func fields(
        for session: RecordingSession, events: [RecordingEvent], recordedWhileLocked: Bool = false
    ) -> [String: AuraJSON] {
        let phases: AuraJSON = .object([
            "start": mark(session.startMs, late: false),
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
            "recordedWhileLocked": .bool(recordedWhileLocked), "isManualEntry": .bool(false),
            "symptoms": .array(
                session.symptoms.enumerated().map { index, s in
                    .object([
                        "code": .string(s.code), "phase": .string(s.phase), "order": .int(index),
                        "at": .int(Int(s.atMs)),
                    ])
                }),
            "quickNotes": .array(
                session.quickNotes.map {
                    .object(["label": .string($0.label), "at": .int(Int($0.atMs))])
                }
            ),
            "recordingEvents": .array(events.map(json)),
        ]
    }

    /// A seizure typed in afterwards (Log past seizure): every time entered later.
    public static func manualFields(
        patientId: String, timeZone: String, startMs: Int64, phases: SeizurePhases,
        prodromeSecondsBefore: Int = 0
    ) -> [String: AuraJSON] {
        let end = phases.seizureEndMs
        return [
            "prodromeSecondsBefore": .int(min(max(0, prodromeSecondsBefore), 7 * 24 * 3600)),
            "patientId": .string(patientId), "recordedBy": .string(RecordedBy.person.rawValue),
            "timeZone": .string(timeZone),
            "phases": .object([
                "start": mark(startMs, late: true), "auraEnd": mark(phases.auraEndMs, late: true),
                "seizureEnd": mark(end, late: true),
                "recoveryEnd": mark(phases.recoveryEndMs, late: true),
            ]),
            "status": .string("recorded"), "isEmergencyStop": .bool(false),
            "cancelled": .bool(false),
            "recordedWhileLocked": .bool(false), "isManualEntry": .bool(true),
            "symptoms": .array([]), "quickNotes": .array([]),
        ]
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
    }
}

extension RecordStore {
    /// The newest seizures first, with their danger flags. Cancelled recordings are listed too
    /// (nothing is hidden).
    public func recentSeizures(limit: Int, plan: EmergencyPlan) -> [(SeizureSummary, DangerFlags)] {
        let all = records(ofType: SeizureRecordMapper.recordType).compactMap(
            SeizureSummary.init(record:))
        let flags = Cluster.flags(
            for: all.filter { !$0.cancelled }.map {
                ClusterInput(
                    id: $0.id, startMs: $0.startMs, seizureLengthSec: $0.seizureLengthSec,
                    isEmergencyStop: $0.isEmergencyStop)
            }, plan: plan)
        return all.sorted { $0.startMs > $1.startMs }.prefix(limit).map {
            ($0, flags[$0.id] ?? DangerFlags(flags: [], clusterCount: 0))
        }
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import Foundation

// Who the watch belongs to and the explicit send to iPhone (D-35, care-circle.md rule 19; D-32,
// sharing.md rules 15, 16). Plain values and rules, so they are tested on the iPhone too.

/// A person the watch may record for: the id, the name shown and their plan's numbers, nothing
/// else (each person has their own plan).
public struct AuraWatchPerson: Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
    public var alertMinutes: Int
    public var clusterMinCount: Int
    public var clusterWindowMinutes: Int

    public init(
        id: String, name: String, alertMinutes: Int = 5, clusterMinCount: Int = 3,
        clusterWindowMinutes: Int = 8
    ) {
        self.id = id
        self.name = name
        self.alertMinutes = alertMinutes
        self.clusterMinCount = clusterMinCount
        self.clusterWindowMinutes = clusterWindowMinutes
    }

    public var settings: EmergencySettings {
        EmergencySettings(
            emergencyAlertMinutes: alertMinutes, clusterMinCount: clusterMinCount,
            clusterWindowMinutes: clusterWindowMinutes)
    }
}

/// How the watch's recordings reach its iPhone (sharing.md rule 15). Nothing until someone chooses.
public enum AuraWatchSendChoice: String, Codable, Sendable, CaseIterable {
    /// Each recording goes to the iPhone as it is made.
    case automatic
    /// Each recording waits on the watch until Send to iPhone is tapped.
    case whenIChoose
}

/// What is chosen on the watch itself; kept on the watch only.
public struct AuraWatchSettings: Codable, Sendable, Equatable {
    public var sendChoice: AuraWatchSendChoice?

    public init(sendChoice: AuraWatchSendChoice? = nil) {
        self.sendChoice = sendChoice
    }
}

/// The rules of care-circle.md rule 19 and sharing.md rule 15, in one place.
public enum AuraWatchSharing {
    /// Heart rate is read and kept only on an own watch, for its owner's recordings (D-35): a
    /// Caregiver watch, or an owner's watch recording someone they care for, reads none.
    public static func keepsHeartRate(owner: String?, patientId: String) -> Bool {
        guard let owner, !owner.isEmpty else { return false }
        return owner == patientId
    }

    /// Automatic Recording is offered only on an own watch (it measures the wrist it is on).
    public static func offersAutomaticRecording(owner: String?) -> Bool {
        !(owner ?? "").isEmpty
    }

    /// Stored on the seizure: `self` for the owner's own recording, else `carer` (rule 22).
    public static func recordedBy(owner: String?, patientId: String) -> RecordedBy {
        keepsHeartRate(owner: owner, patientId: patientId) ? .person : .carer
    }

    /// A new recording leaves at once only with Send Automatically (rule 15); before anyone
    /// chose, it waits on the watch.
    public static func sendsAtOnce(_ choice: AuraWatchSendChoice?) -> Bool {
        choice == .automatic
    }

    /// The name shown for a person id, or nil when the watch has not heard it.
    public static func name(of id: String, in people: [AuraWatchPerson]) -> String? {
        people.first { $0.id == id }?.name
    }

    /// The Start buttons: one per person the watch may record for, the owner first; a single
    /// Start (for whoever the iPhone fills in) before the iPhone has told the watch anyone.
    public static func starts(_ context: AuraWatchContext) -> [AuraWatchPerson] {
        var people = context.people
        if let owner = context.owner, let index = people.firstIndex(where: { $0.id == owner }) {
            people.insert(people.remove(at: index), at: 0)
        }
        return people
    }

    /// The person a Start from outside the app (the Action button, a complication, Siri) records
    /// for: the owner, or the only person. With several to choose from it still starts at once
    /// (safety first, D-20) with no person, and the iPhone fills in the one it records for; the
    /// in-app Start buttons name the person.
    public static func quickStartPerson(_ context: AuraWatchContext) -> String {
        if let owner = context.owner, !owner.isEmpty { return owner }
        return context.people.count == 1 ? context.people[0].id : ""
    }

    /// Recordings waiting for Send to iPhone: finished, not yet let go, oldest first. A
    /// running recording is never listed (its alerts go anyway).
    public static func notSentYet(_ kept: [AuraWatchKeptRecording]) -> [AuraWatchKeptRecording] {
        kept.filter { !$0.released && !$0.isRunning }.sorted { $0.startMs < $1.startMs }
    }

    /// The kept recordings the watch may let go of: the iPhone said it saved them, and none is
    /// still running here. The only copy is never removed before that.
    public static func releasable(_ kept: [AuraWatchKeptRecording], saved: [String]) -> Set<String>
    {
        Set(kept.filter { saved.contains($0.id) && !$0.isRunning }.map(\.id))
    }
}

/// One recording kept on the watch until the iPhone has it (rule 15): its events, the heart rate
/// read for the wearer, and whether it may leave (`released`).
public struct AuraWatchKeptRecording: Sendable, Equatable {
    public var message: AuraWatchRecordingMessage
    /// True once it may go to the iPhone: made with Send Automatically, or Send to iPhone tapped.
    public var released: Bool

    public init(message: AuraWatchRecordingMessage, released: Bool) {
        self.message = message
        self.released = released
    }

    public var id: String { message.recordingId }
    public var session: RecordingSession? { RecordingEngine.replay(message.events) }
    public var isRunning: Bool { session?.status == .running }
    public var startMs: Int64 { session?.startMs ?? message.events.first?.atMs ?? 0 }

    /// The file's content on the watch.
    public var json: AuraJSON {
        .object([
            "recordingId": .string(message.recordingId),
            "events": .array(message.events.map(SeizureRecordMapper.json)),
            "heartRate": HeartRateSample.json(message.heartRate),
            "released": .bool(released),
        ])
    }

    /// nil when the file is not a kept recording, or holds an event this version can't read
    /// (then the file stays where it is, untouched).
    public init?(json: AuraJSON) {
        guard let object = json.objectValue, let id = object["recordingId"]?.stringValue,
            let items = object["events"]?.arrayValue
        else { return nil }
        let events = items.compactMap(SeizureRecordMapper.event)
        guard events.count == items.count else { return nil }
        self.init(
            message: AuraWatchRecordingMessage(
                recordingId: id, events: events,
                heartRate: HeartRateSample.samples(in: object["heartRate"])),
            released: object["released"] == .bool(true))
    }
}

/// Watch → iPhone: only that a recording started or ended (sharing.md rules 15 and 25). It always
/// goes, whatever the send choice, so the Care Circle is alerted; it carries no phases, notes or
/// heart rate, and the iPhone saves nothing from it.
public struct AuraWatchAlertMessage: Sendable, Equatable {
    static let kind = "aura.watch.alert"

    public var recordingId: String
    public var patientId: String
    public var startMs: Int64
    /// nil while the recording runs.
    public var endedAtMs: Int64?
    /// End Seizure, once tapped (C2); recovery may still be timed.
    public var seizureEndMs: Int64?

    public init(
        recordingId: String, patientId: String, startMs: Int64, endedAtMs: Int64? = nil,
        seizureEndMs: Int64? = nil
    ) {
        self.recordingId = recordingId
        self.patientId = patientId
        self.startMs = startMs
        self.endedAtMs = endedAtMs
        self.seizureEndMs = seizureEndMs
    }

    public var userInfo: [String: Any] {
        var info: [String: Any] = [
            "kind": Self.kind, "recordingId": recordingId, "patientId": patientId,
            "start": startMs,
        ]
        if let endedAtMs { info["endedAt"] = endedAtMs }
        if let seizureEndMs { info["seizureEnd"] = seizureEndMs }
        return info
    }

    public init?(userInfo: [String: Any]) {
        guard userInfo["kind"] as? String == Self.kind,
            let id = userInfo["recordingId"] as? String,
            let patientId = userInfo["patientId"] as? String,
            let start = userInfo["start"] as? Int64
        else { return nil }
        self.init(
            recordingId: id, patientId: patientId, startMs: start,
            endedAtMs: userInfo["endedAt"] as? Int64,
            seizureEndMs: userInfo["seizureEnd"] as? Int64)
    }

    /// The session an alert is made from: the Start, the end of the seizure and, once ended, the
    /// end; nothing else.
    public var session: RecordingSession {
        var session = RecordingSession(
            seizureId: recordingId, patientId: patientId, recordedBy: .carer,
            timeZone: TimeZone.current.identifier, startMs: startMs)
        session.seizureEndMs = seizureEndMs
        if let endedAtMs {
            session.status = .finished
            session.endedAtMs = endedAtMs
        }
        return session
    }
}

extension AuraWatchDetectionMessage {
    /// As kept on the watch while it waits (Only When I Choose): the record's values and its id.
    public var storedFields: [String: AuraJSON] {
        fields.merging(["id": .string(id)]) { _, new in new }
    }

    public init?(stored: AuraJSON) {
        guard let object = stored.objectValue, let id = object["id"]?.stringValue,
            let at = object["at"]?.intValue, let onset = object["onsetAt"]?.intValue,
            let outcome = object["outcome"]?.stringValue,
            let detector = object["detector"]?.stringValue
        else { return nil }
        self.init(
            id: id, atMs: Int64(at), onsetMs: Int64(onset), outcome: outcome,
            recordingId: object["recordingId"]?.stringValue,
            patientId: object["patientId"]?.stringValue ?? "", detector: detector)
    }
}

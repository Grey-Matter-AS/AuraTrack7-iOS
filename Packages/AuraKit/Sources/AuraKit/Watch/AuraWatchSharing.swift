// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import Foundation

// The watch's wearer and the explicit send to iPhone (D-32, docs/spec/sharing.md rules 13–15, Part 0).
// Plain values and rules, so they are tested on the iPhone too.

/// A person the watch may record for or be worn by: the id and the name shown, nothing else.
public struct AuraWatchPerson: Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Who wears this watch (sharing.md rule 13): a person in the household, or a caregiver.
public enum AuraWatchWearer: Sendable, Equatable, Hashable {
    case person(String)
    case caregiver

    /// Stored as `carer` or the person's id (ids are UUIDs, never `carer`).
    public var code: String {
        switch self {
        case .person(let id): id
        case .caregiver: "carer"
        }
    }

    public init?(code: String) {
        guard !code.isEmpty else { return nil }
        self = code == "carer" ? .caregiver : .person(code)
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
    /// `carer`, a person's id, or nil before anyone chose.
    public var wearerCode: String?
    public var sendChoice: AuraWatchSendChoice?

    public init(wearer: AuraWatchWearer? = nil, sendChoice: AuraWatchSendChoice? = nil) {
        self.wearerCode = wearer?.code
        self.sendChoice = sendChoice
    }

    public var wearer: AuraWatchWearer? {
        get { wearerCode.flatMap(AuraWatchWearer.init(code:)) }
        set { wearerCode = newValue?.code }
    }
}

/// The rules of rules 13–15, in one place.
public enum AuraWatchSharing {
    /// Heart rate is read and kept only when the recording's person wears the watch (rule 14).
    /// A caregiver's watch, or one whose wearer nobody chose, reads none.
    public static func keepsHeartRate(wearer: AuraWatchWearer?, patientId: String) -> Bool {
        !patientId.isEmpty && wearer == .person(patientId)
    }

    /// Automatic Recording is offered only for the wearer's own recordings (rule 14): it
    /// measures the wrist it is on.
    public static func offersAutomaticRecording(wearer: AuraWatchWearer?, patientId: String)
        -> Bool
    {
        keepsHeartRate(wearer: wearer, patientId: patientId)
    }

    /// A new recording leaves at once only with Send Automatically (rule 15); before anyone
    /// chose, it waits on the watch.
    public static func sendsAtOnce(_ choice: AuraWatchSendChoice?) -> Bool {
        choice == .automatic
    }

    /// The wearer as it still counts: a person who has left the household is no longer the
    /// wearer, so the question comes back. Before the iPhone has told the watch who is in the
    /// household (an empty list), the choice stays.
    public static func wearer(_ wearer: AuraWatchWearer?, in people: [AuraWatchPerson])
        -> AuraWatchWearer?
    {
        guard case .person(let id) = wearer, !people.isEmpty else { return wearer }
        return people.contains { $0.id == id } ? wearer : nil
    }

    /// The name shown for a person id, or nil when the watch has not heard it.
    public static func name(of id: String, in people: [AuraWatchPerson]) -> String? {
        people.first { $0.id == id }?.name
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
/// goes, whatever the send choice, so the household is alerted; it carries no phases, notes or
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

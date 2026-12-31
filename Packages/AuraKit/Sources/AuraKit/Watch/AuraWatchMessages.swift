// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation

/// What the iPhone and the Apple Watch tell each other (N9 part 1), over WatchConnectivity only:
/// nothing leaves the two devices. Plain property-list values, so the system can queue them while
/// the Watch is out of range.

/// Watch → iPhone: one recording's events so far. Each message is whole on its own, so the phone
/// gets the same record whatever the order (`RecordStore.mergeWatchRecording`).
public struct AuraWatchRecordingMessage: Sendable, Equatable {
    static let kind = "aura.watch.recording"

    public var recordingId: String
    public var events: [RecordingEvent]
    /// Heart rate read during the recording (N9, D-28): `[seconds from Start, beats per minute]`.
    public var heartRate: [HeartRateSample]

    public init(recordingId: String, events: [RecordingEvent], heartRate: [HeartRateSample] = []) {
        self.recordingId = recordingId
        self.events = events
        self.heartRate = heartRate
    }

    public var userInfo: [String: Any] {
        let text = AuraJSON.array(events.map(SeizureRecordMapper.json)).stableText
        var info: [String: Any] = ["kind": Self.kind, "recordingId": recordingId, "events": text]
        if !heartRate.isEmpty { info["heartRate"] = heartRate.flatMap { [$0.second, $0.bpm] } }
        return info
    }

    /// nil for anything else, or events this version cannot read (then nothing is merged and the
    /// Watch keeps its copy).
    public init?(userInfo: [String: Any]) {
        guard userInfo["kind"] as? String == Self.kind,
            let id = userInfo["recordingId"] as? String,
            let text = userInfo["events"] as? String,
            let json = try? JSONDecoder().decode(AuraJSON.self, from: Data(text.utf8)),
            let items = json.arrayValue
        else { return nil }
        let events = items.compactMap(SeizureRecordMapper.event)
        guard events.count == items.count else { return nil }
        let flat = userInfo["heartRate"] as? [Int] ?? []
        let samples = stride(from: 0, to: flat.count - 1, by: 2).map {
            HeartRateSample(second: flat[$0], bpm: flat[$0 + 1])
        }
        self.init(recordingId: id, events: events, heartRate: samples)
    }
}

/// iPhone → Watch: whom the Watch records for, the plan's numbers, the phone's own running
/// recording (so the Watch shows it instead of a second Start), and the Watch recordings the
/// phone has saved (so the Watch can let go of its copy). The household's people by id and name
/// only, so the watch can ask who wears it (D-32, sharing.md rule 13); no records.
public struct AuraWatchContext: Codable, Sendable, Equatable {
    public var patientId: String
    /// `self` or `carer`.
    public var recordedBy: String
    public var alertMinutes: Int
    public var clusterMinCount: Int
    public var clusterWindowMinutes: Int
    /// The phone's own recording: its Start, or nil when none is running.
    public var phoneRecordingStartMs: Int64?
    /// Watch recordings saved on the phone, newest last (at most 20).
    public var saved: [String]
    /// The person's running EEG session, for quick diary entries on the Watch (N12d D11); nil
    /// when none runs.
    public var eegSessionId: String?
    /// The household's people, by id and the name shown (D-32 Part 0).
    public var people: [AuraWatchPerson]

    public init(
        patientId: String = "", recordedBy: String = "carer", alertMinutes: Int = 5,
        clusterMinCount: Int = 3, clusterWindowMinutes: Int = 8,
        phoneRecordingStartMs: Int64? = nil, saved: [String] = [], eegSessionId: String? = nil,
        people: [AuraWatchPerson] = []
    ) {
        self.patientId = patientId
        self.recordedBy = recordedBy
        self.alertMinutes = alertMinutes
        self.clusterMinCount = clusterMinCount
        self.clusterWindowMinutes = clusterWindowMinutes
        self.phoneRecordingStartMs = phoneRecordingStartMs
        self.saved = saved
        self.eegSessionId = eegSessionId
        self.people = people
    }

    static let key = "aura.watch.context"

    public var applicationContext: [String: Any] {
        guard let data = try? JSONEncoder().encode(self),
            let text = String(data: data, encoding: .utf8)
        else { return [:] }
        return [Self.key: text]
    }

    public init?(applicationContext: [String: Any]) {
        guard let text = applicationContext[Self.key] as? String,
            let value = try? JSONDecoder().decode(Self.self, from: Data(text.utf8))
        else { return nil }
        self = value
    }

    public var settings: EmergencySettings {
        EmergencySettings(
            emergencyAlertMinutes: alertMinutes, clusterMinCount: clusterMinCount,
            clusterWindowMinutes: clusterWindowMinutes)
    }

    /// The phone's recording is still running: started under 12 minutes ago.
    public func phoneIsRecording(nowMs: Int64) -> Bool {
        guard let start = phoneRecordingStartMs else { return false }
        return nowMs >= start && nowMs - start < 720_000
    }
}

/// Watch → iPhone: a detection's outcome (N9, detection.md rule 9), kept as a `detectionEvent`
/// record. Debug builds only until regulatory approval.
public struct AuraWatchDetectionMessage: Sendable, Equatable {
    static let kind = "aura.watch.detection"

    public var id: String
    public var atMs: Int64
    public var onsetMs: Int64
    /// `cancelled` or `recorded`.
    public var outcome: String
    public var recordingId: String?
    public var patientId: String
    public var detector: String

    public init(
        id: String, atMs: Int64, onsetMs: Int64, outcome: String, recordingId: String?,
        patientId: String, detector: String
    ) {
        self.id = id
        self.atMs = atMs
        self.onsetMs = onsetMs
        self.outcome = outcome
        self.recordingId = recordingId
        self.patientId = patientId
        self.detector = detector
    }

    public var userInfo: [String: Any] {
        var info: [String: Any] = [
            "kind": Self.kind, "id": id, "at": atMs, "onsetAt": onsetMs, "outcome": outcome,
            "patientId": patientId, "detector": detector,
        ]
        if let recordingId { info["recordingId"] = recordingId }
        return info
    }

    public init?(userInfo: [String: Any]) {
        guard userInfo["kind"] as? String == Self.kind, let id = userInfo["id"] as? String,
            let at = userInfo["at"] as? Int64, let onset = userInfo["onsetAt"] as? Int64,
            let outcome = userInfo["outcome"] as? String,
            let detector = userInfo["detector"] as? String
        else { return nil }
        self.init(
            id: id, atMs: at, onsetMs: onset, outcome: outcome,
            recordingId: userInfo["recordingId"] as? String,
            patientId: userInfo["patientId"] as? String ?? "", detector: detector)
    }

    /// The record's values (data-model.md `detectionEvent`).
    public var fields: [String: AuraJSON] {
        [
            "at": .int(Int(atMs)), "onsetAt": .int(Int(onsetMs)), "outcome": .string(outcome),
            "recordingId": .optional(recordingId), "patientId": .string(patientId),
            "detector": .string(detector),
        ]
    }
}

/// Watch → iPhone: a quick EEG diary entry (N12d D11): a moment or an activity at the time it was
/// tapped, or "Felt Something Unusual" with the event button. Its id is made on the Watch, so a
/// message that comes twice adds one entry.
public struct AuraWatchEegMessage: Sendable, Equatable {
    static let kind = "aura.watch.eeg"

    /// The entries offered on the Watch: codes only, the words come from the labels.
    public static let quickCodes = [
        "activity.went_to_bed", "activity.woke_up", "activity.eating_drinking",
        "activity.sitting_resting", "activity.walking",
    ]

    public var id: String
    public var sessionId: String
    public var patientId: String
    public var atMs: Int64
    /// An activity code, or nil for "Felt Something Unusual".
    public var activityCode: String?
    public var eventButton: Bool?

    public init(
        id: String = UUID().uuidString.lowercased(), sessionId: String, patientId: String,
        atMs: Int64, activityCode: String?, eventButton: Bool? = nil
    ) {
        self.id = id
        self.sessionId = sessionId
        self.patientId = patientId
        self.atMs = atMs
        self.activityCode = activityCode
        self.eventButton = eventButton
    }

    public var userInfo: [String: Any] {
        var info: [String: Any] = [
            "kind": Self.kind, "id": id, "sessionId": sessionId, "patientId": patientId,
            "at": atMs,
        ]
        if let activityCode { info["activityCode"] = activityCode }
        if let eventButton { info["eventButton"] = eventButton }
        return info
    }

    public init?(userInfo: [String: Any]) {
        guard userInfo["kind"] as? String == Self.kind, let id = userInfo["id"] as? String,
            let session = userInfo["sessionId"] as? String, let at = userInfo["at"] as? Int64
        else { return nil }
        self.init(
            id: id, sessionId: session, patientId: userInfo["patientId"] as? String ?? "",
            atMs: at, activityCode: userInfo["activityCode"] as? String,
            eventButton: userInfo["eventButton"] as? Bool)
    }

    /// The diary entry it stands for.
    public var entry: EegActivity {
        EegActivity(
            id: id, patientId: patientId, sessionId: sessionId,
            kind: activityCode == nil ? EegActivity.event : EegActivity.activity,
            activityCode: activityCode, startMs: atMs, eventButton: eventButton)
    }
}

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

    public init(recordingId: String, events: [RecordingEvent]) {
        self.recordingId = recordingId
        self.events = events
    }

    public var userInfo: [String: Any] {
        let text = AuraJSON.array(events.map(SeizureRecordMapper.json)).stableText
        return ["kind": Self.kind, "recordingId": recordingId, "events": text]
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
        self.init(recordingId: id, events: events)
    }
}

/// iPhone → Watch: whom the Watch records for, the plan's numbers, the phone's own running
/// recording (so the Watch shows it instead of a second Start), and the Watch recordings the
/// phone has saved (so the Watch can let go of its copy). No names and no records.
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

    public init(
        patientId: String = "", recordedBy: String = "carer", alertMinutes: Int = 5,
        clusterMinCount: Int = 3, clusterWindowMinutes: Int = 8,
        phoneRecordingStartMs: Int64? = nil, saved: [String] = []
    ) {
        self.patientId = patientId
        self.recordedBy = recordedBy
        self.alertMinutes = alertMinutes
        self.clusterMinCount = clusterMinCount
        self.clusterWindowMinutes = clusterWindowMinutes
        self.phoneRecordingStartMs = phoneRecordingStartMs
        self.saved = saved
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

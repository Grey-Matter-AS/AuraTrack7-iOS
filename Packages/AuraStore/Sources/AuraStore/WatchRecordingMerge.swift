// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

/// A recording timed on the Apple Watch, arriving on the phone (N9 part 1). Each message from the
/// Watch carries the recording's events so far; the phone joins them with the events it already
/// saved (by event id), sorts them by time and replays them with the same engine. So a message
/// that comes twice, late, or before an earlier one gives the same record, and nothing is lost
/// when the Watch was out of range (the system keeps the messages until they are delivered).
public struct WatchMergeResult: Sendable, Equatable {
    public var session: RecordingSession
    /// Events this message added to what the phone had.
    public var added: Int
}

extension RecordStore {
    /// Merges a Watch recording's events into its seizure record; nil (and nothing written) when
    /// the events do not make a recording with this id (no Start yet, or another id). The Start's
    /// person is filled in with `patientId` when the Watch did not know it.
    @discardableResult
    public func mergeWatchRecording(
        id recordingId: String, events incoming: [RecordingEvent], patientId: String,
        heartRate: [HeartRateSample] = []
    ) async throws -> WatchMergeResult? {
        let saved = record(type: SeizureRecordMapper.recordType, id: recordingId)
        if let saved, saved.isDeleted { return nil }
        let known = saved.map(SeizureRecordMapper.events(of:)) ?? []
        let knownIds = Set(known.map(\.id))
        var seen = knownIds
        let fresh = incoming.filter { seen.insert($0.id).inserted }
            .map { Self.withPerson($0, patientId: patientId) }
        let all = (known + fresh).sorted { ($0.atMs, $0.id) < ($1.atMs, $1.id) }
        guard let session = RecordingEngine.replay(all), session.seizureId == recordingId else {
            return nil
        }
        // Each message carries every sample so far: the longer list wins (D-28).
        let savedSamples =
            saved.map { HeartRateSample.samples(in: $0.fields["heartRate"]?.value) } ?? []
        let newHeartRate = heartRate.count > savedSamples.count
        guard !fresh.isEmpty || saved == nil || newHeartRate else {
            return WatchMergeResult(session: session, added: 0)
        }
        var fields = SeizureRecordMapper.fields(
            for: session, events: all, recordedOnWatch: true)
        if newHeartRate { fields["heartRate"] = HeartRateSample.json(heartRate) }
        if let saved {
            var changes = SeizureRecordMapper.updating(fields, saved: saved)
            if newHeartRate { changes["heartRate"] = fields["heartRate"] }
            try update(type: SeizureRecordMapper.recordType, id: recordingId, changes: changes)
        } else {
            try create(
                type: SeizureRecordMapper.recordType, id: recordingId,
                values: SeizureRecordMapper.creating(fields))
        }
        return WatchMergeResult(session: session, added: fresh.count)
    }

    /// The Watch had no person yet (never opened next to the phone): the phone's own person.
    static func withPerson(_ event: RecordingEvent, patientId: String) -> RecordingEvent {
        guard case .start(let seizureId, let person, let recordedBy, let zone) = event.kind,
            person.isEmpty, !patientId.isEmpty
        else { return event }
        return RecordingEvent(
            id: event.id, atMs: event.atMs,
            kind: .start(
                seizureId: seizureId, patientId: patientId, recordedBy: recordedBy, timeZone: zone))
    }
}

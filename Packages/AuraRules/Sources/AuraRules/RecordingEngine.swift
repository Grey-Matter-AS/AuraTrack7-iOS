// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// What the recording screen shows (docs/spec/recording.md#derive-what-the-screen-shows).
public struct RecordingView: Sendable, Equatable {
    public enum Stage: String, Sendable, Equatable {
        case aura, seizure, recovery, done, cancelled
    }

    public let stage: Stage
    public let elapsedSec: Int
    public let stageSec: Int
    public let alert: AlertState
    /// The caller should send an `auto_stop` event; `derive` itself changes nothing.
    public let autoStopDue: Bool
}

/// The recording engine: pure functions, no clock, no store, no screen
/// (docs/spec/recording.md). Time comes from the stamps on the events.
public enum RecordingEngine {
    public static let maxEvents = 1_000
    public static let maxNotes = 200
    public static let maxSymptoms = 200

    /// Applies one event. `session` is `nil` when nothing has been recorded. Applying an event twice,
    /// or to a recording that is not running, changes nothing.
    public static func reduce(_ session: RecordingSession?, _ event: RecordingEvent)
        -> RecordingSession?
    {
        if case .start(let seizureId, let patientId, let recordedBy, let timeZone) = event.kind {
            guard session == nil else { return session }
            var created = RecordingSession(
                seizureId: seizureId, patientId: patientId, recordedBy: recordedBy,
                timeZone: timeZone, startMs: event.atMs)
            created.appliedIds.insert(event.id)
            return created
        }
        guard var s = session, s.status == .running, !s.appliedIds.contains(event.id),
            s.appliedIds.count < maxEvents
        else { return session }
        s.appliedIds.insert(event.id)
        let latest = [s.startMs, s.auraEndMs, s.seizureEndMs, s.recoveryEndMs].compactMap { $0 }
            .max()
        let mark = max(event.atMs, latest ?? s.startMs)
        let noteTime = max(event.atMs, s.startMs)

        switch event.kind {
        case .start:
            break
        case .endAura(let late):
            if s.auraEndMs == nil && s.seizureEndMs == nil {
                s.auraEndMs = mark
                s.auraEndLate = late
            }
        case .endSeizure(let late):
            if s.seizureEndMs == nil {
                s.auraEndMs = s.auraEndMs ?? s.startMs
                s.seizureEndMs = mark
                s.seizureEndLate = late
            }
        case .backToNormal(let late):
            if s.recoveryEndMs == nil {
                s.auraEndMs = s.auraEndMs ?? s.startMs
                if s.seizureEndMs == nil {
                    s.seizureEndMs = mark
                    s.seizureEndLate = late
                }
                s.recoveryEndMs = mark
                s.recoveryEndLate = late
                s.status = .finished
                s.endedAtMs = mark
            }
        case .autoStop:
            if s.seizureEndMs == nil {
                s.autoStopped = true
                s.status = .finished
                s.endedAtMs = max(mark, s.startMs + Int64(EmergencyPlan.autoStopSec) * 1000)
            }
        case .finish:
            s.status = .finished
            s.endedAtMs = mark
        case .cancel:
            s.status = .cancelled
            s.endedAtMs = mark
        case .quickNote(let label):
            if s.quickNotes.count < maxNotes {
                s.quickNotes.append(RecordedQuickNote(label: label, atMs: noteTime, id: event.id))
            }
        case .symptom(let code, let phase):
            if s.symptoms.count < maxSymptoms {
                s.symptoms.append(
                    RecordedSymptom(code: code, phase: phase, atMs: noteTime, id: event.id))
            }
        }
        return s
    }

    /// Replays a list of events, the same way whether saved one by one, replayed after a crash or
    /// taken out of the locked-start drop box.
    public static func replay(_ events: [RecordingEvent]) -> RecordingSession? {
        events.reduce(nil as RecordingSession?) { reduce($0, $1) }
    }

    /// What the screen shows at `nowMs`. Whole seconds, rounded down, never below 0.
    public static func derive(
        _ session: RecordingSession, nowMs: Int64, plan: EmergencyPlan
    ) -> RecordingView {
        func whole(_ from: Int64, _ to: Int64) -> Int { Int(max(0, to - from) / 1000) }
        let elapsed = whole(session.startMs, nowMs)
        switch session.status {
        case .cancelled:
            return RecordingView(
                stage: .cancelled, elapsedSec: elapsed, stageSec: 0, alert: .recording,
                autoStopDue: false)
        case .finished:
            let end =
                session.autoStopped
                ? session.startMs + Int64(EmergencyPlan.autoStopSec) * 1000
                : (session.endedAtMs ?? nowMs)
            return RecordingView(
                stage: .done, elapsedSec: whole(session.startMs, end), stageSec: 0,
                alert: .recording, autoStopDue: false)
        case .running:
            if let seizureEnd = session.seizureEndMs {
                return RecordingView(
                    stage: .recovery, elapsedSec: elapsed, stageSec: whole(seizureEnd, nowMs),
                    alert: .recording, autoStopDue: false)
            }
            let state = plan.state(elapsedSec: elapsed)
            if let auraEnd = session.auraEndMs {
                return RecordingView(
                    stage: .seizure, elapsedSec: elapsed, stageSec: whole(auraEnd, nowMs),
                    alert: state, autoStopDue: state == .autoStop)
            }
            return RecordingView(
                stage: .aura, elapsedSec: elapsed, stageSec: elapsed, alert: state,
                autoStopDue: state == .autoStop)
        }
    }

    /// A recording found later, after the app was closed or locked for a long time: if it is still
    /// running with no seizure end and 12 minutes have passed, it ends at Start + 12 minutes.
    public static func settle(
        _ session: RecordingSession, nowMs: Int64, eventId: String
    ) -> RecordingSession {
        let limit = session.startMs + Int64(EmergencyPlan.autoStopSec) * 1000
        guard session.status == .running, session.seizureEndMs == nil, nowMs >= limit else {
            return session
        }
        let event = RecordingEvent(id: eventId, atMs: limit, kind: .autoStop)
        return reduce(session, event) ?? session
    }
}

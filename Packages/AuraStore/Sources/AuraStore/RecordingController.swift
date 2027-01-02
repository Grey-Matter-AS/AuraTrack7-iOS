// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation
import Observation

/// A recording started or ended on this device.
public enum RecordingLifecycle: Sendable, Equatable {
    case started(RecordingSession)
    /// End Seizure while the recording goes on timing recovery (C2: the caregivers are told, so
    /// their own long-seizure reminder is withdrawn).
    case seizureEnded(RecordingSession)
    case ended(RecordingSession)
}

/// Runs one recording: the pure engine for what happens, the store for saving every tap, the
/// scheduler for alerts that fire with the app closed. The screen reacts from memory first, so
/// Start responds at once; saving follows in order, and a failed save shows a warning and is
/// retried with the next tap (docs/decisions/locked-start.md, part B).
@MainActor @Observable
public final class RecordingController {
    public private(set) var session: RecordingSession?
    public private(set) var events: [RecordingEvent] = []
    public private(set) var view: RecordingView?
    /// At Start: the recent seizures already reach the cluster count.
    public private(set) var clusterWarning = false
    /// Set when saving failed; cleared when a later save works. The recording goes on in memory.
    public private(set) var saveFailed = false
    /// A recording found after the app was closed that is still running: the person is asked
    /// whether it is still happening or has ended.
    public private(set) var needsRecoveryAnswer = false

    @ObservationIgnored private let store: RecordStore
    @ObservationIgnored private let scheduler: any AlertScheduler
    @ObservationIgnored private let nowMs: @Sendable () -> Int64
    @ObservationIgnored private let makeId: @Sendable () -> String
    @ObservationIgnored private let settings: @MainActor () -> EmergencySettings
    /// The plan text for the alert notification when this device shows first aid on the Lock
    /// Screen (D-26); nil otherwise.
    @ObservationIgnored public var lockScreenText: @MainActor () -> String? = { nil }
    @ObservationIgnored private var saving: Task<Void, Never>?
    /// Started from the Lock Screen (the record's `recordedWhileLocked`): Video shows only with
    /// `lockedVideo` on (D-27).
    @ObservationIgnored public private(set) var recordedWhileLocked = false
    /// Told when a recording starts here and when it ends (saved, cancelled or stopped by the
    /// 12-minute rule): the Care Circle stays findable and carers are alerted (N16, N17).
    @ObservationIgnored public var onLifecycle: @MainActor (RecordingLifecycle) -> Void = { _ in }

    public init(
        store: RecordStore, scheduler: any AlertScheduler = NoAlertScheduler(),
        settings: @escaping @MainActor () -> EmergencySettings = { EmergencySettings() },
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) },
        makeId: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.store = store
        self.scheduler = scheduler
        self.settings = settings
        self.nowMs = now
        self.makeId = makeId
    }

    public var plan: EmergencyPlan { EmergencyPlan(settings()) }
    public var isRecording: Bool { session?.status == .running }

    // MARK: Start and taps

    /// Starts a recording. Everything the screen needs is in memory before this returns; saving,
    /// the alerts and the cluster check follow.
    public func start(
        patientId: String, recordedBy: RecordedBy, timeZone: String = TimeZone.current.identifier
    ) {
        guard session == nil || session?.status != .running else { return }
        let seizureId = makeId()
        let event = RecordingEvent(
            id: makeId(), atMs: nowMs(),
            kind: .start(
                seizureId: seizureId, patientId: patientId, recordedBy: recordedBy,
                timeZone: timeZone))
        events = [event]
        session = RecordingEngine.reduce(nil, event)
        clusterWarning = false
        saveFailed = false
        needsRecoveryAnswer = false
        refresh()
        guard let session else { return }
        onLifecycle(.started(session))
        let startMs = session.startMs
        let patient = patientId
        let text = lockScreenText()
        enqueue { [self] in
            // The alerts first (C4): they must reach the system before anything that can be slow
            // or fail, in case the phone is locked straight after Start and the app is suspended.
            // In the same queue as the taps, so an End Seizure after this always cancels them.
            await scheduler.schedule(
                AlertSchedule.make(
                    startMs: startMs, plan: plan, nowMs: nowMs(), lockScreenText: text),
                nowMs: nowMs())
            await persist()
            // Only this person's seizures count (D-35), and a recording of the same seizure
            // still running on another device does not.
            let previous = await store.recentSeizures(limit: 50, plan: plan)
                .filter {
                    !$0.0.cancelled && $0.0.id != seizureId
                        && ($0.0.patientId == patient || $0.0.patientId.isEmpty)
                }
                .map { $0.0.span }
            let warning = Cluster.warningAtStart(
                nowMs: startMs, previous: previous, plan: plan)
            await MainActor.run { self.clusterWarning = warning.warn }
        }
    }

    /// One tap: End aura, End seizure, Back to normal, Stop, a quick note or a symptom.
    public func send(_ kind: RecordingEvent.Kind) {
        guard session?.status == .running else { return }
        let event = RecordingEvent(id: makeId(), atMs: nowMs(), kind: kind)
        apply(event)
    }

    private func apply(_ event: RecordingEvent) {
        guard let current = session else { return }
        events.append(event)
        session = RecordingEngine.reduce(current, event)
        if current.status == .running, let ended = session, ended.status != .running {
            onLifecycle(.ended(ended))
        } else if current.seizureEndMs == nil, let now = session, now.seizureEndMs != nil {
            onLifecycle(.seizureEnded(now))
        }
        // Once the seizure has ended there is no alert (recording.md, derive rule 2): End
        // Seizure cancels the long-seizure alert and the 12-minute stop although the recording
        // runs on through recovery (C1).
        let seizureEnded = current.seizureEndMs == nil && session?.seizureEndMs != nil
        let stopped = session?.status != .running
        refresh()
        enqueue { [self] in
            if seizureEnded || stopped { await scheduler.cancelAll() }
            await persist()
        }
    }

    /// Recomputes what the screen shows from the clock, and sends the 12-minute stop when it is due.
    public func refresh() {
        guard let session else {
            view = nil
            return
        }
        let derived = RecordingEngine.derive(session, nowMs: nowMs(), plan: plan)
        view = derived
        if derived.autoStopDue {
            apply(RecordingEvent(id: makeId(), atMs: nowMs(), kind: .autoStop))
        }
    }

    /// The person closes a finished recording's screen.
    public func dismiss() {
        guard session?.status != .running else { return }
        session = nil
        events = []
        view = nil
        clusterWarning = false
    }

    // MARK: Crash recovery

    /// On launch: rebuilds a recording that was still `in_progress` by replaying its saved events.
    /// One past 12 minutes ends at once (`settle`); one still running asks the person.
    public func recover() async {
        guard session == nil else { return }
        let now = nowMs()
        let saved = await store.records(ofType: SeizureRecordMapper.recordType)
            .filter { $0.fields["status"]?.value.stringValue == "in_progress" }
            // A recording the Watch is still timing is the Watch's (N9 part 1); after the
            // 12 minutes it is settled here like any other.
            .filter { !Self.timedOnWatchNow($0, nowMs: now) }
            .map { (record: $0, events: SeizureRecordMapper.events(of: $0)) }
            .compactMap { pair in
                RecordingEngine.replay(pair.events).map {
                    (
                        session: $0, events: pair.events,
                        locked: pair.record.fields["recordedWhileLocked"]?.value == .bool(true)
                    )
                }
            }
        guard let newest = saved.max(by: { $0.session.startMs < $1.session.startMs }) else {
            return
        }
        let rebuilt = newest.session
        events = newest.events
        recordedWhileLocked = newest.locked
        let settled = RecordingEngine.settle(rebuilt, nowMs: nowMs(), eventId: makeId())
        session = settled
        refresh()
        if settled != rebuilt {
            enqueue { [self] in
                await persist()
                await scheduler.cancelAll()
            }
        } else if settled.status == .running {
            // One started from outside the app is not lost: it was running while the phone was
            // locked, so it carries on without the "was the app closed" question.
            needsRecoveryAnswer = !newest.locked
            // In recovery the seizure has ended: no alert (C1).
            guard settled.seizureEndMs == nil else { return }
            let startMs = settled.startMs
            let text = lockScreenText()
            await scheduler.schedule(
                AlertSchedule.make(
                    startMs: startMs, plan: plan, nowMs: nowMs(), lockScreenText: text),
                nowMs: nowMs())
        }
    }

    /// A Watch recording that started less than 12 minutes ago: the Watch is still timing it.
    static func timedOnWatchNow(_ record: VersionedRecord, nowMs: Int64) -> Bool {
        guard record.fields["recordedOnWatch"]?.value == .bool(true),
            let start = SeizureRecordMapper.phases(of: record)?.startMs
        else { return false }
        return nowMs - start < Int64(EmergencyPlan.autoStopSec) * 1000
    }

    /// "It is still happening": the recording carries on from where it was.
    public func recoveryStillHappening() { needsRecoveryAnswer = false }

    /// "It ended": at the time the person gives (the default is the last tap), marked as entered
    /// later. Never in the future, never before the start.
    public func recoveryEnded(atMs: Int64) {
        guard let current = session, current.status == .running else { return }
        needsRecoveryAnswer = false
        let at = min(max(atMs, current.startMs), nowMs())
        apply(RecordingEvent(id: makeId(), atMs: at, kind: .endSeizure(late: true)))
        apply(RecordingEvent(id: makeId(), atMs: at, kind: .finish))
    }

    /// The time of the last tap of a recovered recording: the default for "when did it end".
    public var lastTapMs: Int64? {
        events.map(\.atMs).max()
    }

    // MARK: Saving

    /// Saves in order, one at a time, whatever the screen does meanwhile.
    private func enqueue(_ work: @escaping @MainActor @Sendable () async -> Void) {
        let previous = saving
        saving = Task { @MainActor in
            await previous?.value
            await work()
        }
    }

    /// Waits until everything so far is saved (tests, and before the app is closed).
    public func waitUntilSaved() async { await saving?.value }

    private func persist() async {
        guard let session else { return }
        let fields = SeizureRecordMapper.fields(
            for: session, events: events, recordedWhileLocked: recordedWhileLocked)
        do {
            if let saved = await store.record(
                type: SeizureRecordMapper.recordType, id: session.seizureId)
            {
                try await store.update(
                    type: SeizureRecordMapper.recordType, id: session.seizureId,
                    changes: SeizureRecordMapper.updating(fields, saved: saved))
            } else {
                try await store.create(
                    type: SeizureRecordMapper.recordType, id: session.seizureId,
                    values: SeizureRecordMapper.creating(fields))
            }
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}

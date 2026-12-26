// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation
import Testing

@testable import AuraStore

private final class FakeTime: @unchecked Sendable {
    var ms: Int64 = 1_800_000_000_000
    func advance(seconds: Double) { ms += Int64(seconds * 1000) }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func next() -> String {
        lock.lock()
        defer { lock.unlock() }
        n += 1
        return "id-\(n)"
    }
}

@MainActor
struct RecordingControllerTests {
    private struct Rig {
        let storage: MemoryRecordStorage
        let time: FakeTime
        let scheduler: NoAlertScheduler
        let store: RecordStore
        let controller: RecordingController
    }

    private let sharedKey = MemoryDeviceKey()
    private let ids = RecordingControllerTests.sharedIds
    private static let sharedIds = Counter()

    private func rig(storage: MemoryRecordStorage? = nil, time: FakeTime = FakeTime()) throws -> Rig
    {
        let storage = storage ?? MemoryRecordStorage()
        let key = sharedKey
        let store = try RecordStore.open(storage: storage, keyProvider: key, now: { time.ms })
        let scheduler = NoAlertScheduler()
        let controller = RecordingController(
            store: store, scheduler: scheduler, now: { time.ms }, makeId: { ids.next() })
        return Rig(
            storage: storage, time: time, scheduler: scheduler, store: store, controller: controller
        )
    }

    @Test func startIsInMemoryAtOnceAndSavedAndScheduledAfter() async throws {
        let r = try rig()
        r.controller.start(patientId: "p", recordedBy: .carer, timeZone: "Europe/Oslo")
        #expect(r.controller.isRecording)
        #expect(r.controller.view?.stage == .aura)
        await r.controller.waitUntilSaved()
        let saved = await r.store.records(ofType: "seizure")
        #expect(saved.count == 1)
        #expect(saved.first?.fields["status"]?.value == .string("in_progress"))
        #expect(await r.scheduler.scheduled.map(\.kind) == [.warning, .alert, .autoStop])
    }

    @Test func tapsAreSavedAndFinishingCancelsTheAlerts() async throws {
        let r = try rig()
        r.controller.start(patientId: "p", recordedBy: .carer)
        r.time.advance(seconds: 20)
        r.controller.send(.endAura(late: false))
        r.time.advance(seconds: 40)
        r.controller.send(.endSeizure(late: false))
        r.time.advance(seconds: 60)
        r.controller.send(.backToNormal(late: false))
        await r.controller.waitUntilSaved()
        let record = try #require(await r.store.records(ofType: "seizure").first)
        #expect(record.fields["status"]?.value == .string("recorded"))
        let phases = try #require(SeizureRecordMapper.phases(of: record))
        #expect(SeizureLengths(phases).seizureLengthSec == 60)
        #expect(await r.scheduler.scheduled.isEmpty)
        #expect(r.controller.view?.stage == .done)
    }

    @Test func theAlertCountsFromStartAndTheTwelveMinuteStopLeavesTheEndUnknown() async throws {
        let r = try rig()
        r.controller.start(patientId: "p", recordedBy: .person)
        r.time.advance(seconds: 240)
        r.controller.refresh()
        #expect(r.controller.view?.alert == .warning)
        r.time.advance(seconds: 60)
        r.controller.refresh()
        #expect(r.controller.view?.alert == .alert)
        r.time.advance(seconds: 420)
        r.controller.refresh()
        #expect(r.controller.session?.autoStopped == true)
        await r.controller.waitUntilSaved()
        let record = try #require(await r.store.records(ofType: "seizure").first)
        #expect(record.fields["isEmergencyStop"]?.value == .bool(true))
        #expect(SeizureRecordMapper.phases(of: record)?.seizureEndMs == nil)
    }

    @Test func aRecordingLostToAClosedAppIsAskedAbout() async throws {
        let first = try rig()
        first.controller.start(patientId: "p", recordedBy: .carer)
        first.time.advance(seconds: 90)
        first.controller.send(.endAura(late: false))
        await first.controller.waitUntilSaved()

        // The app is closed and opened again two minutes later.
        first.time.advance(seconds: 30)
        let second = try rig(storage: first.storage, time: first.time)
        await second.controller.recover()
        #expect(second.controller.needsRecoveryAnswer)
        #expect(second.controller.session?.auraEndMs != nil)

        let lastTap = try #require(second.controller.lastTapMs)
        second.controller.recoveryEnded(atMs: lastTap)
        await second.controller.waitUntilSaved()
        let record = try #require(await second.store.records(ofType: "seizure").first)
        #expect(record.fields["status"]?.value == .string("recorded"))
        let phases = try #require(record.fields["phases"]?.value.objectValue)
        #expect(phases["seizureEnd"]?.objectValue?["source"] == .string("entered-later"))
    }

    @Test func aRecordingFoundAfterTwelveMinutesStopsAtOnce() async throws {
        let first = try rig()
        first.controller.start(patientId: "p", recordedBy: .carer)
        await first.controller.waitUntilSaved()
        first.time.advance(seconds: 2000)
        let second = try rig(storage: first.storage, time: first.time)
        await second.controller.recover()
        #expect(!second.controller.needsRecoveryAnswer)
        #expect(second.controller.session?.autoStopped == true)
        #expect(second.controller.session?.seizureEndMs == nil)
        await second.controller.waitUntilSaved()
        let record = try #require(await second.store.records(ofType: "seizure").first)
        #expect(record.fields["isEmergencyStop"]?.value == .bool(true))
    }

    @Test func theClusterWarningShowsAtStartWhenRecentSeizuresReachTheCount() async throws {
        let r = try rig()
        for offset in [-420.0, -240.0] {
            let start = r.time.ms + Int64(offset * 1000)
            let fields = SeizureRecordMapper.manualFields(
                patientId: "p", timeZone: "UTC", startMs: start,
                phases: SeizurePhases(startMs: start, seizureEndMs: start + 30_000))
            try await r.store.create(type: "seizure", values: fields)
        }
        r.controller.start(patientId: "p", recordedBy: .carer)
        await r.controller.waitUntilSaved()
        #expect(r.controller.clusterWarning)
    }

    @Test func aSecondStartDoesNotRestartARunningRecording() async throws {
        let r = try rig()
        r.controller.start(patientId: "p", recordedBy: .carer)
        let first = r.controller.session?.seizureId
        r.time.advance(seconds: 10)
        r.controller.start(patientId: "p", recordedBy: .carer)
        #expect(r.controller.session?.seizureId == first)
    }
}

struct CombinedAlertSchedulerTests {
    @Test func everySchedulerGetsTheAlertsAndTheCancel() async {
        let first = NoAlertScheduler()
        let second = NoAlertScheduler()
        let combined = CombinedAlertScheduler(base: first, extras: [second])
        let alerts = AlertSchedule.make(startMs: 0, plan: EmergencyPlan(), nowMs: 0)
        await combined.schedule(alerts, nowMs: 0)
        let firstGot = await first.scheduled
        let secondGot = await second.scheduled
        #expect(!alerts.isEmpty && firstGot == alerts && secondGot == alerts)
        await combined.cancelAll()
        let firstCancels = await first.cancelCount
        let secondCancels = await second.cancelCount
        #expect(firstCancels == 1 && secondCancels == 1)
    }
}

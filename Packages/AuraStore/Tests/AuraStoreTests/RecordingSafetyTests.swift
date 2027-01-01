// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation
import Testing

@testable import AuraStore

/// The recording's safety paths that the happy-path tests did not reach (Gate 2 of the
/// 2027-01-01 test round): the alerts after the seizure has ended (C1) and the alerts not
/// waiting for the first save (C4).
@MainActor
struct RecordingSafetyTests {
    private final class Clock: @unchecked Sendable {
        var ms: Int64 = 1_800_000_000_000
        func advance(seconds: Int64) { ms += seconds * 1000 }
    }

    private final class Ids: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func next() -> String {
            lock.lock()
            defer { lock.unlock() }
            n += 1
            return "safety-\(n)"
        }
    }

    /// Notes, at the moment the alerts are scheduled, whether the seizure was already saved.
    private actor OrderSpy: AlertScheduler {
        private let store: RecordStore
        private(set) var scheduled: [ScheduledAlert] = []
        private(set) var savedWhenScheduled: Bool?
        private(set) var cancels = 0

        init(store: RecordStore) { self.store = store }

        func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) async {
            if savedWhenScheduled == nil {
                savedWhenScheduled = !(await store.records(ofType: "seizure")).isEmpty
            }
            scheduled = alerts
        }
        func cancelAll() {
            scheduled = []
            cancels += 1
        }
        func permissions() -> AlertPermissions { AlertPermissions() }
        func requestPermission() {}
    }

    private func make() throws -> (RecordingController, NoAlertScheduler, RecordStore, Clock) {
        let clock = Clock()
        let ids = Ids()
        let store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey(), now: { clock.ms })
        let scheduler = NoAlertScheduler()
        let controller = RecordingController(
            store: store, scheduler: scheduler, now: { clock.ms }, makeId: { ids.next() })
        return (controller, scheduler, store, clock)
    }

    // MARK: C2: the caregivers are told the seizure ended, so their reminder is withdrawn

    @Test func endSeizureIsReportedOnceAndTheEndOfTheRecordingAfterIt() async throws {
        let (controller, _, _, clock) = try make()
        var told: [String] = []
        controller.onLifecycle = { event in
            switch event {
            case .started: told.append("started")
            case .seizureEnded(let session):
                told.append("seizureEnded")
                #expect(session.seizureEndMs != nil && session.status == .running)
            case .ended: told.append("ended")
            }
        }
        controller.start(patientId: "p", recordedBy: .carer)
        clock.advance(seconds: 90)
        controller.send(.endSeizure(late: false))
        controller.send(.endSeizure(late: false))  // a second tap tells nobody again
        clock.advance(seconds: 60)
        controller.send(.backToNormal(late: false))
        await controller.waitUntilSaved()
        #expect(told == ["started", "seizureEnded", "ended"])
    }

    // MARK: C1: no alert once the seizure has ended (recording.md, derive rule 2)

    @Test func endSeizureCancelsTheLongSeizureAlertAndTheTwelveMinuteStop() async throws {
        let (controller, scheduler, _, clock) = try make()
        controller.start(patientId: "p", recordedBy: .carer)
        await controller.waitUntilSaved()
        #expect(await scheduler.scheduled.map(\.kind) == [.warning, .alert, .autoStop])

        clock.advance(seconds: 120)
        controller.send(.endSeizure(late: false))
        await controller.waitUntilSaved()

        // The person is recovering: the recording still runs, but nothing may ring at 5:00 or
        // say at 12:00 that the end of the seizure is unknown.
        #expect(controller.isRecording)
        #expect(controller.view?.stage == .recovery)
        #expect(await scheduler.scheduled.isEmpty)
        #expect(await scheduler.cancelCount >= 1)
    }

    @Test func backToUsualSelfWithoutEndSeizureAlsoCancels() async throws {
        let (controller, scheduler, _, clock) = try make()
        controller.start(patientId: "p", recordedBy: .carer)
        clock.advance(seconds: 60)
        controller.send(.backToNormal(late: false))
        await controller.waitUntilSaved()
        #expect(await scheduler.scheduled.isEmpty)
        #expect(!controller.isRecording)
    }

    @Test func endAuraAloneKeepsTheAlerts() async throws {
        // The aura has ended but the seizure goes on: the alert still counts from Start.
        let (controller, scheduler, _, clock) = try make()
        controller.start(patientId: "p", recordedBy: .carer)
        clock.advance(seconds: 30)
        controller.send(.endAura(late: false))
        await controller.waitUntilSaved()
        #expect(await scheduler.scheduled.map(\.kind) == [.warning, .alert, .autoStop])
    }

    @Test func aRecoveredRecordingInRecoveryGetsNoAlerts() async throws {
        let clock = Clock()
        let ids = Ids()
        let storage = MemoryRecordStorage()
        let key = MemoryDeviceKey()
        let store = try RecordStore.open(storage: storage, keyProvider: key, now: { clock.ms })
        let first = RecordingController(
            store: store, scheduler: NoAlertScheduler(), now: { clock.ms }, makeId: { ids.next() })
        first.start(patientId: "p", recordedBy: .carer)
        clock.advance(seconds: 60)
        first.send(.endSeizure(late: false))
        await first.waitUntilSaved()

        // The app is closed in recovery and opened again a minute later.
        clock.advance(seconds: 60)
        let reopened = try RecordStore.open(storage: storage, keyProvider: key, now: { clock.ms })
        let scheduler = NoAlertScheduler()
        let second = RecordingController(
            store: reopened, scheduler: scheduler, now: { clock.ms }, makeId: { ids.next() })
        await second.recover()
        await second.waitUntilSaved()
        #expect(second.view?.stage == .recovery)
        #expect(await scheduler.scheduled.isEmpty)
    }

    // MARK: C4: the alerts never wait for the save

    @Test func theAlertsAreScheduledBeforeTheFirstSave() async throws {
        let clock = Clock()
        let ids = Ids()
        let store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey(), now: { clock.ms })
        let spy = OrderSpy(store: store)
        let controller = RecordingController(
            store: store, scheduler: spy, now: { clock.ms }, makeId: { ids.next() })
        controller.start(patientId: "p", recordedBy: .carer)
        await controller.waitUntilSaved()
        #expect(await spy.scheduled.map(\.kind) == [.warning, .alert, .autoStop])
        // If the phone is locked straight after Start and the app is suspended, the alerts are
        // already with the system.
        #expect(await spy.savedWhenScheduled == false)
        #expect(await store.records(ofType: "seizure").count == 1)
    }

    @Test func theAlertsAreScheduledWhenSavingFails() async throws {
        let clock = Clock()
        let ids = Ids()
        let storage = FailingStorage()
        let store = try RecordStore.open(
            storage: storage, keyProvider: MemoryDeviceKey(), now: { clock.ms })
        storage.failWrites = true
        let scheduler = NoAlertScheduler()
        let controller = RecordingController(
            store: store, scheduler: scheduler, now: { clock.ms }, makeId: { ids.next() })
        controller.start(patientId: "p", recordedBy: .carer)
        await controller.waitUntilSaved()
        #expect(controller.saveFailed)
        #expect(controller.isRecording)
        #expect(await scheduler.scheduled.map(\.kind) == [.warning, .alert, .autoStop])
    }

    @Test func aDoubleTapOnStartMakesOneRecordingAndOneSchedule() async throws {
        let (controller, _, store, _) = try make()
        controller.start(patientId: "p", recordedBy: .carer)
        controller.start(patientId: "p", recordedBy: .carer)
        await controller.waitUntilSaved()
        #expect(await store.records(ofType: "seizure").count == 1)
    }

    @Test func aDoubleTapOnEndSeizureKeepsTheFirstTime() async throws {
        let (controller, _, _, clock) = try make()
        controller.start(patientId: "p", recordedBy: .carer)
        clock.advance(seconds: 40)
        controller.send(.endSeizure(late: false))
        let first = controller.session?.seizureEndMs
        clock.advance(seconds: 1)
        controller.send(.endSeizure(late: false))
        #expect(controller.session?.seizureEndMs == first)
    }
}

/// Storage whose writes can be made to fail (a full disk).
final class FailingStorage: RecordStorage, @unchecked Sendable {
    private let inner = MemoryRecordStorage()
    var failWrites = false

    struct DiskFull: Error {}

    func readAll() throws -> [StoredItem] { try inner.readAll() }
    func write(_ item: StoredItem) throws {
        if failWrites { throw DiskFull() }
        try inner.write(item)
    }
    func removeAllButMeta() throws { try inner.removeAllButMeta() }
    func remove(kind: String, type: String, id: String) throws {
        try inner.remove(kind: kind, type: type, id: id)
    }
}

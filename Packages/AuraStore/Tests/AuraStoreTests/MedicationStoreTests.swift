// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// The medicine store functions (docs/spec/rules.md#changing-a-medication, #the-days-doses).
/// Fake medicines only.
struct MedicationStoreTests {
    private static let zone = TimeZone(identifier: "Europe/Oslo")!
    /// 2026-06-15 12:00 in Oslo.
    private static let noon = LocalDates.instant(day: "2026-06-15", time: "12:00", zone: zone)!

    private func makeStore(now: Int64 = noon) throws -> RecordStore {
        try RecordStore.open(
            storage: MemoryRecordStorage(),
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)), now: { now })
    }

    private func regimen(dose: Double = 500) -> Regimen {
        Regimen(
            name: "Keppra", activeIngredient: "Levetiracetam", form: "form.tablet", dose: dose,
            unit: "mg", frequency: "BD", scheduledTimes: ["08:00", "20:00"],
            scheduledDays: [0, 1, 2, 3, 4, 5, 6])
    }

    private func started(_ store: RecordStore, at: Int64) async throws -> String {
        let plan = try MedicationChanges.plan(
            before: nil, next: .init(regimen: regimen()), type: "started", effectiveAtMs: at,
            recordedAtMs: at, note: "", patientId: "p1"
        ).get()
        return try await store.apply(plan)
    }

    @Test func startingWritesTheMedicineAndItsRecord() async throws {
        let store = try makeStore()
        let id = try await started(store, at: Self.noon)
        let medicine = try #require(await store.medication(id: id))
        #expect(medicine.active)
        #expect(medicine.startedAtMs == Self.noon)
        let changes = await store.medicationChanges(patientId: "p1")
        #expect(changes.count == 1)
        #expect(changes.first?.medicationId == id)
        #expect(changes.first?.type == "started")
        #expect(changes.first?.to?.dose == 500)
    }

    /// A dose change and its change record are saved together or not at all (N19b): with the
    /// disk full, neither is written, in memory or on disk.
    @Test func aDoseChangeAndItsRecordAreSavedTogetherOrNotAtAll() async throws {
        let disk = FailingStorage()
        let key = MemoryDeviceKey(key: SymmetricKey(size: .bits256))
        let store = try RecordStore.open(storage: disk, keyProvider: key, now: { Self.noon })
        let id = try await started(store, at: Self.noon)
        let before = try #require(await store.medication(id: id))
        let plan = try MedicationChanges.plan(
            before: before, next: .init(regimen: regimen(dose: 750)), type: "changed",
            effectiveAtMs: Self.noon, recordedAtMs: Self.noon, note: "", patientId: "p1"
        ).get()
        disk.failWrites = true
        await #expect(throws: (any Error).self) { try await store.apply(plan) }
        #expect(await store.medication(id: id)?.regimen.dose == 500)
        #expect(await store.medicationChanges(patientId: "p1").count == 1)
        disk.failWrites = false
        let reopened = try RecordStore.open(storage: disk, keyProvider: key, now: { Self.noon })
        #expect(await reopened.medication(id: id)?.regimen.dose == 500)
        #expect(await reopened.medicationChanges(patientId: "p1").count == 1)
        // Once the disk has room, the same change is saved with its record.
        try await store.apply(plan)
        #expect(await store.medication(id: id)?.regimen.dose == 750)
        #expect(await store.medicationChanges(patientId: "p1").count == 2)
    }

    /// A different medicine: the old one stops and the new one starts, together or not at all.
    @Test func replacingAMedicineIsOneSave() async throws {
        let disk = FailingStorage()
        let store = try RecordStore.open(
            storage: disk, keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)),
            now: { Self.noon })
        let id = try await started(store, at: Self.noon)
        let before = try #require(await store.medication(id: id))
        let stop = try MedicationChanges.plan(
            before: before, next: .init(regimen: before.regimen), type: "stopped",
            effectiveAtMs: Self.noon, recordedAtMs: Self.noon, note: "", patientId: "p1"
        ).get()
        let start = try MedicationChanges.plan(
            before: nil, next: .init(regimen: regimen(dose: 250)), type: "started",
            effectiveAtMs: Self.noon, recordedAtMs: Self.noon, note: "", patientId: "p1"
        ).get()
        disk.failWrites = true
        await #expect(throws: (any Error).self) { try await store.apply([stop, start]) }
        #expect(await store.medications(patientId: "p1").count == 1)
        #expect(await store.medication(id: id)?.active == true)
        disk.failWrites = false
        let ids = try await store.apply([stop, start])
        #expect(ids.count == 2)
        #expect(await store.medication(id: id)?.active == false)
        #expect(await store.medicationChanges(patientId: "p1").count == 3)
    }

    @Test func aChangeKeepsWhatANewerVersionWrote() async throws {
        let store = try makeStore()
        let id = try await started(store, at: Self.noon)
        try await store.update(
            type: Medication.type, id: id, changes: ["colour": .string("blue")])
        let before = try #require(await store.medication(id: id))
        let plan = try MedicationChanges.plan(
            before: before, next: .init(regimen: regimen(dose: 750)), type: "changed",
            effectiveAtMs: Self.noon, recordedAtMs: Self.noon, note: "", patientId: "p1"
        ).get()
        try await store.apply(plan)
        let record = try #require(await store.record(type: Medication.type, id: id))
        #expect(record.fields["colour"]?.value == .string("blue"))
        #expect(await store.medication(id: id)?.regimen.dose == 750)
        // Both records carry the same time, so pick the change by its type, not its place.
        let last = try #require(await store.medicationChanges().first { $0.type == "changed" })
        #expect(last.changedFields == ["slotDose:08:00", "slotDose:20:00"])
        #expect(last.from?.dose == 500)
    }

    @Test func stoppingKeepsTheMedicineAndDeletingKeepsItsHistory() async throws {
        let store = try makeStore()
        let id = try await started(store, at: Self.noon - 86_400_000)
        let before = try #require(await store.medication(id: id))
        let stop = try MedicationChanges.plan(
            before: before, next: .init(regimen: before.regimen), type: "stopped",
            effectiveAtMs: Self.noon, recordedAtMs: Self.noon, note: "", patientId: "p1"
        ).get()
        try await store.apply(stop)
        #expect(await store.medication(id: id)?.active == false)
        #expect(await store.medication(id: id)?.stoppedAtMs == Self.noon)
        try await store.deleteMedication(id: id)
        #expect(await store.medication(id: id) == nil)
        #expect(await store.medicationChanges().count == 2)
    }

    @Test func missedDosesAreFilledInOnce() async throws {
        let store = try makeStore()
        _ = try await started(store, at: Self.noon - 2 * 86_400_000)
        let first = try await store.fillInMissedDoses(
            nowMs: Self.noon, assume: false, assumeSince: nil, zone: Self.zone)
        // Today only: the 08:00 dose (more than 90 minutes old); 20:00 has not come.
        #expect(first == 1)
        let again = try await store.fillInMissedDoses(
            nowMs: Self.noon, assume: false, assumeSince: nil, zone: Self.zone)
        #expect(again == 0)
        let logs = await store.doseLogs(patientId: "p1")
        #expect(logs.map(\.status) == ["missed"])
        #expect(logs.first?.doseSnapshot == 500)
        #expect(logs.first?.patientId == "p1")
    }

    @Test func assumedDosesGoBackToTheDayItWasTurnedOn() async throws {
        let store = try makeStore()
        _ = try await started(store, at: Self.noon - 5 * 86_400_000)
        let written = try await store.fillInMissedDoses(
            nowMs: Self.noon, assume: true, assumeSince: "2026-06-14", zone: Self.zone)
        // 14 June: 08:00 and 20:00; 15 June: 08:00.
        #expect(written == 3)
        #expect(Set(await store.doseLogs().map(\.status)) == ["assumed"])
    }

    @Test func anEditedDoseIsMarked() async throws {
        let store = try makeStore()
        let id = try await started(store, at: Self.noon - 86_400_000)
        try await store.logDoses([
            DoseLog(
                patientId: "p1", medicationId: id, scheduledTime: "08:00",
                takenAtMs: Self.noon - 3 * 3_600_000, doseSnapshot: 500, unitSnapshot: "mg")
        ])
        let log = try #require(await store.doseLogs().first)
        #expect(await store.editedDoseLogIds().isEmpty)
        try await store.editDose(
            id: log.id, status: "late", takenAtMs: Self.noon - 3_600_000, note: "After breakfast")
        #expect(await store.editedDoseLogIds() == [log.id])
        #expect(await store.doseLogs().first?.status == "late")
    }

    @Test func aMedicineThisVersionCannotReadIsCounted() async throws {
        let store = try makeStore()
        try await store.create(type: Medication.type, values: ["patientId": .string("p1")])
        #expect(await store.medications().isEmpty)
        #expect(await store.medicineRecordsNotShown() == 1)
    }
}

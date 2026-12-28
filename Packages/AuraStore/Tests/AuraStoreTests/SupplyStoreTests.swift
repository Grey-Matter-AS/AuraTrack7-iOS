// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// The medication supply's entries (docs/spec/rules.md#medication-supply). Fake boxes only.
struct SupplyStoreTests {
    private func makeStore() throws -> RecordStore {
        try RecordStore.open(
            storage: MemoryRecordStorage(),
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)), now: { 1_000 })
    }

    private func box(_ count: Double, at: Int64 = 1_000) -> MedicationSupply {
        MedicationSupply(
            patientId: "p1", medicationId: "m1", kind: "box", atMs: at, count: count,
            strength: 500, strengthUnit: "mg", piece: "tablet")
    }

    @Test func entriesAreWrittenAndReadBack() async throws {
        let store = try makeStore()
        try await store.addSupply(box(100))
        try await store.addSupply(box(50, at: 2_000))
        let entries = await store.supplyEntries(patientId: "p1")
        #expect(entries.map(\.count) == [100, 50])
        #expect(entries.allSatisfy { $0.strength == 500 && $0.piece == "tablet" })
        #expect(await store.supplyEntries(patientId: "p2").isEmpty)
    }

    @Test func anEntryCanBeChangedForAMistake() async throws {
        let store = try makeStore()
        let id = try await store.addSupply(box(100))
        var entry = try #require(await store.supplyEntries().first)
        #expect(entry.id == id)
        entry.count = 80
        try await store.editSupply(entry)
        #expect(await store.supplyEntries().first?.count == 80)
        // The change is in the change log, like any record.
        let updates = await store.changeLogEntries().filter {
            $0.recordType == MedicationSupply.type && $0.kind == .update
        }
        #expect(updates.count == 1)
    }

    @Test func aDeletedEntryIsGoneAndLeavesATombstone() async throws {
        let store = try makeStore()
        let id = try await store.addSupply(box(100))
        try await store.deleteSupply(id: id)
        #expect(await store.supplyEntries().isEmpty)
        #expect(await store.record(type: MedicationSupply.type, id: id)?.isDeleted == true)
    }

    @Test func anEntryThisVersionCannotReadIsKeptAndCounted() async throws {
        let store = try makeStore()
        try await store.create(
            type: MedicationSupply.type, values: ["medicationId": .string("m1")])
        #expect(await store.supplyEntries().isEmpty)
        #expect(await store.supplyEntriesNotShown() == 1)
        #expect(await store.medicineRecordsNotShown() == 1)
    }

    @Test func theSupplyIsAKnownTypeAndGoesWithItsPerson() {
        #expect(KnownRecordTypes.all.contains(MedicationSupply.type))
        #expect(RecordStore.personOwnedTypes.contains(MedicationSupply.type))
    }
}

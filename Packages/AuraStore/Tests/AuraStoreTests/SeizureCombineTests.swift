// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import Testing

@testable import AuraStore

/// Combine (D-35, Recorded Twice, story 5): nothing automatic, nothing lost. Fake data only.
struct SeizureCombineTests {
    private func store() throws -> RecordStore {
        try RecordStore.open(storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey())
    }

    private func seizure(
        _ store: RecordStore, person: String = "p1", startMs: Int64, endMs: Int64,
        heartRate: Bool = false, notes: String = "", quick: [String] = [],
        status: String = "recorded"
    ) async throws -> String {
        let id = UUID().uuidString.lowercased()
        func mark(_ at: Int64) -> AuraJSON {
            .object(["at": .int(Int(at)), "source": .string("timed")])
        }
        var values: [String: AuraJSON] = [
            "patientId": .string(person), "status": .string(status), "cancelled": .bool(false),
            "phases": .object([
                "start": mark(startMs), "auraEnd": .null, "seizureEnd": mark(endMs),
                "recoveryEnd": .null,
            ]),
            "notes": .string(notes),
            "quickNotes": .array(quick.map { .object(["id": .string($0), "label": .string($0)]) }),
            "heartRate": heartRate
                ? .object(["source": .string("watch"), "samples": .array([])]) : .null,
        ]
        values["isManualEntry"] = .bool(false)
        try await store.create(type: SeizureRecord.type, id: id, values: values)
        return id
    }

    @Test func combiningKeepsTheEarliestStartTheWatchsHeartRateAndBothNotes() async throws {
        let store = try store()
        // Dad's iPhone started first; Sam's watch a few seconds later, with heart rate.
        let phone = try await seizure(
            store, startMs: 1_000_000, endMs: 1_090_000, notes: "Fell in the kitchen",
            quick: ["a"])
        let watch = try await seizure(
            store, startMs: 1_005_000, endMs: 1_092_000, heartRate: true, notes: "On the sofa",
            quick: ["b"])
        let plan = try #require(await store.combinePlan(phone, watch))
        #expect(plan.keptId == watch)
        #expect(plan.takesEarlierStart)
        let kept = try await store.combineSeizures(phone, watch)
        #expect(kept == watch)
        let record = try #require(await store.record(type: SeizureRecord.type, id: watch))
        #expect(SeizureRecordMapper.phases(of: record)?.startMs == 1_000_000)
        #expect(record.fields["heartRate"]?.value != .null)
        #expect(record.fields["notes"]?.value == .string("Fell in the kitchen\n\nOn the sofa"))
        if case .array(let items)? = record.fields["quickNotes"]?.value {
            #expect(items.count == 2)
        } else {
            Issue.record("quick notes")
        }
        // The other stays as a tombstone that says where it went; its fields are kept.
        let gone = try #require(await store.record(type: SeizureRecord.type, id: phone))
        #expect(gone.isDeleted)
        #expect(gone.fields["combinedInto"]?.value == .string(watch))
        #expect(gone.fields["notes"]?.value == .string("Fell in the kitchen"))
    }

    @Test func withoutHeartRateTheEarliestStartIsKept() async throws {
        let store = try store()
        let later = try await seizure(store, startMs: 2_000_000, endMs: 2_060_000)
        let earlier = try await seizure(store, startMs: 1_990_000, endMs: 2_050_000)
        #expect(await store.combinePlan(later, earlier)?.keptId == earlier)
        #expect(await store.combinePlan(later, earlier)?.takesEarlierStart == false)
    }

    @Test func differentPeopleARunningRecordingOrTheSameRecordAreNeverCombined() async throws {
        let store = try store()
        let sam = try await seizure(store, startMs: 1_000_000, endMs: 1_060_000)
        let mia = try await seizure(store, person: "p2", startMs: 1_000_000, endMs: 1_060_000)
        let running = try await seizure(
            store, startMs: 1_010_000, endMs: 1_070_000, status: "in_progress")
        #expect(await store.combinePlan(sam, mia) == nil)
        #expect(await store.combinePlan(sam, running) == nil)
        #expect(await store.combinePlan(sam, sam) == nil)
        await #expect(throws: StoreError.self) { try await store.combineSeizures(sam, mia) }
        #expect(await store.record(type: SeizureRecord.type, id: mia)?.isDeleted == false)
    }
}

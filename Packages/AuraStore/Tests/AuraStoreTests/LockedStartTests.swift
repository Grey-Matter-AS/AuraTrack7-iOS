// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// The locked-start drop box, with fake data only (docs/decisions/locked-start.md, parts D and E).
private struct Rig {
    let shared: URL
    let privateFolder: URL
    let key = SymmetricKey(size: .bits256)
    let store: RecordStore
    let vault: LockedStartVault
    let poster: LockedStartPoster

    init(now: @escaping @Sendable () -> Int64 = { 1_800_000_000_000 }) throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-locked-\(UUID().uuidString)")
        shared = base.appendingPathComponent("shared")
        privateFolder = base.appendingPathComponent("private")
        let provider = MemoryDeviceKey(key: key)
        store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: provider, now: now)
        vault = LockedStartVault(
            sharedFolder: shared, privateFolder: privateFolder, keyProvider: provider)
        poster = LockedStartPoster(folder: shared, now: now)
    }

    var entryNames: [String] {
        (try? FileManager.default.contentsOfDirectory(
            atPath: shared.appendingPathComponent("entries").path)) ?? []
    }
    var quarantineNames: [String] {
        (try? FileManager.default.contentsOfDirectory(
            atPath: shared.appendingPathComponent("quarantine").path)) ?? []
    }
}

struct LockedStartTests {
    @Test func unavailableUntilTheAppHasPublishedTheKey() throws {
        let rig = try Rig()
        #expect(!rig.poster.isAvailable)
        #expect(throws: LockedStartError.unavailable) { try rig.poster.start() }
    }

    @Test func switchedOffMeansNoLockedStart() throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: false, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        #expect(throws: LockedStartError.unavailable) { try rig.poster.start() }
        #expect(rig.entryNames.isEmpty)
    }

    @Test func aLockedStartIsMergedAsANormalSeizureFlaggedLocked() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 7, recordedBy: .carer)
        let result = try rig.poster.start()
        #expect(result.alertMinutes == 7)
        #expect(!result.alreadyRunning)
        #expect(rig.entryNames.count == 1)

        let report = try await rig.vault.merge(into: rig.store)
        #expect(report.recordings == 1 && report.quarantined == 0)
        let record = try #require(
            await rig.store.record(type: "seizure", id: result.recordingId))
        #expect(record.fields["recordedWhileLocked"]?.value == .bool(true))
        #expect(record.fields["status"]?.value.stringValue == "in_progress")
        #expect(record.fields["patientId"]?.value.stringValue == "p1")
        #expect(rig.entryNames.isEmpty, "entries go only after the store confirmed the write")
    }

    @Test func nothingInTheDropBoxIsReadableWithoutThePrivateKey() throws {
        let rig = try Rig()
        try rig.vault.publish(
            enabled: true, patientId: "p-secret", alertMinutes: 5, recordedBy: .carer)
        try rig.poster.start()
        let name = try #require(rig.entryNames.first)
        let text = try String(
            contentsOf: rig.shared.appendingPathComponent("entries").appendingPathComponent(name),
            encoding: .utf8)
        #expect(!text.contains("p-secret"))
        #expect(!text.contains("start"))
    }

    @Test func aSecondStartWhileOneIsRunningDoesNotMakeAnotherRecording() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let first = try rig.poster.start()
        let second = try rig.poster.start()
        #expect(second.alreadyRunning && second.recordingId == first.recordingId)
        #expect(rig.entryNames.count == 1)
    }

    @Test func mergingTwiceDoesNotDoubleAnything() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        try rig.poster.start()
        _ = try await rig.vault.merge(into: rig.store)
        let again = try await rig.vault.merge(into: rig.store)
        #expect(again == LockedStartMergeReport())
        #expect(await rig.store.records(ofType: "seizure").count == 1)
    }

    @Test func aTamperedEntryIsKeptApartAndReportedNeverDropped() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        try rig.poster.start()
        let name = try #require(rig.entryNames.first)
        let url = rig.shared.appendingPathComponent("entries").appendingPathComponent(name)
        let row = try JSONDecoder().decode(DropBoxRow.self, from: Data(contentsOf: url))
        let text = try String(contentsOf: url, encoding: .utf8)
        let changed = String(row.ct.dropFirst(4).reversed().reversed())
        try text.replacingOccurrences(of: row.ct, with: "AAAA" + changed)
            .write(to: url, atomically: true, encoding: .utf8)

        let report = try await rig.vault.merge(into: rig.store)
        #expect(report.quarantined == 1 && report.recordings == 0)
        #expect(rig.quarantineNames == [name])
        #expect(await rig.store.records(ofType: "seizure").isEmpty)
    }

    @Test func anEntryUnderAnotherNameDoesNotOpen() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        try rig.poster.start()
        let name = try #require(rig.entryNames.first)
        let entries = rig.shared.appendingPathComponent("entries")
        try FileManager.default.moveItem(
            at: entries.appendingPathComponent(name),
            to: entries.appendingPathComponent("other.json"))
        let report = try await rig.vault.merge(into: rig.store)
        #expect(report.quarantined == 1)
    }

    @Test func theKeyPairIsMadeOnceAndSurvivesRestarts() throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let first = rig.poster.config()?.publicKey
        try rig.vault.publish(enabled: true, patientId: "p2", alertMinutes: 5, recordedBy: .carer)
        #expect(first != nil && rig.poster.config()?.publicKey == first)
        #expect(rig.poster.config()?.patientId == "p2")
    }

    @Test func aKeyThatDoesNotOpenIsNeverReplacedSilently() throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let wrong = LockedStartVault(
            sharedFolder: rig.shared, privateFolder: rig.privateFolder,
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)))
        #expect(throws: (any Error).self) {
            try wrong.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        }
    }

    @Test func aRecordingContinuedInTheAppKeepsTheLockedStartEvents() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let result = try rig.poster.start()
        _ = try await rig.vault.merge(into: rig.store)
        let record = try #require(await rig.store.record(type: "seizure", id: result.recordingId))
        #expect(SeizureRecordMapper.events(of: record).count == 1)
    }
}

struct LockedStartRecoveryTests {
    @Test @MainActor func aLockedRecordingStillRunningCarriesOnWithoutTheQuestion() async throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let result = try rig.poster.start()
        _ = try await rig.vault.merge(into: rig.store)
        let controller = RecordingController(store: rig.store, now: { result.startMs + 60_000 })
        await controller.recover()
        #expect(controller.session?.seizureId == result.recordingId)
        #expect(controller.isRecording)
        #expect(!controller.needsRecoveryAnswer)
    }
}

struct LockedStartTapTests {
    @Test func tapsFromTheLockScreenBuildTheWholeSeizureAtMerge() async throws {
        let clock = LockedClock(1_800_000_000_000)
        let rig = try Rig(now: { clock.value })
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let result = try rig.poster.start()
        clock.value += 20_000
        try rig.poster.tap(.endAura(late: false))
        clock.value += 60_000
        try rig.poster.tap(.endSeizure(late: false))
        clock.value += 90_000
        try rig.poster.tap(.backToNormal(late: false))

        let report = try await rig.vault.merge(into: rig.store)
        #expect(report.recordings == 1 && report.events == 4)
        let record = try #require(await rig.store.record(type: "seizure", id: result.recordingId))
        let phases = try #require(SeizureRecordMapper.phases(of: record))
        #expect(phases.auraEndMs == result.startMs + 20_000)
        #expect(phases.seizureEndMs == result.startMs + 80_000)
        #expect(phases.recoveryEndMs == result.startMs + 170_000)
        #expect(record.fields["status"]?.value.stringValue == "recorded")
        #expect(record.fields["recordedWhileLocked"]?.value == .bool(true))
    }

    @Test func aTapWithNoRecordingRunningIsRefused() throws {
        let rig = try Rig()
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        #expect(throws: LockedStartError.noRecording) {
            try rig.poster.tap(.endSeizure(late: false))
        }
        #expect(rig.entryNames.isEmpty)
    }

    @Test func tapsMergedInTwoRoundsDoNotDoubleOrLoseAnything() async throws {
        let clock = LockedClock(1_800_000_000_000)
        let rig = try Rig(now: { clock.value })
        try rig.vault.publish(enabled: true, patientId: "p1", alertMinutes: 5, recordedBy: .carer)
        let result = try rig.poster.start()
        _ = try await rig.vault.merge(into: rig.store)
        clock.value += 30_000
        try rig.poster.tap(.endSeizure(late: false))
        _ = try await rig.vault.merge(into: rig.store)
        let record = try #require(await rig.store.record(type: "seizure", id: result.recordingId))
        #expect(SeizureRecordMapper.events(of: record).count == 2)
        #expect(await rig.store.records(ofType: "seizure").count == 1)
    }
}

private final class LockedClock: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Int64
    init(_ start: Int64) { stored = start }
    var value: Int64 {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}

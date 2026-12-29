// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraRules
import Foundation
import Testing

@testable import AuraStore

/// N13: a seizure's video is linked by name only, deleted with its seizure, and never in a backup
/// (docs/spec/recording.md#video). Fake data only.
struct VideoStoreTests {
    private func temporaryFolder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "aura-video-\(UUID().uuidString)", isDirectory: true)
    }

    private func store() throws -> RecordStore {
        try RecordStore.open(storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey())
    }

    private func seizure(_ store: RecordStore) async throws -> String {
        let start: Int64 = 1_800_000_000_000
        let made = try await store.create(
            type: SeizureRecord.type,
            values: SeizureRecordMapper.manualFields(
                patientId: "p1", timeZone: "UTC", startMs: start,
                phases: SeizurePhases(startMs: start, seizureEndMs: start + 60_000)))
        return made.id
    }

    /// A fake video file with a marker that must never show up in a backup.
    private func fakeVideo(marker: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "fake-\(UUID().uuidString).mov")
        try Data("FAKE-VIDEO-\(marker)".utf8).write(to: url)
        return url
    }

    @Test func aVideoIsLinkedByNameAndKeptOutOfDeviceBackups() async throws {
        let store = try store()
        let videos = try VideoFiles(folder: temporaryFolder())
        let id = try await seizure(store)
        let name = VideoRules.fileName(seizureId: id, startMs: 5)
        let stored = try videos.take(try fakeVideo(marker: "one"), as: name)
        let video = SeizureVideo(
            fileName: name, deviceId: await store.deviceId, startMs: 5, durationSec: 10)
        try await store.setVideo(video, seizureId: id)

        #expect(await store.seizure(id: id)?.video == video)
        #expect(videos.exists(name))
        let values = try stored.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
        let folderValues = try videos.folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(folderValues.isExcludedFromBackup == true)
        let device = await store.deviceId
        #expect(
            VideoRules.place(video, thisDevice: device, fileExists: videos.exists(name)) == .here)
    }

    @Test func deletingTheSeizureDeletesItsVideo() async throws {
        let store = try store()
        let videos = try VideoFiles(folder: temporaryFolder())
        let id = try await seizure(store)
        let name = VideoRules.fileName(seizureId: id, startMs: 5)
        _ = try videos.take(try fakeVideo(marker: "two"), as: name)
        try await store.setVideo(
            SeizureVideo(
                fileName: name, deviceId: await store.deviceId, startMs: 5, durationSec: 1),
            seizureId: id)

        try await store.deleteSeizure(id, videos: videos)
        #expect(await store.seizure(id: id) == nil)
        #expect(!videos.exists(name))
        #expect(videos.fileNames().isEmpty)
    }

    @Test func deletingTheVideoKeepsTheSeizure() async throws {
        let store = try store()
        let videos = try VideoFiles(folder: temporaryFolder())
        let id = try await seizure(store)
        let name = VideoRules.fileName(seizureId: id, startMs: 9)
        _ = try videos.take(try fakeVideo(marker: "three"), as: name)
        try await store.setVideo(
            SeizureVideo(
                fileName: name, deviceId: await store.deviceId, startMs: 9, durationSec: 1),
            seizureId: id)

        try await store.deleteVideo(seizureId: id, videos: videos)
        let after = try #require(await store.seizure(id: id))
        #expect(after.video == nil)
        #expect(!videos.exists(name))
    }

    @Test func anotherDevicesVideoIsNeverDeletedHere() async throws {
        let store = try store()
        let videos = try VideoFiles(folder: temporaryFolder())
        let id = try await seizure(store)
        let name = "seizure-x-1.mov"
        // A file of the same name here belongs to this device's own folder, not the other device.
        _ = try videos.take(try fakeVideo(marker: "four"), as: name)
        try await store.setVideo(
            SeizureVideo(fileName: name, deviceId: "another-device", startMs: 1, durationSec: 1),
            seizureId: id)
        try await store.deleteSeizure(id, videos: videos)
        #expect(videos.exists(name))
    }

    @Test func aVideoIsNeverInTheBackup() async throws {
        let store = try store()
        let videos = try VideoFiles(folder: temporaryFolder())
        let id = try await seizure(store)
        let name = VideoRules.fileName(seizureId: id, startMs: 5)
        _ = try videos.take(try fakeVideo(marker: "MARKER-5150"), as: name)
        let video = SeizureVideo(
            fileName: name, deviceId: await store.deviceId, startMs: 5, durationSec: 3)
        try await store.setVideo(video, seizureId: id)

        let file = try await BackupService.export(
            from: store, passphrase: "fake passphrase", catalogueVersion: 2)
        let text = try BackupCrypto.open(file, passphrase: "fake passphrase")
        #expect(!text.contains("MARKER-5150"))
        #expect(!text.contains("FAKE-VIDEO"))
        // The link itself is a record field and is backed up like any other.
        #expect(text.contains(name))
    }

    @Test func unsafeNamesAreRefused() throws {
        let videos = try VideoFiles(folder: temporaryFolder())
        #expect(videos.url("../store/x.mov") == nil)
        #expect(throws: VideoError.badFileName) {
            _ = try videos.take(URL(fileURLWithPath: "/dev/null"), as: "../x.mov")
        }
    }
}

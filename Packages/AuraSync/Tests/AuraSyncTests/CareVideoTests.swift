// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import CryptoKit
import Foundation
import Testing

@testable import AuraSync

/// N16c: videos go to the devices that hold their patient (care-circle.md rule 3; sharing.md rule
/// 21), resumable and checked by hash; a caregiver's copy goes once it is unlinked and home has it.
/// Fake bytes.
struct CareVideoTests {
    typealias Sync = CareSyncTests

    /// Videos in memory: complete files and unfinished transfers.
    final class MemoryVideos: SyncVideoStore, @unchecked Sendable {
        private let lock = NSLock()
        var files: [String: Data] = [:]
        var parts: [String: Data] = [:]

        func names() -> [String] { lock.withLock { files.keys.sorted() } }

        func fingerprint(_ name: String) -> (hash: String, size: Int)? {
            lock.withLock { files[name].map { (Data(SHA256.hash(data: $0)).hex, $0.count) } }
        }

        func read(_ name: String, offset: Int, count: Int) -> Data? {
            lock.withLock {
                guard let data = files[name], offset < data.count else { return nil }
                return data.subdata(in: offset..<min(data.count, offset + count))
            }
        }

        func received(_ name: String, hash: String) -> Int {
            lock.withLock { parts["\(hash)/\(name)"]?.count ?? 0 }
        }

        func append(_ name: String, hash: String, _ data: Data) throws {
            lock.withLock { parts["\(hash)/\(name)", default: Data()].append(data) }
        }

        func finish(_ name: String, hash: String) throws -> Bool {
            lock.withLock {
                guard let data = parts.removeValue(forKey: "\(hash)/\(name)"),
                    Data(SHA256.hash(data: data)).hex == hash
                else { return false }
                files[name] = data
                return true
            }
        }

        func remove(_ name: String) throws { _ = lock.withLock { files.removeValue(forKey: name) } }
    }

    static let film = Data((0..<(600 * 1024)).map { UInt8($0 % 251) })

    /// A seizure of p1 filmed on `device`, its file in that device's videos.
    static func filmed(on device: CircleMembershipTests.Device, videos: MemoryVideos) async throws
        -> String
    {
        let id = try await Sync.addSeizure(device)
        let video = SeizureVideo(
            fileName: "film-\(id.prefix(8)).mov", deviceId: device.careCircle.deviceId,
            startMs: Sync.now, durationSec: 30)
        try await device.store.update(type: "seizure", id: id, changes: ["video": video.json])
        videos.files[video.fileName] = film
        return video.fileName
    }

    static func setUp(_ names: [String]) async throws -> (
        [CircleMembershipTests.Device], [MemoryVideos]
    ) {
        let devices = try await Sync.circle(names)
        var stores: [MemoryVideos] = []
        for device in devices {
            let store = MemoryVideos()
            await device.careCircle.useVideos(store)
            stores.append(store)
        }
        return (devices, stores)
    }

    @Test func aLinkedCaregiversFilmGoesHomeAndStays() async throws {
        let (devices, videos) = try await Self.setUp(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, dad)
        let name = try await Self.filmed(on: dad, videos: videos[1])
        try await CircleMembershipTests.meetFully(dad, mum)
        #expect(videos[0].files[name] == Self.film)
        #expect(videos[1].files[name] == Self.film)
    }

    @Test func afterSteppingDownTheFilmGoesHomeThenLeaves() async throws {
        let (devices, videos) = try await Self.setUp(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, dad)
        let name = try await Self.filmed(on: dad, videos: videos[1])
        try await dad.careCircle.unlink(Sync.person(dad), from: "p1")
        try await CircleMembershipTests.meetFully(dad, mum)
        try await CircleMembershipTests.meetFully(dad, mum)
        #expect(videos[0].files[name] == Self.film)
        #expect(videos[1].files[name] == nil)
    }

    @Test func anUnlinkedDeviceGetsNoVideos() async throws {
        let (devices, videos) = try await Self.setUp(["mum", "dad", "gran"])
        let (mum, dad, gran) = (devices[0], devices[1], devices[2])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        let name = try await Self.filmed(on: mum, videos: videos[0])
        try await CircleMembershipTests.meetFully(mum, dad)
        try await CircleMembershipTests.meetFully(mum, gran)
        #expect(videos[1].files[name] == Self.film)
        #expect(videos[2].files[name] == nil)
    }

    @Test func anInterruptedTransferResumesWhereItStopped() async throws {
        let (devices, videos) = try await Self.setUp(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        let name = try await Self.filmed(on: mum, videos: videos[0])
        let hash = Data(SHA256.hash(data: Self.film)).hex
        // The first 300 KB arrived before the connection broke.
        try videos[1].append(name, hash: hash, Self.film.prefix(300 * 1024))
        try await CircleMembershipTests.meetFully(mum, dad)
        #expect(videos[1].files[name] == Self.film)
    }

    @Test func aDamagedTransferIsNotKept() async throws {
        let videos = MemoryVideos()
        let hash = Data(SHA256.hash(data: Self.film)).hex
        try videos.append("a.mov", hash: hash, Data(repeating: 0, count: Self.film.count))
        #expect(try videos.finish("a.mov", hash: hash) == false)
        #expect(videos.files.isEmpty)
    }
}

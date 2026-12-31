// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import CryptoKit
import Foundation

// Videos home (D-32, docs/spec/sharing.md rule 21; N16b S6; D-33): a video belongs to its seizure's
// person. It goes to the devices that hold that person (care-circle.md rule 3), as a
// resumable file transfer beside the session (sealed like every session frame), checked by its
// SHA-256. A watch never films. Videos are never in a backup (unchanged).

/// Where a device keeps its videos, as the session needs it.
public protocol SyncVideoStore: Sendable {
    /// Names of the complete videos held here.
    func names() -> [String]
    /// SHA-256 (hex) and size of a complete video, or nil when it isn't here.
    func fingerprint(_ name: String) -> (hash: String, size: Int)?
    func read(_ name: String, offset: Int, count: Int) -> Data?
    /// Bytes of `name` with this hash received so far (a transfer resumes there).
    func received(_ name: String, hash: String) -> Int
    func append(_ name: String, hash: String, _ data: Data) throws
    /// Checks the received bytes against the hash; when they match, the video is put in place.
    func finish(_ name: String, hash: String) throws -> Bool
    func remove(_ name: String) throws
}

/// The app's video folder (`VideoFiles`) with a sibling folder for unfinished transfers.
public final class FileVideoStore: SyncVideoStore, @unchecked Sendable {
    let files: VideoFiles
    let incoming: URL
    private let lock = NSLock()
    /// Hashes of complete files by name and size, so a video is not hashed at every meeting.
    private var cache: [String: (size: Int, hash: String)] = [:]

    public init(files: VideoFiles) throws {
        self.files = files
        incoming = files.folder.deletingLastPathComponent()
            .appendingPathComponent("video-incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: incoming, withIntermediateDirectories: true)
        var url = incoming
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    public func names() -> [String] { files.fileNames().filter(VideoRules.isSafeFileName) }

    public func fingerprint(_ name: String) -> (hash: String, size: Int)? {
        guard let url = files.url(name),
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size]
                as? Int
        else { return nil }
        lock.lock()
        let cached = cache[name]
        lock.unlock()
        if let cached, cached.size == size { return (cached.hash, size) }
        guard let hash = Self.hash(of: url) else { return nil }
        lock.lock()
        cache[name] = (size, hash)
        lock.unlock()
        return (hash, size)
    }

    static func hash(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return Data(hasher.finalize()).hex
    }

    public func read(_ name: String, offset: Int, count: Int) -> Data? {
        guard let url = files.url(name), let handle = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? handle.close() }
        try? handle.seek(toOffset: UInt64(offset))
        return try? handle.read(upToCount: count)
    }

    private func partURL(_ name: String, _ hash: String) -> URL? {
        guard VideoRules.isSafeFileName(name), hash.allSatisfy(\.isHexDigit) else { return nil }
        return incoming.appendingPathComponent("\(hash.prefix(16))-\(name)")
    }

    public func received(_ name: String, hash: String) -> Int {
        guard let url = partURL(name, hash) else { return 0 }
        return (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int ?? 0
    }

    public func append(_ name: String, hash: String, _ data: Data) throws {
        guard let url = partURL(name, hash) else { throw VideoError.badFileName }
        if !FileManager.default.fileExists(atPath: url.path) {
            #if os(iOS)
                FileManager.default.createFile(
                    atPath: url.path, contents: nil,
                    attributes: [.protectionKey: FileProtectionType.complete])
            #else
                FileManager.default.createFile(atPath: url.path, contents: nil)
            #endif
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    public func finish(_ name: String, hash: String) throws -> Bool {
        guard let url = partURL(name, hash) else { throw VideoError.badFileName }
        guard Self.hash(of: url) == hash else {
            // Damaged on the way: start again next time.
            try? FileManager.default.removeItem(at: url)
            return false
        }
        _ = try files.take(url, as: name)
        return true
    }

    public func remove(_ name: String) throws { try files.delete(name) }
}

extension SharingPolicy {
    /// Whether a device may hold a seizure's video: the devices that hold its patient
    /// (care-circle.md rule 3).
    public func mayHoldVideo(of seizure: VersionedRecord, device deviceId: String) -> Bool {
        guard SeizureVideo(json: seizure.fields["video"]?.value) != nil else { return false }
        return mayHold(seizure, device: deviceId)
    }
}

/// The video part of a session (rule 21).
enum SessionVideos {
    static let chunk = 256 * 1024

    struct Offer {
        var name: String
        var hash: String
        var size: Int
    }

    static func parse(_ line: String) -> Offer? {
        let parts = line.split(separator: ":").map(String.init)
        guard parts.count == 3, let size = Int(parts[2]) else { return nil }
        return Offer(name: parts[0], hash: parts[1], size: size)
    }

    /// The seizures that name a video, by file name.
    static func seizuresByVideo(_ records: [VersionedRecord]) -> [String: VersionedRecord] {
        var result: [String: VersionedRecord] = [:]
        for record in records where record.type == "seizure" && !record.isDeleted {
            if let video = SeizureVideo(json: record.fields["video"]?.value) {
                result[video.fileName] = record
            }
        }
        return result
    }
}

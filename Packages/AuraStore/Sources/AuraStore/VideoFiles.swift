// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

public enum VideoError: Error, Sendable, Equatable {
    case badFileName
    case notFound
    case seizureNotFound
}

/// The seizure videos on this device (docs/spec/recording.md#video): one folder, every file
/// protected while the device is locked (complete protection) and left out of device backups and
/// iCloud. Our own `.atbak` backup holds records only, so a video is never in it. A file is only
/// ever reached by a name `VideoRules.isSafeFileName` accepts.
public final class VideoFiles: Sendable {
    public let folder: URL

    public init(folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.keepOutOfBackups(folder)
    }

    /// The file for a name, or `nil` for a name that is not safe.
    public func url(_ fileName: String) -> URL? {
        VideoRules.isSafeFileName(fileName) ? folder.appendingPathComponent(fileName) : nil
    }

    public func exists(_ fileName: String) -> Bool {
        url(fileName).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// Moves (or copies, with `copy`) a finished video into the folder under `fileName`, then
    /// protects it. An existing file of that name is replaced.
    public func take(_ source: URL, as fileName: String, copy: Bool = false) throws -> URL {
        guard let target = url(fileName) else { throw VideoError.badFileName }
        let manager = FileManager.default
        if manager.fileExists(atPath: target.path) { try manager.removeItem(at: target) }
        if copy {
            try manager.copyItem(at: source, to: target)
        } else {
            try manager.moveItem(at: source, to: target)
        }
        #if os(iOS) || os(watchOS)
            try manager.setAttributes(
                [.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
        #endif
        try Self.keepOutOfBackups(target)
        return target
    }

    /// Removes a video. A name that is not there is not an error (it may be gone already).
    public func delete(_ fileName: String) throws {
        guard let target = url(fileName) else { throw VideoError.badFileName }
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
    }

    /// Every file in the folder, for clearing all data.
    public func deleteAll() throws {
        let manager = FileManager.default
        for name in try manager.contentsOfDirectory(atPath: folder.path) {
            try manager.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    public func fileNames() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    private static func keepOutOfBackups(_ url: URL) throws {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
}

extension RecordStore {
    /// Links a video to a seizure (or unlinks it with `nil`). The record keeps only the name, the
    /// device, when filming began and the length.
    public func setVideo(_ video: SeizureVideo?, seizureId: String) throws {
        guard record(type: SeizureRecord.type, id: seizureId)?.isDeleted == false else {
            throw VideoError.seizureNotFound
        }
        try update(
            type: SeizureRecord.type, id: seizureId, changes: ["video": video?.json ?? .null])
    }

    /// Deletes a seizure and, when its video is on this device, the video file too. The record
    /// becomes a tombstone first, so a file that cannot be removed never leaves a live record
    /// pointing nowhere.
    public func deleteSeizure(_ id: String, videos: VideoFiles?) throws {
        let video = seizure(id: id)?.video
        try delete(type: SeizureRecord.type, id: id)
        if let video, video.deviceId == deviceId { try videos?.delete(video.fileName) }
    }

    /// Removes a seizure's video: the file on this device, then the link.
    public func deleteVideo(seizureId: String, videos: VideoFiles) throws {
        guard let video = seizure(id: seizureId)?.video else { return }
        if video.deviceId == deviceId { try videos.delete(video.fileName) }
        try setVideo(nil, seizureId: seizureId)
    }
}

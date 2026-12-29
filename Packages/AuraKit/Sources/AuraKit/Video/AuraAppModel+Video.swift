// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation

    /// The videos folder of this device (N13): Application Support, complete file protection, out
    /// of device backups. Previews and tests use a temporary folder so they never touch the
    /// person's videos.
    enum AuraVideoStore {
        static func liveFolder() -> URL? {
            try? FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
                create: true
            ).appendingPathComponent("AuraTrack7/Videos", isDirectory: true)
        }

        static func previewFolder() -> URL {
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "AuraTrack7-preview-videos-\(UUID().uuidString)", isDirectory: true)
        }

        /// The seizure id in a name this app gave (`seizure-<id>-<startMs>.mov`), else nil.
        static func seizureId(inFileName name: String) -> String? {
            guard name.hasPrefix("seizure-"), let dot = name.lastIndex(of: "."),
                let dash = name[..<dot].lastIndex(of: "-")
            else { return nil }
            let id = name[name.index(name.startIndex, offsetBy: 8)..<dash]
            return id.isEmpty ? nil : String(id)
        }
    }

    extension AuraAppModel {
        /// Where a seizure's video is, seen from this device (docs/spec/recording.md#video).
        func videoPlace(_ seizure: SeizureRecord) async -> VideoRules.Place {
            guard let store = recordStore else { return .none }
            let exists = seizure.video.map { videoFiles?.exists($0.fileName) ?? false } ?? false
            let device = await store.deviceId
            return VideoRules.place(seizure.video, thisDevice: device, fileExists: exists)
        }

        func videoURL(_ video: SeizureVideo) -> URL? {
            guard let url = videoFiles?.url(video.fileName),
                FileManager.default.fileExists(atPath: url.path)
            else { return nil }
            return url
        }

        /// Keeps a finished video with its seizure: the file goes into the protected folder,
        /// then the record names it. A seizure that already has a video keeps it: the new one is
        /// refused (one video per seizure, never replaced without the person deleting the first).
        func attachVideo(
            seizureId: String, file: URL, startMs: Int64, durationSec: Int, copy: Bool
        ) async -> Bool {
            guard let store = recordStore, let videos = videoFiles,
                let seizure = await store.seizure(id: seizureId), seizure.video == nil
            else { return false }
            let ext = file.pathExtension.lowercased() == "mp4" ? "mp4" : "mov"
            let name = VideoRules.fileName(seizureId: seizureId, startMs: startMs, ext: ext)
            let device = await store.deviceId
            do {
                _ = try videos.take(file, as: name, copy: copy)
                try await store.setVideo(
                    SeizureVideo(
                        fileName: name, deviceId: device, startMs: startMs,
                        durationSec: durationSec),
                    seizureId: seizureId)
            } catch {
                return false
            }
            await refreshDetails()
            return true
        }

        func deleteVideo(seizureId: String) async -> Bool {
            guard let store = recordStore, let videos = videoFiles else { return false }
            do {
                try await store.deleteVideo(seizureId: seizureId, videos: videos)
            } catch {
                return false
            }
            await refreshDetails()
            return true
        }

        /// Removes the files of seizures that were deleted (a person removed with all their
        /// records, or a deletion that arrived from elsewhere). Only files this app named after a
        /// seizure whose record is a tombstone; anything else is left alone.
        func sweepDeletedVideos() async {
            guard let store = recordStore, let videos = videoFiles else { return }
            for name in videos.fileNames() {
                guard let id = AuraVideoStore.seizureId(inFileName: name),
                    let record = await store.record(type: SeizureRecord.type, id: id),
                    record.isDeleted
                else { continue }
                try? videos.delete(name)
            }
        }
    }
#endif

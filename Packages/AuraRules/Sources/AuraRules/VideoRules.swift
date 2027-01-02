// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The rules for a seizure's video (docs/spec/recording.md#video). Pure: the caller says which
/// device it is and whether the file is there.
public enum VideoRules {
    /// Where a seizure's video is, seen from one device.
    public enum Place: String, Sendable, Equatable {
        /// No video is linked.
        case none
        /// On this device, and the file is there.
        case here
        /// Linked on this device, but the file is gone (deleted outside the app, or the app was
        /// moved to a new phone): said plainly, never hidden.
        case missing
        /// Kept on another device of the Care Circle.
        case otherDevice
    }

    public static func place(_ video: SeizureVideo?, thisDevice: String, fileExists: Bool) -> Place
    {
        guard let video else { return .none }
        // A video sent home or to a caregiver with Videos is here too (D-32, sharing.md 21).
        if fileExists && isSafeFileName(video.fileName) { return .here }
        return video.deviceId == thisDevice ? .missing : .otherDevice
    }

    /// A file name the video folder accepts: 1 to 120 of `A-Z a-z 0-9 - _`, one `.` and an
    /// extension of `mov` or `mp4`. Anything else (a path, `..`, a hidden file) is refused.
    public static func isSafeFileName(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        guard name.count <= 120, parts.count == 2, ["mov", "mp4"].contains(parts[1].lowercased()),
            !parts[0].isEmpty
        else { return false }
        return parts[0].allSatisfy {
            $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_")
        }
    }

    /// The name of a new video: the seizure id and when filming began, so two videos of one
    /// seizure never share a name. Characters a file name may not hold are left out.
    public static func fileName(seizureId: String, startMs: Int64, ext: String = "mov") -> String {
        let id = seizureId.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        return "seizure-\(id.prefix(64))-\(startMs).\(ext)"
    }

    /// The two lines burnt into the video: when the seizure started (local, to the second) and the
    /// time since Start at that moment of the video (`m:ss`, or `h:mm:ss` from an hour). A frame
    /// before Start shows `0:00`.
    public static func overlay(recordingStartMs: Int64, atMs: Int64, zone: TimeZone) -> (
        start: String, elapsed: String
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents(
            [.hour, .minute, .second],
            from: Date(timeIntervalSince1970: Double(recordingStartMs) / 1000))
        let start = String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        let seconds = Int(max(0, atMs - recordingStartMs) / 1000)
        let elapsed =
            seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
        return (start, elapsed)
    }

    /// Whether filming must stop now: the recording ended (finished, cancelled or stopped by the
    /// 12-minute rule). The camera never outlives the recording it belongs to.
    public static func mustStop(_ status: RecordingStatus?) -> Bool {
        status != .running
    }
}

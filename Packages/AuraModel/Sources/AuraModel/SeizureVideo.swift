// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// A video of one seizure (docs/spec/recording.md#video). The record names the file and the device
/// it was filmed or kept on; the file itself never leaves that device and is never in a backup.
public struct SeizureVideo: Sendable, Equatable {
    /// The file's name in the device's video folder: letters, digits, `-`, `_` and one `.`, so a
    /// name from another device can never point outside that folder.
    public var fileName: String
    /// The device that holds the file (the store's `deviceId`).
    public var deviceId: String
    /// When filming began (epoch ms).
    public var startMs: Int64
    /// How long the video is, in whole seconds.
    public var durationSec: Int

    public init(fileName: String, deviceId: String, startMs: Int64, durationSec: Int) {
        self.fileName = fileName
        self.deviceId = deviceId
        self.startMs = startMs
        self.durationSec = durationSec
    }

    /// `nil` for `null` or a value this version cannot read (the stored value is kept as it is).
    public init?(json: AuraJSON?) {
        guard let o = json?.objectValue, let name = o["fileName"]?.stringValue,
            let device = o["deviceId"]?.stringValue, let start = o["startMs"]?.intValue
        else { return nil }
        self.init(
            fileName: name, deviceId: device, startMs: Int64(start),
            durationSec: max(0, o["durationSec"]?.intValue ?? 0))
    }

    public var json: AuraJSON {
        .object([
            "fileName": .string(fileName), "deviceId": .string(deviceId),
            "startMs": .int(Int(startMs)), "durationSec": .int(durationSec),
        ])
    }
}

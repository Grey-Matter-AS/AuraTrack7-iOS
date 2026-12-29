// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraRules

/// video.json: where a seizure's video is, safe file names, the burnt-in overlay and when filming
/// stops (docs/spec/recording.md#video).
struct VideoVectorTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("video").count == 24) }

    private func auraJSON(_ value: JSONValue?) throws -> AuraJSON? {
        guard let value else { return nil }
        return try JSONDecoder().decode(AuraJSON.self, from: JSONEncoder().encode(value))
    }

    @Test(arguments: Vectors.cases("video"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        switch i["op"]?.stringValue {
        case "place":
            let video = SeizureVideo(json: try auraJSON(i["video"]))
            let place = VideoRules.place(
                video, thisDevice: i["thisDevice"]?.stringValue ?? "",
                fileExists: i["fileExists"]?.boolValue ?? false)
            #expect(place.rawValue == e["place"]?.stringValue, "\(item.id)")
        case "safeName":
            #expect(
                VideoRules.isSafeFileName(i["fileName"]?.stringValue ?? "")
                    == e["safe"]?.boolValue, "\(item.id)")
        case "fileName":
            let name = VideoRules.fileName(
                seizureId: i["seizureId"]?.stringValue ?? "",
                startMs: Int64(i["startMs"]?.intValue ?? 0))
            #expect(name == e["fileName"]?.stringValue, "\(item.id)")
            #expect(VideoRules.isSafeFileName(name), "\(item.id)")
        case "overlay":
            let zone = Vectors.zone(i["timeZone"]?.stringValue)
            let start = Vectors.instant(i["recordingStart"]?.stringValue ?? "", zone: zone)
            let at = Vectors.instant(i["at"]?.stringValue ?? "", zone: zone)
            let text = VideoRules.overlay(recordingStartMs: start, atMs: at, zone: zone)
            #expect(text.start == e["start"]?.stringValue, "\(item.id)")
            #expect(text.elapsed == e["elapsed"]?.stringValue, "\(item.id)")
        case "mustStop":
            let status = RecordingStatus(rawValue: i["status"]?.stringValue ?? "")
            #expect(VideoRules.mustStop(status) == e["mustStop"]?.boolValue, "\(item.id)")
        default:
            Issue.record("\(item.id): unknown op")
        }
    }

    /// The record keeps exactly the four fields, and reads them back the same.
    @Test func theVideoFieldRoundTrips() {
        let video = SeizureVideo(
            fileName: "seizure-a-1.mov", deviceId: "d", startMs: 12, durationSec: 3)
        #expect(SeizureVideo(json: video.json) == video)
        #expect(
            video.json.objectValue?.keys.sorted() == [
                "deviceId", "durationSec", "fileName", "startMs",
            ])
    }
}

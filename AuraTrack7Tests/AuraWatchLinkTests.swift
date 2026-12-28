// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import Testing

@testable import AuraKit

/// What the iPhone and the Watch send each other (N9 part 1): whole on their own, no names, and
/// anything this version cannot read is refused rather than half-read. Fake recordings only.
@Suite("Watch link")
struct AuraWatchLinkTests {
    private let events = [
        RecordingEvent(
            id: "w1", atMs: 1_780_000_000_000,
            kind: .start(
                seizureId: "r1", patientId: "p1", recordedBy: .carer, timeZone: "Europe/Oslo")),
        RecordingEvent(id: "w2", atMs: 1_780_000_030_000, kind: .endAura(late: false)),
        RecordingEvent(id: "w3", atMs: 1_780_000_090_000, kind: .quickNote(label: "Fell")),
    ]

    @Test func aRecordingMessageComesBackTheSame() throws {
        let message = AuraWatchRecordingMessage(recordingId: "r1", events: events)
        let back = try #require(AuraWatchRecordingMessage(userInfo: message.userInfo))
        #expect(back == message)
    }

    @Test func anotherMessageOrAnUnreadableEventIsRefused() {
        #expect(AuraWatchRecordingMessage(userInfo: ["kind": "something.else"]) == nil)
        var info = AuraWatchRecordingMessage(recordingId: "r1", events: events).userInfo
        info["events"] = #"[{"id":"x","at":1,"kind":"a_newer_kind"}]"#
        #expect(AuraWatchRecordingMessage(userInfo: info) == nil)
    }

    @Test func theContextComesBackTheSameAndHoldsNoName() throws {
        let context = AuraWatchContext(
            patientId: "p1", recordedBy: "self", alertMinutes: 4, clusterMinCount: 3,
            clusterWindowMinutes: 8, phoneRecordingStartMs: 1_780_000_000_000, saved: ["r1"])
        let back = try #require(AuraWatchContext(applicationContext: context.applicationContext))
        #expect(back == context)
        let text = context.applicationContext.values.compactMap { $0 as? String }.joined()
        #expect(!text.contains("name"))
    }

    @Test func thePhonesRecordingCountsForTwelveMinutesOnly() {
        let context = AuraWatchContext(phoneRecordingStartMs: 1_000_000)
        #expect(context.phoneIsRecording(nowMs: 1_000_000 + 60_000))
        #expect(!context.phoneIsRecording(nowMs: 1_000_000 + 720_000))
        #expect(!AuraWatchContext().phoneIsRecording(nowMs: 1_000_000))
    }
}

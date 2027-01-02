// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

@testable import AuraSync

/// The Bonjour TXT value (sync.md rule 12): a Care Circle's devices find each other, and no one
/// else on the same Wi-Fi can tell that two adverts came from the same family (2027-01-01).
struct BonjourTagTests {
    private let key = Data((0..<32).map { UInt8($0) })

    @Test func twoSearchesGiveTagsThatCannotBeLinked() {
        let first = SyncCrypto.bonjourTag(careCircleKey: key, nonce: SyncCrypto.random(8))
        let second = SyncCrypto.bonjourTag(careCircleKey: key, nonce: SyncCrypto.random(8))
        #expect(first != second)
        #expect(first.count == 32 && second.count == 32)
        // Nothing in common beyond chance: the keyed halves differ too.
        #expect(first.suffix(16) != second.suffix(16))
    }

    @Test func onlyTheSameCircleRecognisesATag() {
        let tag = SyncCrypto.bonjourTag(careCircleKey: key, nonce: SyncCrypto.random(8))
        #expect(SyncCrypto.isBonjourTag(tag, careCircleKey: key))
        #expect(!SyncCrypto.isBonjourTag(tag, careCircleKey: Data(repeating: 9, count: 32)))
    }

    @Test func aChangedShortOrForeignTagIsRefused() {
        let tag = SyncCrypto.bonjourTag(careCircleKey: key, nonce: SyncCrypto.random(8))
        var changed = Array(tag)
        changed[31] = changed[31] == "0" ? "1" : "0"
        for text in [
            String(changed), String(tag.dropLast()), "", "zz" + tag.dropFirst(2), tag + "00",
        ] {
            #expect(!SyncCrypto.isBonjourTag(text, careCircleKey: key), "\(text)")
        }
    }
}

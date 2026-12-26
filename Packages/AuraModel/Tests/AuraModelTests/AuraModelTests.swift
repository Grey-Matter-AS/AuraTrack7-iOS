// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraModel

struct AuraModelTests {
    @Test func dataVersionIsTwo() {
        #expect(AuraData.version == 2)
    }

    @Test func anUnknownCodeIsStillAValidCode() throws {
        let catalogue = try Catalogue.bundled()
        #expect(AuraCode.isValid("symptom.future_thing"))
        #expect(!AuraCode.isKnown("symptom.future_thing", in: catalogue))
    }
}

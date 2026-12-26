// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraModel

struct AuraModelTests {
    @Test func dataVersionIsTwo() {
        #expect(AuraDataVersion.current == 2)
    }
}

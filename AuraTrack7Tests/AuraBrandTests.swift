// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraKit

@Suite("AuraBrand")
struct AuraBrandTests {
    @Test func displayNameIsAuraTrack7() {
        #expect(AuraBrand.displayName == "AuraTrack7")
    }
}

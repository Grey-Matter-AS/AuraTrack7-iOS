// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraRules

struct AuraRulesTests {
    @Test func usesTheModelsDataVersion() {
        #expect(AuraRulesInfo.dataVersion == 2)
    }
}

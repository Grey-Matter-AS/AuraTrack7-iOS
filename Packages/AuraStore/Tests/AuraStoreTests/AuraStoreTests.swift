// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraStore

struct AuraStoreTests {
    @Test func seesItsDependencies() {
        #expect(AuraStoreInfo.dataVersion == 2)
        #expect(AuraStoreInfo.rulesDataVersion == 2)
        #expect(AuraStoreInfo.backupRounds == 600_000)
    }
}

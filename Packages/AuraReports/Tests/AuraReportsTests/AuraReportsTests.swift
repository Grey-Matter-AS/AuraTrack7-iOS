// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraReports

struct AuraReportsTests {
    @Test func seesItsDependencies() {
        #expect(AuraReportsInfo.dataVersion == 2)
        #expect(AuraReportsInfo.rulesDataVersion == 2)
    }
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraKit
import Testing

struct AuraTokenTests {
    @Test func minimumTargetIsApplesFortyFourPoints() {
        #expect(AuraMetrics.minimumTarget == 44)
    }

    @Test func phaseCodesAreTheStoredCodes() {
        #expect(AuraPhase.allCases.map(\.rawValue) == ["prodrome", "aura", "seizure", "recovery"])
    }
}

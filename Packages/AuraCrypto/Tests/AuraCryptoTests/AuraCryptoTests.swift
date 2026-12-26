// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraCrypto

struct AuraCryptoTests {
    @Test func limitsMatchTheSpecification() {
        #expect(AuraCryptoLimits.backupPBKDF2Rounds == 600_000)
        #expect(AuraCryptoLimits.maxPBKDF2Rounds == 2_000_000)
        #expect(AuraCryptoLimits.minBackupPassphraseLength == 8)
    }
}

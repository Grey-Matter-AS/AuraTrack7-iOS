// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraRules

public enum AuraStoreInfo {
    public static let dataVersion = AuraDataVersion.current
    public static let backupRounds = AuraCryptoLimits.backupPBKDF2Rounds
    public static let rulesDataVersion = AuraRulesInfo.dataVersion
}

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

public enum AuraCryptoLimits {
    /// PBKDF2 rounds for a backup file (crypto.md).
    public static let backupPBKDF2Rounds = 600_000
    /// A file asking for more is refused before any key is derived.
    public static let maxPBKDF2Rounds = 2_000_000
    public static let minBackupPassphraseLength = 8
}

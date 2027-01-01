// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// What can go wrong. Opening anything with a wrong key, wrong additional data, a damaged byte or
/// an unreasonable file all give the same error and never partial data (docs/spec/crypto.md).
public enum AuraCryptoError: Error, Sendable, Equatable {
    /// "Wrong key or damaged": the one error for every failed opening.
    case wrongKeyOrDamaged
    /// A backup passphrase under 8 characters (after normalisation).
    case passphraseTooShort
    /// A backup passphrase anyone would guess first: a repeat, a run, a common word.
    case passphraseTooWeak
}

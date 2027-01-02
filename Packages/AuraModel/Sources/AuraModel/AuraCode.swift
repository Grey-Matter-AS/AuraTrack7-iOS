// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// Codes: what is stored in place of English text (docs/spec/codes.md).
public enum AuraCode {
    /// The prefix of a Care Circle's own code.
    public static let customPrefix = "custom."

    /// 1 to 120 characters: lower-case letters, digits, `.`, `_`, `:` and `-`, starting with a
    /// letter or digit (`^[a-z0-9][a-z0-9_.:-]*$`).
    public static func isValid(_ code: String) -> Bool {
        let scalars = Array(code.unicodeScalars)
        guard (1...120).contains(scalars.count), isLetterOrDigit(scalars[0]) else { return false }
        return scalars.allSatisfy { isLetterOrDigit($0) || "._:-".unicodeScalars.contains($0) }
    }

    /// A Care Circle's own code: valid and starting with `custom.`.
    public static func isCustom(_ code: String) -> Bool {
        isValid(code) && code.hasPrefix(customPrefix)
    }

    /// Known means in the catalogue or custom. An unknown code is still kept and shown (D-18).
    public static func isKnown(_ code: String, in catalogue: Catalogue) -> Bool {
        isCustom(code) || catalogue.codes.contains(code)
    }

    private static func isLetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar)
    }
}

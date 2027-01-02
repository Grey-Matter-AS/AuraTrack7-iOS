// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// Words for stored codes. Records hold codes, never text; the words come from `Labels.xcstrings`
/// (9 languages) or, for the Care Circle's own codes, from their `customCode` record.
public enum AuraLabels {
    /// The languages of the labels (CLAUDE.md).
    public static let languages = ["en", "nb", "nn", "da", "sv", "fi", "de", "fr", "es"]

    /// The label in the person's language. A Care Circle's own code shows its own words; a code this
    /// version does not know shows itself, so nothing is hidden (D-18).
    public static func text(_ code: String, custom: [CustomCode] = []) -> String {
        if AuraCode.isCustom(code) {
            return custom.first { $0.code == code }?.label ?? code
        }
        let value = String(
            localized: String.LocalizationValue(code), table: "Labels", bundle: .module)
        return value
    }

    /// Where a symptom showed, in words: its places ("Left Wrist, Eye, Both Sides") or its
    /// direction ("Towards Their Left"); `nil` when neither was given.
    public static func places(_ places: [BodyPlace], direction: String? = nil) -> String? {
        var words = BodyPlace.labels(places) { text($0) }
        if let direction {
            words.append(
                [BodyPlace.left, BodyPlace.right].contains(direction)
                    ? text("direction.\(direction)") : direction)
        }
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }

    /// True when the code has a label here (catalogue or own).
    public static func isKnown(_ code: String, custom: [CustomCode] = []) -> Bool {
        if AuraCode.isCustom(code) { return custom.contains { $0.code == code } }
        return text(code) != code
    }

    /// The label tables of every language, opened once.
    private static let bundles: [Bundle] = languages.compactMap { language in
        Bundle.module.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
    }

    /// The label in every language, for search "in any language" (F-302).
    public static func allLanguages(_ code: String) -> [String] {
        bundles.compactMap { bundle in
            let value = bundle.localizedString(forKey: code, value: code, table: "Labels")
            return value == code ? nil : value
        }
    }

    /// Whether a search text matches a code's label in any language, or its medical term.
    public static func matches(_ query: String, code: String, medicalTerm: String? = nil) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let haystack = [text(code)] + allLanguages(code) + [medicalTerm].compactMap { $0 }
        return haystack.contains { $0.range(of: needle, options: options) != nil }
    }
}

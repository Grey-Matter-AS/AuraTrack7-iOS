// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Reading a medication box or a pharmacy label (N11b): the text the camera recognised on the
/// device, turned into suggestions for the form. Nothing is saved from here: the person checks every
/// value before saving, and the dose check still applies.
public enum BoxScan {
    public struct Result: Sendable, Equatable {
        /// The strength per piece: "500 mg" → 500, "mg"; "100 mg/ml" → 100, "mg", per ml.
        public var strength: Double?
        public var strengthUnit: String?
        public var perMl = false
        /// How many pieces the box holds: "100 tablets", "30 stk.", "56 Filmtabletten".
        public var count: Double?
        /// `tablet`, `capsule`, `sachet` or `ml`, from the word next to the count.
        public var piece: String?
        /// An active ingredient from `ingredients` found in the text, as written there.
        public var ingredient: String?
        /// Lines that could be the name, in the order seen: the person picks one.
        public var nameCandidates: [String] = []

        public init() {}
    }

    /// The words for a piece next to a count, in the app's 9 languages and on common labels.
    static let pieceWords: [(String, String)] = [
        ("filmtabletten", "tablet"), ("tabletten", "tablet"), ("tabletter", "tablet"),
        ("tablets", "tablet"), ("tablet", "tablet"), ("tabletti", "tablet"),
        ("tabletit", "tablet"), ("tabl", "tablet"), ("tabs", "tablet"), ("tab", "tablet"),
        ("comprimés", "tablet"), ("comprimes", "tablet"), ("comprimidos", "tablet"),
        ("compresse", "tablet"), ("capsules", "capsule"), ("capsule", "capsule"),
        ("kapseln", "capsule"), ("kapsler", "capsule"), ("kapslar", "capsule"),
        ("kapselit", "capsule"), ("cápsulas", "capsule"), ("gélules", "capsule"),
        ("sachets", "sachet"), ("sachet", "sachet"), ("dosepose", "sachet"),
        ("stk", "tablet"), ("st", "tablet"),
    ]

    /// Reads the recognised lines.
    public static func read(lines: [String], ingredients: [String]) -> Result {
        var result = Result()
        let cleaned = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let all = cleaned.joined(separator: "\n")

        // Strength: the first number with a unit; "mg/ml" (or "mg per ml") marks a liquid.
        let strengthPattern =
            #/(?i)(\d+(?:[.,]\d+)?)\s*(mcg|µg|μg|mg|g|IU|I\.E\.|UI|ml)(?:\s*(?:/|per)\s*(\d+(?:[.,]\d+)?)?\s*ml)?\b/#
        for match in all.matches(of: strengthPattern) {
            guard let value = number(String(match.output.1)) else { continue }
            let unit = unitCode(String(match.output.2))
            if unit == "ml" && match.output.3 == nil {
                // A volume on its own is the bottle's size, not the strength.
                if result.count == nil {
                    result.count = value
                    result.piece = "ml"
                }
                continue
            }
            if result.strength == nil {
                var strength = value
                if let per = match.output.3.flatMap({ number(String($0)) }), per > 0 {
                    strength = value / per
                }
                result.strength = strength
                result.strengthUnit = unit
                result.perMl = match.output.0.lowercased().contains("ml")
            }
        }

        // Count: a whole number with a piece word among the next three words ("100 film-coated
        // tablets"), or "30 x" / "x 30".
        let lower = all.lowercased()
        let countPattern = #/(\d{1,4})((?:[ \t\-]*(?:x[ \t]*)?[a-zçéèíóúäöåæø]+\.?){1,3})/#
        for match in lower.matches(of: countPattern) {
            let words = match.output.2.split { !$0.isLetter }.map(String.init)
            guard
                let piece = words.lazy.compactMap({ word in
                    pieceWords.first(where: { word == $0.0 })?.1
                }).first,
                let value = Double(String(match.output.1)), value > 0
            else { continue }
            result.count = value
            result.piece = piece
            break
        }
        if result.count == nil,
            let match = lower.firstMatch(of: #/(\d{1,4})\s*x\b|\bx\s*(\d{1,4})\b/#)
        {
            let text = match.output.1 ?? match.output.2
            result.count = text.flatMap { Double(String($0)) }
        }

        // The ingredient, if one of the list is on the box.
        result.ingredient = ingredients.first { lower.contains($0.lowercased()) }

        // Name candidates: lines with letters, without a strength or count only, short enough.
        result.nameCandidates = cleaned.filter { line in
            let letters = line.filter(\.isLetter).count
            return letters >= 3 && line.count <= 40 && letters * 2 >= line.count
        }
        var seen = Set<String>()
        result.nameCandidates = result.nameCandidates.filter {
            seen.insert($0.lowercased()).inserted
        }
        return result
    }

    static func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }

    static func unitCode(_ text: String) -> String {
        switch text.lowercased() {
        case "mcg", "µg", "μg": "mcg"
        case "mg": "mg"
        case "g": "g"
        case "ml": "ml"
        default: "IU"
        }
    }
}

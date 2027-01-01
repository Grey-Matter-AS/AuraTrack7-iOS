// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

@testable import AuraKit

/// A dose typed in the person's own number format is read exactly or refused, never changed
/// (C5, the 2027-01-01 test round). The system's lenient reading turned ".5" into 5 in Norway.
@Suite("Typed doses")
struct AuraNumberInputTests {
    private func read(_ text: String, _ locale: String) -> Double? {
        AuraNumberField.parse(text, locale: Locale(identifier: locale))
    }

    private func refused(_ text: String, _ locale: String) -> Bool {
        read(text, locale)?.isNaN == true
    }

    @Test(arguments: ["en_GB", "en_US"])
    func aPointIsTheDecimalMarkInEnglish(locale: String) {
        #expect(read("2.5", locale) == 2.5)
        #expect(read("0.25", locale) == 0.25)
        #expect(read(".5", locale) == 0.5)
        #expect(read("750", locale) == 750)
        #expect(read("0", locale) == 0)
    }

    @Test(arguments: ["nb_NO", "nn_NO", "da_DK", "sv_SE", "fi_FI", "de_DE", "fr_FR", "es_ES"])
    func aCommaIsTheDecimalMarkWhereTheRegionUsesIt(locale: String) {
        #expect(read("2,5", locale) == 2.5)
        #expect(read(",5", locale) == 0.5)
        #expect(read("750", locale) == 750)
    }

    @Test(arguments: ["nb_NO", "de_DE", "fr_FR", "fi_FI", "sv_SE"])
    func thePointIsRefusedWhereTheCommaIsTheMark(locale: String) {
        // Read leniently these were 2, 0 and 5: a wrong dose with no warning.
        #expect(refused("2.5", locale))
        #expect(refused("0.5", locale))
        #expect(refused(".5", locale))
        #expect(refused("1.000", locale))
    }

    @Test(arguments: ["en_GB", "en_US"])
    func theCommaIsRefusedInEnglish(locale: String) {
        #expect(refused("2,5", locale))  // read leniently as 2
        #expect(refused("1,000", locale))  // 1000 or 1? Never guessed
    }

    @Test(arguments: ["en_GB", "nb_NO", "de_DE"])
    func anythingButDigitsAndOneMarkIsRefused(locale: String) {
        for text in [
            "abc", "2,5mg", "2.5mg", "12,5,0", "2.5.1", "-1", "+2", "1e3", "1 000",
            "1\u{00A0}000", "٢", "2,", "2.",
        ] {
            #expect(refused(text, locale), "\(text) in \(locale)")
        }
    }

    @Test func anEmptyFieldIsNoDose() {
        #expect(read("", "nb_NO") == nil)
        #expect(read("   ", "en_GB") == nil)
        #expect(read(" 2,5 ", "nb_NO") == 2.5)
    }
}

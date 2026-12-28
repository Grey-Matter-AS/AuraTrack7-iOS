// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraRules

/// Reading the text of a box or label (N11b). Made-up boxes, no real labels.
@Suite struct BoxScanTests {
    let ingredients = ["Levetiracetam", "Lamotrigine", "Midazolam"]

    @Test func aTabletBoxInEnglish() {
        let r = BoxScan.read(
            lines: ["Keppra", "Levetiracetam", "500 mg", "100 film-coated tablets"],
            ingredients: ingredients)
        #expect(r.strength == 500)
        #expect(r.strengthUnit == "mg")
        #expect(r.count == 100)
        #expect(r.piece == "tablet")
        #expect(r.ingredient == "Levetiracetam")
        #expect(r.nameCandidates.first == "Keppra")
    }

    @Test func aNorwegianBoxWithADecimalComma() {
        let r = BoxScan.read(
            lines: ["Lamotrigin Example", "2,5 mg", "30 tabletter"], ingredients: ingredients)
        #expect(r.strength == 2.5)
        #expect(r.count == 30)
        #expect(r.piece == "tablet")
    }

    @Test func aGermanBoxWithFilmtabletten() {
        let r = BoxScan.read(lines: ["Beispiel 250 mg", "56 Filmtabletten"], ingredients: [])
        #expect(r.strength == 250)
        #expect(r.count == 56)
    }

    @Test func aLiquidPerMl() {
        let r = BoxScan.read(
            lines: ["Example oral solution", "100 mg/ml", "300 ml"], ingredients: ingredients)
        #expect(r.strength == 100)
        #expect(r.perMl)
        #expect(r.count == 300)
        #expect(r.piece == "ml")
    }

    @Test func aStrengthPerFiveMl() {
        let r = BoxScan.read(lines: ["250 mg/5 ml"], ingredients: [])
        #expect(r.strength == 50)
        #expect(r.perMl)
    }

    @Test func gramsAndMicrograms() {
        #expect(BoxScan.read(lines: ["1 g"], ingredients: []).strengthUnit == "g")
        #expect(BoxScan.read(lines: ["200 µg"], ingredients: []).strengthUnit == "mcg")
    }

    @Test func nothingReadableGivesNothing() {
        let r = BoxScan.read(lines: ["", "  "], ingredients: ingredients)
        #expect(r.strength == nil)
        #expect(r.count == nil)
        #expect(r.nameCandidates.isEmpty)
    }
}

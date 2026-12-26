// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraVectors
import Foundation
import Testing

@testable import AuraModel

/// codes.json: code form, known and custom codes, the catalogue and its labels.
struct CodesVectorTests {
    private static func cases() -> [VectorCase] {
        (try? VectorLibrary.load(area: "codes"))?.cases ?? []
    }

    @Test func theFileHasItsCases() { #expect(Self.cases().count == 12) }

    @Test(arguments: CodesVectorTests.cases())
    func vector(_ item: VectorCase) throws {
        let id = item.id
        let catalogue = try Catalogue.bundled()
        let code = item.input["code"]?.stringValue ?? ""
        switch item.input["op"]?.stringValue {
        case "validCode":
            #expect(AuraCode.isValid(code) == item.expected["valid"]?.boolValue, "\(id)")
        case "isCustom":
            #expect(AuraCode.isCustom(code) == item.expected["custom"]?.boolValue, "\(id)")
        case "isKnown":
            #expect(
                AuraCode.isKnown(code, in: catalogue) == item.expected["known"]?.boolValue, "\(id)")
        case "catalogueCounts":
            #expect(catalogue.version == item.expected["catalogueVersion"]?.intValue, "\(id)")
            let expected = (item.expected["counts"]?.objectValue ?? [:]).compactMapValues(
                \.intValue)
            #expect(catalogue.counts.filter { expected[$0.key] != nil } == expected, "\(id)")
        default:
            try checkLabels(item, catalogue: catalogue)
        }
    }

    /// Every catalogue code has a label in every language (docs/spec/codes.md#labels).
    private func checkLabels(_ item: VectorCase, catalogue: Catalogue) throws {
        let languages = (item.input["languages"]?.arrayValue ?? []).compactMap(\.stringValue)
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("AuraKit/Sources/AuraKit/Resources/Labels.xcstrings")
        let root = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: [String: Any]])
        var missing = 0
        var empty = 0
        var review = [String: Int]()
        for code in catalogue.codes {
            let localizations = strings[code]?["localizations"] as? [String: [String: Any]] ?? [:]
            for language in languages {
                guard let unit = localizations[language]?["stringUnit"] as? [String: String] else {
                    missing += 1
                    continue
                }
                if (unit["value"] ?? "").isEmpty { empty += 1 }
                if unit["state"] == "needs_review" { review[language, default: 0] += 1 }
            }
        }
        #expect(catalogue.codes.count == item.expected["codeCount"]?.intValue, "\(item.id)")
        #expect(missing == item.expected["missing"]?.intValue, "\(item.id)")
        #expect(empty == item.expected["empty"]?.intValue, "\(item.id)")
        let perLanguage = item.expected["needsReviewPerLanguage"]?.intValue
        for language in languages where language != "en" {
            #expect(review[language, default: 0] == perLanguage, "\(item.id) \(language)")
        }
    }
}

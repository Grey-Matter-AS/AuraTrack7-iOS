// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-ilae.json: the ILAE 2025 type and the rules around the answers.
struct RulesIlaeTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-ilae").count == 16) }

    @Test(arguments: Vectors.cases("rules-ilae"))
    func vector(_ item: VectorCase) throws {
        let id = item.id
        switch item.input["op"]?.stringValue {
        case "switch":
            let current = try #require(IlaeAnswers(json: item.input["current"]))
            let result = Ilae.switchProfile(
                current: current,
                from: IlaeAnswers(json: item.input["from"]),
                to: IlaeAnswers(json: item.input["to"]))
            #expect(result.json == item.expected["answers"], "\(id)")
        case "questions":
            let given = try #require(IlaeAnswers(json: item.input["answers"]))
            let q = Ilae.questions(given)
            let e = try #require(item.expected["questions"])
            #expect(q.recall == e["recall"]?.boolValue, "\(id)")
            #expect(q.responsive == e["responsive"]?.boolValue, "\(id)")
            #expect(q.bilateralTonicClonic == e["bilateralTonicClonic"]?.boolValue, "\(id)")
            #expect(q.observable == e["observable"]?.boolValue, "\(id)")
            #expect(q.generalized == e["generalized"]?.boolValue, "\(id)")
        case "forSaving":
            let given = try #require(IlaeAnswers(json: item.input["answers"]))
            let saved = Ilae.forSaving(given)
            #expect((saved?.json ?? .null) == item.expected["saved"], "\(id)")
        default:
            let answers = try #require(IlaeAnswers(json: item.input["answers"]))
            let e = item.expected
            #expect((Ilae.type(answers).map(JSONValue.string) ?? .null) == e["type"], "\(id)")
            #expect(
                (Ilae.consciousness(answers).map { JSONValue.string($0.rawValue) } ?? .null)
                    == e["consciousness"], "\(id)")
            #expect(
                (Ilae.observable(answers).map(JSONValue.string) ?? .null) == e["observable"],
                "\(id)")
            #expect(Ilae.isAuraLike(answers) == e["auraLike"]?.boolValue, "\(id)")
        }
    }
}

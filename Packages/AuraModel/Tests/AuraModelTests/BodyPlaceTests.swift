// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraModel

/// N8c: places on the body, where a seizure started and how it spread, the body figure.
struct BodyPlaceTests {
    /// Labels as the app would give them, enough to read the result.
    private func text(_ code: String) -> String {
        [
            "body.eye": "Eye", "body.wrist": "Wrist", "body.nose": "Nose",
            "body.side.left": "Left {part}", "body.side.right": "Right {part}",
            "body.side.both": "{part}, Both Sides",
        ][code] ?? code
    }

    @Test func theSideComesWithThePart() {
        #expect(BodyPlace(part: "body.wrist", side: "left").label(text) == "Left Wrist")
        #expect(BodyPlace(part: "body.nose").label(text) == "Nose")
    }

    @Test func aPartOnBothSidesReadsOnce() {
        let places = [
            BodyPlace(part: "body.eye", side: "left"), BodyPlace(part: "body.wrist", side: "right"),
            BodyPlace(part: "body.eye", side: "right"),
        ]
        #expect(BodyPlace.labels(places, text) == ["Eye, Both Sides", "Right Wrist"])
    }

    @Test func aSideThisVersionDoesNotKnowIsShownNotDropped() {
        let place = BodyPlace(part: "body.eye", side: "upper")
        #expect(place.label(text) == "Eye (upper)")
        #expect(BodyPlace(json: place.json) == place)
    }

    @Test func theSpreadRoundTrips() {
        let spread = SeizureSpread(
            steps: [
                SpreadStep(place: BodyPlace(part: "body.thumb", side: "left"), signId: "s1"),
                SpreadStep(place: BodyPlace(part: "body.forearm", side: "left")),
            ], toWholeBody: true)
        #expect(SeizureSpread(json: spread.json) == spread)
        #expect(spread.start == BodyPlace(part: "body.thumb", side: "left"))
        #expect(SeizureSpread(json: nil).isEmpty)
    }

    @Test func everyNewSeizureHasAnEmptySpread() {
        #expect(SeizureRecord.emptyDetails["spread"] == SeizureSpread.none.json)
    }

    @Test func aFigureThisVersionDoesNotKnowIsKeptButShownAsTheFirst() throws {
        let person = try #require(
            Patient(id: "p", fields: ["name": .string("Fake"), "bodyFigure": .string("figure_9")]))
        #expect(person.bodyFigure == "figure_9")
        #expect(person.shownFigure == "figure_1")
        #expect(person.fields["bodyFigure"] == .string("figure_9"))
    }

    @Test func everyPartAndGroupInTheCatalogueIsSound() throws {
        let catalogue = try Catalogue.bundled()
        let parts = Set(catalogue.bodyParts.map(\.code))
        #expect(parts.count == catalogue.bodyParts.count, "no part twice")
        let areas = Set(catalogue.bodyAreas.map(\.code))
        #expect(areas.count == 9)
        #expect(
            catalogue.bodyParts.allSatisfy {
                $0.area.map(areas.contains) ?? ($0.code == "body.whole_body")
            },
            "every part but the whole body is in an area")
        for area in catalogue.bodyAreas {
            #expect(
                Set(area.parts)
                    == Set(catalogue.bodyParts.filter { $0.area == area.code }.map(\.code)),
                "an area lists exactly its parts: \(area.code)")
        }
        for group in catalogue.bodyGroups {
            #expect(
                group.areas.allSatisfy { areas.contains($0) && catalogue.sideKind(of: $0).hasSide },
                "a group takes a side, so every area in it has one: \(group.code)")
        }
        #expect(catalogue.clinicalArea(of: "body.thumb") == "body.area.hand")
        #expect(catalogue.clinicalArea(of: "body.area.hand") == "body.area.hand")
        #expect(catalogue.clinicalArea(of: "body.whole_body") == nil)
        #expect(
            catalogue.bodyParts.filter { !$0.onModel }.map(\.code).sorted() == [
                "body.tongue", "body.tongue_tip",
            ])
    }

    @Test func everySymptomSaysWhatItAsks() throws {
        let catalogue = try Catalogue.bundled()
        let asks = Dictionary(uniqueKeysWithValues: catalogue.symptoms.map { ($0.code, $0.asks) })
        #expect(asks["symptom.eyes.eyes_pulled_to_side"] == .direction)
        #expect(asks["symptom.face_and_mouth.tongue_biting"] == .tongue)
        #expect(asks["symptom.big_shaking_jerking.rhythmic_shaking"] == .place)
        #expect(asks["symptom.emotions_memory.deja_vu_been_here_before"] == .nothing)
        #expect(catalogue.findings.first { $0.code == "after.tongue_bite" }?.asks == .tongue)
    }
}

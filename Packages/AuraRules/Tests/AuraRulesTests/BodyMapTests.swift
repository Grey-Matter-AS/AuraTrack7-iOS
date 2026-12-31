// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Testing

@testable import AuraRules

/// N8c.3–N8c.6: what a tap on the 3D map means, the spread path, the usual pattern and the
/// counts History and the report show.
struct BodyMapTests {
    private let catalogue = try! Catalogue.bundled()
    private let leftHand = BodyPlace(part: "body.area.hand", side: BodyPlace.left)
    private let leftThumb = BodyPlace(part: "body.thumb", side: BodyPlace.left)
    private let leftArm = BodyPlace(part: "body.area.arm", side: BodyPlace.left)
    private let rightLeg = BodyPlace(part: "body.area.leg", side: BodyPlace.right)

    // MARK: Taps

    @Test func aTapOnTheWholeFigureMeansTheAreaOnThatSide() {
        #expect(
            BodyMap.place(
                tappedPart: "body.thumb", side: "left", zoomedInto: nil, catalogue: catalogue)
                == leftHand)
        // Zoomed into another area (or the other side), a tap still means the area.
        #expect(
            BodyMap.place(
                tappedPart: "body.thumb", side: "left", zoomedInto: leftArm, catalogue: catalogue)
                == leftHand)
        #expect(
            BodyMap.place(
                tappedPart: "body.thumb", side: "right", zoomedInto: leftHand,
                catalogue: catalogue)
                == BodyPlace(part: "body.area.hand", side: BodyPlace.right))
    }

    @Test func zoomedInATapMeansTheFinerPartAndANoseHasNoSide() {
        #expect(
            BodyMap.place(
                tappedPart: "body.thumb", side: "left", zoomedInto: leftHand,
                catalogue: catalogue) == leftThumb)
        let lowerFace = BodyPlace(part: "body.area.lower_face", side: BodyPlace.right)
        #expect(
            BodyMap.place(
                tappedPart: "body.nose", side: "right", zoomedInto: lowerFace,
                catalogue: catalogue) == BodyPlace(part: "body.nose"))
        #expect(
            BodyMap.place(
                tappedPart: "body.unknown", side: "left", zoomedInto: nil, catalogue: catalogue)
                == nil)
    }

    @Test func paintMarksTheAreaAndTonesTheFinerPartsWhenZoomed() {
        let tone: (String) -> Int = { $0 == "body.palm" ? 2 : 1 }
        func paint(_ part: String, _ side: String, _ places: [BodyPlace], _ zoom: BodyPlace?)
            -> BodyMap.Paint
        {
            BodyMap.paint(
                part: part, side: side, places: places, zoomedInto: zoom, catalogue: catalogue,
                tone: tone)
        }
        #expect(paint("body.palm", "left", [], nil) == .plain)
        #expect(paint("body.palm", "left", [leftHand], nil) == .marked)
        #expect(paint("body.palm", "left", [leftThumb], nil) == .marked)
        #expect(paint("body.palm", "right", [leftThumb], nil) == .plain)
        // Zoomed into the left hand: the thumb is marked, the palm has its tone, the rest fades.
        #expect(paint("body.thumb", "left", [leftThumb], leftHand) == .marked)
        #expect(paint("body.palm", "left", [leftThumb], leftHand) == .tone(2))
        #expect(paint("body.palm", "right", [leftThumb], leftHand) == .faded)
        #expect(paint("body.knee", "left", [leftThumb], leftHand) == .faded)
        // The whole area marked colours all its parts.
        #expect(paint("body.palm", "left", [leftHand], leftHand) == .marked)
    }

    // MARK: Spread

    @Test func theSpreadPathAddsUndoesAndLinks() {
        var spread = SeizureSpread.none
        spread = BodyMap.adding(leftHand, to: spread)
        spread = BodyMap.adding(leftHand, to: spread)
        spread = BodyMap.adding(leftArm, to: spread)
        #expect(spread.steps.map(\.place) == [leftHand, leftArm])
        #expect(spread.start == leftHand)
        spread.toWholeBody = true
        spread = BodyMap.linking(step: 1, to: "s1", in: spread)
        #expect(spread.steps[1].signId == "s1")
        #expect(BodyMap.linking(step: 5, to: "s1", in: spread) == spread)
        spread = BodyMap.undoing(spread)
        #expect(!spread.toWholeBody && spread.steps.count == 2)
        spread = BodyMap.undoing(spread)
        #expect(spread.steps.map(\.place) == [leftHand])
        spread = BodyMap.undoing(BodyMap.undoing(spread))
        #expect(spread.isEmpty)
    }

    // MARK: Same as last time, usual pattern

    @Test func sameAsLastTimeTakesTheLatestOtherSeizureThatGaveAPlace() {
        let seizures = [
            Self.seizure("a", at: 1_000, places: [leftThumb]),
            Self.seizure("b", at: 3_000, places: []),
            Self.seizure("c", at: 2_000, places: [rightLeg]),
            Self.seizure("d", at: 4_000, places: [leftArm], cancelled: true),
            Self.seizure("now", at: 5_000, places: [leftHand]),
        ]
        let last = BodyMap.lastTime(code: "symptom.x", in: seizures, excluding: "now")
        #expect(last?.places == [rightLeg])
        #expect(BodyMap.lastTime(code: "symptom.y", in: seizures, excluding: "now") == nil)
    }

    @Test func theUsualPatternIsSavedOnTheProfileAndAddsAMissingSymptom() {
        let profile = SeizureProfile(
            id: "p", name: "Left-Sided", signs: [SignItem(code: "symptom.x", phase: "seizure")],
            position: 0)
        #expect(BodyMap.usual(code: "symptom.x", phase: "seizure", in: profile) == nil)
        let saved = BodyMap.settingUsual(
            code: "symptom.x", phase: "seizure", places: [leftThumb], direction: nil, in: profile)
        #expect(
            BodyMap.usual(code: "symptom.x", phase: "seizure", in: saved)?.places == [leftThumb])
        let added = BodyMap.settingUsual(
            code: "symptom.y", phase: "aura", places: [], direction: BodyPlace.left, in: saved)
        #expect(added.signs.count == 2)
        #expect(BodyMap.usual(code: "symptom.y", phase: "aura", in: added)?.direction == "left")
    }

    // MARK: Counts

    @Test func countsRollUpToAreasOncePerSeizureWithSidesAndStart() {
        var spreading = Self.seizure("a", at: 1, places: [leftThumb, leftHand])
        spreading.spread = SeizureSpread(
            steps: [SpreadStep(place: leftThumb), SpreadStep(place: leftArm)], toWholeBody: true)
        let seizures = [
            spreading,
            Self.seizure("b", at: 2, places: [leftHand, rightLeg]),
            Self.seizure("c", at: 3, places: []),
            Self.seizure("d", at: 4, places: [rightLeg], cancelled: true),
            Self.seizure("e", at: 5, places: [BodyPlace(part: "body.future_part", side: "left")]),
        ]
        let counts = BodyMap.counts(seizures, catalogue: catalogue)
        #expect(counts.seizures == 4)
        #expect(counts.withPlaces == 3)
        #expect(counts.noted[leftHand] == 2)
        #expect(counts.noted[leftArm] == 1)
        #expect(counts.noted[rightLeg] == 1)
        // A code this version does not know is kept and counted, never dropped.
        #expect(counts.noted[BodyPlace(part: "body.future_part", side: "left")] == 1)
        #expect(counts.started == [leftHand: 1])
        #expect(counts.leftOnly == 2 && counts.bothSides == 1 && counts.rightOnly == 0)
        #expect(counts.wholeBody == 1)
        #expect(counts.highest == 2)
        #expect(counts.ranked.first?.place == leftHand)
        #expect(BodyMap.level(1, highest: 2) == 0.5)
        #expect(BodyMap.level(0, highest: 0) == 0)
    }

    static func seizure(
        _ id: String, at ms: Int, places: [BodyPlace], cancelled: Bool = false
    ) -> SeizureRecord {
        let entry = SymptomEntry(
            id: "\(id)-1", code: "symptom.x", places: places, moment: 0, order: 0,
            sincePrevious: SymptomOffset(json: nil), isFirst: true, phase: "seizure")
        return SeizureRecord(
            id: id,
            fields: [
                "phases": .object(["start": .object(["at": .int(ms), "source": .string("timed")])]),
                "symptoms": .array([entry.json]),
                "cancelled": .bool(cancelled),
            ])!
    }
}

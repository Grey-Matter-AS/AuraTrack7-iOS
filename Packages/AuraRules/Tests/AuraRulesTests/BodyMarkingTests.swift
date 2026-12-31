// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Testing

@testable import AuraRules

/// N8c: an area is a full answer; a finer part of it is a more precise one.
struct BodyMarkingTests {
    private let catalogue = try! Catalogue.bundled()
    private let leftHand = BodyPlace(part: "body.area.hand", side: BodyPlace.left)
    private let leftThumb = BodyPlace(part: "body.thumb", side: BodyPlace.left)
    private let rightThumb = BodyPlace(part: "body.thumb", side: BodyPlace.right)

    private func mark(_ places: [BodyPlace]) -> [BodyPlace] {
        places.reduce([]) { BodyMarking.marking($1, in: $0, catalogue: catalogue) }
    }

    @Test func aFinerPartReplacesItsAreaOnTheSameSide() {
        #expect(mark([leftHand, leftThumb]) == [leftThumb])
    }

    @Test func theOtherSideIsNotTouched() {
        #expect(mark([leftHand, rightThumb]) == [leftHand, rightThumb])
    }

    @Test func anAreaIsNotAddedOverAFinerPart() {
        #expect(mark([leftThumb, leftHand]) == [leftThumb])
        #expect(BodyMarking.isMarked(leftHand, in: [leftThumb], catalogue: catalogue))
    }

    @Test func unmarkingAnAreaUnmarksItsPartsOnThatSideOnly() {
        let places = [leftThumb, rightThumb, BodyPlace(part: "body.knee", side: BodyPlace.left)]
        #expect(
            BodyMarking.unmarking(leftHand, in: places, catalogue: catalogue)
                == [rightThumb, BodyPlace(part: "body.knee", side: BodyPlace.left)])
    }

    @Test func aGroupMarksItsAreasOnOneSide() throws {
        let arm = try #require(catalogue.bodyGroups.first { $0.code == "body_group.whole_arm" })
        let marked = BodyMarking.settingGroup(
            arm, side: BodyPlace.left, on: true, in: [leftThumb], catalogue: catalogue)
        #expect(marked == [leftThumb, BodyPlace(part: "body.area.arm", side: BodyPlace.left)])
        #expect(
            BodyMarking.settingGroup(
                arm, side: BodyPlace.left, on: false, in: marked, catalogue: catalogue
            ).isEmpty)
    }

    @Test func placesRollUpToTheirAreasOnce() {
        let places = [
            leftThumb, BodyPlace(part: "body.palm", side: BodyPlace.left),
            BodyPlace(part: "body.upper_lip", side: BodyPlace.left),
            BodyPlace(part: "body.whole_body"),
        ]
        #expect(
            BodyMarking.areas(places, catalogue: catalogue) == [
                leftHand, BodyPlace(part: "body.area.lower_face", side: BodyPlace.left),
                BodyPlace(part: "body.whole_body"),
            ])
    }
}

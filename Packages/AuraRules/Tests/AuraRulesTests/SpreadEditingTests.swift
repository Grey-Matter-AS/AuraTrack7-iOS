// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Testing

@testable import AuraRules

/// N8c: the editor keeps places, direction and the spread path, and a profile brings its usual
/// pattern.
struct SpreadEditingTests {
    private let catalogue = try! Catalogue.bundled()
    private let thumb = BodyPlace(part: "body.thumb", side: BodyPlace.left)
    private let forearm = BodyPlace(part: "body.forearm", side: BodyPlace.left)

    @Test func placesAndDirectionAreSavedOnTheSymptom() {
        let items = [
            DraftItem(id: "a", code: "symptom.x", phase: "seizure", places: [thumb, forearm]),
            DraftItem(
                id: "b", code: "symptom.eyes.eyes_pulled_to_side", phase: "seizure",
                direction: BodyPlace.left),
        ]
        let entries = SeizureEditing.entries(items)
        #expect(entries[0].places == [thumb, forearm])
        #expect(entries[1].direction == BodyPlace.left)
    }

    @Test func aChangedPathIsInThePatchAndABrokenLinkIsDropped() {
        let before = SeizureDraft(
            items: [DraftItem(id: "s1", code: "symptom.x", phase: "seizure")])
        var now = before
        now.spread = SeizureSpread(
            steps: [
                SpreadStep(place: thumb, signId: "s1"), SpreadStep(place: forearm, signId: "gone"),
            ], toWholeBody: true)
        let patch = SeizureEditing.patch(before: before, now: now, originalFindings: [])
        let saved = SeizureSpread(json: patch["spread"])
        #expect(saved.steps.map(\.signId) == ["s1", nil])
        #expect(saved.toWholeBody)
        #expect(
            SeizureEditing.patch(before: before, now: before, originalFindings: [])["spread"] == nil
        )
    }

    @Test func aProfileBringsItsPlacesAndItsPath() {
        let usual = SeizureProfile(
            id: "p1", name: "Left-Sided",
            signs: [
                SignItem(code: "symptom.x", phase: "seizure", places: [thumb])
            ], spread: SeizureSpread(steps: [SpreadStep(place: thumb)]), position: 0)
        var counter = 0
        let next = SeizureEditing.choosingProfile(
            SeizureDraft(), to: usual, profiles: [usual], catalogue: catalogue,
            newId: {
                counter += 1
                return "new\(counter)"
            })
        #expect(next.items.first?.places == [thumb])
        #expect(next.spread.start == thumb)
    }

    @Test func aPathEnteredByHandIsNotReplacedByAProfile() {
        let usual = SeizureProfile(
            id: "p1", name: "Left-Sided", spread: SeizureSpread(steps: [SpreadStep(place: thumb)]),
            position: 0)
        var draft = SeizureDraft()
        draft.spread = SeizureSpread(steps: [SpreadStep(place: forearm)])
        let next = SeizureEditing.choosingProfile(
            draft, to: usual, profiles: [usual], catalogue: catalogue, newId: { "new" })
        #expect(next.spread.start == forearm)
    }
}

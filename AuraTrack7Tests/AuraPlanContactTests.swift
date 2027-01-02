// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation
import Testing

@testable import AuraKit

/// N16d stage 6 (D-35): emergency plan contacts chosen from the Care Circle. Fake data only.
@MainActor
struct AuraPlanContactTests {
    private func setContacts(_ app: AuraAppModel, _ contacts: [EmergencyPlanContent.Contact])
        async
    {
        #expect(await app.setSetting("planContacts", .array(contacts.map(\.json))))
    }

    /// Story 9: a Caregiver chosen from the Care Circle changes their number on the Care Circle
    /// page; the plan calls the new number without being changed.
    @Test func aCaregiverContactShowsTheirNewNumber() async throws {
        let app = await AuraAppModel.ready(seeded: false)
        let careCircle = try #require(app.careCircle)
        #expect(
            await careCircle.addCaregiver(
                name: "Dad Example", phone: "+47 400 00 001", caringFor: [],
                usesThisDevice: true) == nil)
        let dad = try #require(careCircle.knownCaregivers.first?.id)
        let choice = try #require(app.circleContactChoices.first)
        #expect(choice.caregiverId == dad)
        #expect(choice.phone == "+47 400 00 001")
        await setContacts(app, [choice])
        #expect(app.circleContactChoices.isEmpty)

        #expect(
            await careCircle.updateCaregiver(dad, name: "Dad Example", phone: "+47 400 00 002")
                == nil)
        #expect(app.planContacts.first?.phone == "+47 400 00 002")
        #expect(app.planContent.contacts.first?.phone == "+47 400 00 001")
        #expect(app.note(for: try #require(app.planContent.contacts.first)) == .alerted)
    }

    /// A Caregiver who leaves the Care Circle: the plan keeps the last name and number, and says
    /// they get no automatic alerts.
    @Test func aCaregiverNoLongerInTheCircleKeepsTheCopy() async throws {
        let app = await AuraAppModel.ready(seeded: false)
        let gone = EmergencyPlanContent.Contact(
            name: "Aunt Example", phone: "+47 400 00 003", caregiverId: "no-longer-here")
        await setContacts(app, [gone])
        #expect(app.planContacts == [gone])
        #expect(app.note(for: gone) == .leftCircle)
    }

    /// Story 11: someone without the app (a copied contact, or a Caregiver with no device in
    /// the circle) is called, but gets no automatic alerts.
    @Test func aContactWithoutTheAppIsMarked() async throws {
        let app = await AuraAppModel.ready(seeded: false)
        let careCircle = try #require(app.careCircle)
        let copied = EmergencyPlanContent.Contact(name: "Gran Example", phone: "+47 400 00 004")
        #expect(app.note(for: copied) == .noApp)
        #expect(
            await careCircle.addCaregiver(
                name: "Neighbour Example", phone: "+47 400 00 005", caringFor: [],
                usesThisDevice: false) == nil)
        let neighbour = try #require(app.circleContactChoices.first)
        #expect(app.note(for: neighbour) == .noApp)
    }

    /// A Caregiver without a phone is not offered as a plan contact.
    @Test func aCaregiverWithoutAPhoneIsNotOffered() async throws {
        let app = await AuraAppModel.ready(seeded: false)
        let careCircle = try #require(app.careCircle)
        #expect(
            await careCircle.addCaregiver(
                name: "Uncle Example", caringFor: [], usesThisDevice: true) == nil)
        let uncle = try #require(careCircle.knownCaregivers.first { $0.name == "Uncle Example" })
        #expect(careCircle.caregiverPhones[uncle.id, default: ""].isEmpty)
        #expect(!app.circleContactChoices.contains { $0.caregiverId == uncle.id })
    }
}

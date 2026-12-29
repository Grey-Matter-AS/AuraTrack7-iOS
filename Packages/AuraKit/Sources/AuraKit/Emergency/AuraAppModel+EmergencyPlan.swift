// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

#if os(iOS)
    extension AuraAppModel {
        /// The person's emergency plan content (rules.md#emergency-plan-content).
        var planContent: EmergencyPlanContent { settings.planContent }

        /// Active rescue medications marked for the emergency screen.
        var emergencyMedications: [Medication] {
            medications.filter { $0.active && $0.isRescue && $0.showInEmergency }
        }

        /// The number to call and whether it is the region's. During a trip, the trip country's
        /// number: a number typed in the plan is for home (rules.md#trips 4).
        var emergencyNumber: (number: String, fromRegion: Bool) {
            if let trip = currentTrip {
                return (TripRules.number(country: trip.country).number, true)
            }
            return planContent.number(region: Locale.current.region?.identifier)
        }

        /// During a trip: the country's name, whether its number is listed, and whether 112 also
        /// works there. Nil at home.
        var emergencyAbroad: (country: String, listed: Bool, also112: Bool)? {
            guard let trip = currentTrip else { return nil }
            let number = TripRules.number(country: trip.country)
            return (Self.countryName(trip.country), number.listed, number.also112)
        }

        /// The contacts to show: those chosen for the plan, else the person's older typed
        /// emergency contact (never deleted, rules.md#emergency-plan-content 3).
        var planContacts: [EmergencyPlanContent.Contact] {
            let chosen = planContent.contacts
            if !chosen.isEmpty { return chosen }
            guard let person = patient, !person.emergencyPhone.isEmpty else { return [] }
            let name =
                person.emergencyContact.isEmpty ? person.emergencyPhone : person.emergencyContact
            return [.init(name: name, phone: person.emergencyPhone)]
        }

        /// The caregiver, shown with the contacts when a phone number is there.
        var planCaregiver: EmergencyPlanContent.Contact? {
            let phone = settings.string("carerPhone")
            guard !phone.isEmpty, !settings.bool("carerIsContact") else { return nil }
            let name = settings.string("carerName")
            return .init(name: name.isEmpty ? phone : name, phone: phone)
        }

        /// The plan as text for the Lock Screen, only when this device shows it (D-26).
        var lockScreenText: String? {
            guard settings.bool("planOnLockScreen") else { return nil }
            return AuraEmergencyText.text(
                content: planContent, medications: emergencyMedications.map(\.name),
                number: emergencyNumber.number)
        }

        /// The Live Activity's short card.
        var lockScreenCard: String? { lockScreenText.map(AuraEmergencyText.card) }

        /// Keeps the locked side's copy (alert time, the Lock Screen text) current.
        func publishLockedStart() {
            guard let lockedStart else { return }
            try? lockedStart.publish(
                enabled: true, patientId: patientId, alertMinutes: plan.alertMinutes,
                recordedBy: recordedBy, lockScreenText: lockScreenText)
        }
    }
#endif

/// The plan as plain text, for a notification and the Live Activity. Only what the family typed,
/// the medication names and the number; nothing added.
enum AuraEmergencyText {
    static func text(content: EmergencyPlanContent, medications: [String], number: String) -> String
    {
        var lines: [String] = []
        let firstAid = content.firstAid.trimmingCharacters(in: .whitespacesAndNewlines)
        if !firstAid.isEmpty { lines.append(firstAid) }
        if !medications.isEmpty {
            let names = medications.joined(separator: ", ")
            lines.append(String(localized: "Rescue medication: \(names)."))
        }
        let rescue = content.rescueInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rescue.isEmpty { lines.append(rescue) }
        let call = content.callWhen.trimmingCharacters(in: .whitespacesAndNewlines)
        if !call.isEmpty { lines.append(call) }
        lines.append(String(localized: "Emergency number: \(number)."))
        return lines.joined(separator: "\n")
    }

    /// At most about four short lines: the Live Activity has little room.
    static func card(_ text: String) -> String {
        text.count <= 220 ? text : String(text.prefix(217)) + "…"
    }
}

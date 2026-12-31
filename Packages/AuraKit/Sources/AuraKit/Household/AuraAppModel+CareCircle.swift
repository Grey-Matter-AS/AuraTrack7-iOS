// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import Foundation

    /// One answer to "Who uses this device?" (first-launch review, 2026-12-31): outside a Care
    /// Circle it is the device setting `selfPatient`; inside, the signed person links. Making a
    /// circle takes the setting's answer, leaving one writes it back.
    extension AuraAppModel {
        /// The person who uses this device themselves, as known outside a Care Circle.
        var selfPatientOutsideCircle: String? {
            let id = settings.string("selfPatient")
            return patients.contains { $0.id == id } ? id : nil
        }

        /// Right after this device made a Care Circle: the person the wizard said uses it becomes
        /// its person. Returns whether this device now has its people.
        @discardableResult
        func carryWhoUsesIntoCircle() async -> Bool {
            guard let household, household.sharesInHousehold else { return false }
            if !household.myPeople.isEmpty { return true }
            guard let person = selfPatientOutsideCircle else { return false }
            return await household.useThisDevice(for: person) == nil
        }

        /// Leaves the Care Circle; the patient who used this device stays its person outside it.
        func leaveCareCircle() async {
            guard let household else { return }
            let mine = household.myPeople
            let own = patients.first { mine.contains($0.id) }?.id ?? ""
            await household.leave()
            await setSetting("selfPatient", .string(own))
        }
    }
#endif

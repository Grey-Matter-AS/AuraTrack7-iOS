// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraSync
    import Foundation

    /// There is always a Care Circle (D-35). Leaving one starts this device's own at once, with the
    /// same people using it and the same care for the people it held, so Belongs To is unchanged.
    extension AuraAppModel {
        /// Leaves the Care Circle. The new circle of this device alone keeps who used it (its own
        /// patient, or its Caregivers) and who cares for the patients it holds, where those people
        /// are still on this device.
        func leaveCareCircle() async {
            guard let household else { return }
            let mine = household.myPeople
            let held = Set(patients.map(\.id))
            var cares: [String: CareState] = [:]
            for id in held { if let state = household.care(of: id) { cares[id] = state } }
            let known = Set(household.knownCaregivers.map(\.id))
            await household.leave()
            guard household.phase == .member else { return }
            for person in mine.sorted() where held.contains(person) || known.contains(person) {
                _ = await household.useThisDevice(for: person)
            }
            for (patient, state) in cares.sorted(by: { $0.key < $1.key }) {
                let caregivers = state.caregivers.filter { known.contains($0) || held.contains($0) }
                guard mine.contains(patient) || !mine.isDisjoint(with: caregivers) else { continue }
                _ = await household.setUpCare(
                    for: patient, canConsent: state.canConsent, caregivers: caregivers)
            }
            await refresh()
        }
    }
#endif

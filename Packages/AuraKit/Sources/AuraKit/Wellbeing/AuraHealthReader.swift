// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import Foundation
    import HealthKit

    /// Apple Health on the iPhone, read only (N12d D5, rules.md#wellbeing 8): today's latest State
    /// of Mind and whether today is a period day (Cycle Tracking). Nothing is ever written. Used
    /// only in the check-in of the person this iPhone's Health belongs to; without permission or
    /// data, everything is typed by hand.
    enum AuraHealthReader {
        /// What Health has for today.
        struct Today: Sendable, Equatable {
            /// The latest State of Mind's valence, −1 to 1.
            var valence: Double?
            /// A menstrual flow sample today (not "none").
            var periodToday = false
        }

        static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

        private static var readTypes: Set<HKObjectType> {
            [HKObjectType.stateOfMindType(), HKCategoryType(.menstrualFlow)]
        }

        /// nil not asked yet; true asked; false when Health is not on this device. iOS never says
        /// whether reading was allowed, only whether it was asked.
        static func state() async -> Bool? {
            guard isAvailable else { return false }
            let status = try? await HKHealthStore().statusForAuthorizationRequest(
                toShare: [], read: readTypes)
            switch status {
            case .unnecessary?: return true
            case .shouldRequest?: return nil
            default: return false
            }
        }

        /// Asks to read State of Mind and Cycle Tracking; never to write.
        static func request() async {
            guard isAvailable else { return }
            try? await HKHealthStore().requestAuthorization(toShare: [], read: readTypes)
        }

        /// Today's values, from the start of the local day to now. Empty when refused.
        static func today(now: Date = .now) async -> Today {
            guard isAvailable else { return Today() }
            let store = HKHealthStore()
            let start = Calendar.current.startOfDay(for: now)
            let window = HKQuery.predicateForSamples(withStart: start, end: now)
            var today = Today()
            let mind = HKSampleQueryDescriptor(
                predicates: [.stateOfMind(window)],
                sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
            if let latest = try? await mind.result(for: store).first {
                today.valence = latest.valence
            }
            let flow = HKSampleQueryDescriptor(
                predicates: [
                    .categorySample(type: HKCategoryType(.menstrualFlow), predicate: window)
                ],
                sortDescriptors: [], limit: HKObjectQueryNoLimit)
            if let samples = try? await flow.result(for: store) {
                today.periodToday = samples.contains {
                    $0.value != HKCategoryValueVaginalBleeding.none.rawValue
                }
            }
            return today
        }
    }
#endif

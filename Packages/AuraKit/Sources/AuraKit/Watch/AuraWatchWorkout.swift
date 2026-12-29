// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import Foundation
    import HealthKit

    /// The Watch's workout session (D-28): it keeps the app running with the screen off and gives
    /// heart rate during a recording or monitoring. No workout builder is used, so no workout is
    /// saved; watchOS itself may save energy samples while a session runs. Without permission, a
    /// recording works as before, without heart rate.
    @MainActor
    final class AuraWatchWorkout: NSObject, HKWorkoutSessionDelegate {
        static let shared = AuraWatchWorkout()

        private let store = HKHealthStore()
        private var session: HKWorkoutSession?
        private var query: HKAnchoredObjectQuery?
        /// Who uses the session now; it ends when the last one stops.
        private var users: Set<String> = []
        private var listeners: [String: (Date, Double) -> Void] = [:]

        var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

        /// Asks once: share workouts (the session), read heart rate. Never asked during a recording's
        /// first moments: the recording starts first, the question can wait.
        func requestPermission() async -> Bool {
            guard isAvailable else { return false }
            let heartRate = HKQuantityType(.heartRate)
            do {
                try await store.requestAuthorization(
                    toShare: [HKObjectType.workoutType()], read: [heartRate])
                return true
            } catch {
                return false
            }
        }

        /// Starts the session (or joins the running one) for `user`; `onHeartRate` gets each reading.
        func begin(_ user: String, onHeartRate: @escaping (Date, Double) -> Void) async {
            listeners[user] = onHeartRate
            users.insert(user)
            guard session == nil, isAvailable,
                store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
            else { return }
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .other
            configuration.locationType = .unknown
            do {
                let made = try HKWorkoutSession(healthStore: store, configuration: configuration)
                made.delegate = self
                session = made
                let start = Date()
                made.startActivity(with: start)
                startHeartRate(from: start)
            } catch {
                session = nil
            }
        }

        func end(_ user: String) {
            users.remove(user)
            listeners[user] = nil
            guard users.isEmpty else { return }
            if let query { store.stop(query) }
            query = nil
            session?.end()
            session = nil
        }

        private func startHeartRate(from start: Date) {
            let type = HKQuantityType(.heartRate)
            let predicate = HKQuery.predicateForSamples(
                withStart: start.addingTimeInterval(-120), end: nil, options: [])
            let handler:
                @Sendable (
                    HKAnchoredObjectQuery, [HKSample]?, [HKDeletedObject]?, HKQueryAnchor?,
                    (any Error)?
                ) -> Void = {
                    _, samples, _, _, _ in
                    let readings = (samples as? [HKQuantitySample] ?? []).map {
                        (
                            $0.endDate,
                            $0.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
                        )
                    }
                    guard !readings.isEmpty else { return }
                    Task { @MainActor in
                        for (date, bpm) in readings {
                            for listener in AuraWatchWorkout.shared.listeners.values {
                                listener(date, bpm)
                            }
                        }
                    }
                }
            let made = HKAnchoredObjectQuery(
                type: type, predicate: predicate, anchor: nil, limit: HKObjectQueryNoLimit,
                resultsHandler: handler)
            made.updateHandler = handler
            query = made
            store.execute(made)
        }

        // MARK: HKWorkoutSessionDelegate

        nonisolated func workoutSession(
            _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
            from fromState: HKWorkoutSessionState, date: Date
        ) {}

        nonisolated func workoutSession(
            _ workoutSession: HKWorkoutSession, didFailWithError error: any Error
        ) {
            Task { @MainActor in
                AuraWatchWorkout.shared.session = nil
            }
        }
    }
#endif

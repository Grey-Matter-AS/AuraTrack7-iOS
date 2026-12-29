// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import UserNotifications

    /// Trips on the travel card (N12.15, docs/spec/rules.md#trips).
    extension AuraAppModel {
        static let tripReminderPrefix = "aura.trip."

        /// Today on the iPhone's calendar.
        var today: String { LocalDates.dateKey(ms: currentMs, zone: .current) }

        /// The trip covering today (rule 2), if any.
        var currentTrip: Trip? { TripRules.current(trips, today: today) }

        /// The travel card's parts: the plan's "what to do", rescue medication and "when to call",
        /// with headings in the app's language. Empty parts are left out.
        var travelCardParts: [TripRules.PlanPart] {
            let content = planContent
            var parts: [TripRules.PlanPart] = []
            let firstAid = content.firstAid.trimmingCharacters(in: .whitespacesAndNewlines)
            if !firstAid.isEmpty {
                parts.append(
                    .init(id: "firstAid", title: String(localized: "What to Do"), text: firstAid))
            }
            var rescue = emergencyMedications.map(\.name).joined(separator: ", ")
            let instructions = content.rescueInstructions.trimmingCharacters(
                in: .whitespacesAndNewlines)
            if !instructions.isEmpty {
                rescue = rescue.isEmpty ? instructions : rescue + "\n" + instructions
            }
            if !rescue.isEmpty {
                parts.append(
                    .init(id: "rescue", title: String(localized: "Rescue Medication"), text: rescue)
                )
            }
            let call = content.callWhen.trimmingCharacters(in: .whitespacesAndNewlines)
            if !call.isEmpty {
                parts.append(
                    .init(
                        id: "callWhen", title: String(localized: "When to Call an Ambulance"),
                        text: call))
            }
            return parts
        }

        /// The country's main language code as the iPhone knows it (`ES` → `es`).
        static func mainLanguage(of country: String) -> String {
            let likely = Locale.Language(identifier: "und-\(country)").maximalIdentifier
            return Locale.Language(identifier: likely).languageCode?.identifier ?? ""
        }

        /// The trip's language code: its own, else the country's main language (rule 1).
        func tripLanguage(_ trip: Trip) -> String {
            trip.language.isEmpty ? Self.mainLanguage(of: trip.country) : trip.language
        }

        /// The country's name in the app's language.
        static func countryName(_ code: String) -> String {
            Locale.current.localizedString(forRegionCode: code) ?? code
        }

        /// Whether the trip's kept translation matches the plan now (rule 6).
        func tripIsReady(_ trip: Trip) -> Bool {
            TripRules.isCurrent(
                trip.translation, language: tripLanguage(trip), parts: travelCardParts)
        }

        // MARK: Changes

        /// A new trip for this person. Throws `TripError` when its values are not allowed.
        @discardableResult
        func addTrip(country: String, firstDay: String, lastDay: String, language: String)
            async throws -> Trip
        {
            guard let store = recordStore, !patientId.isEmpty else {
                throw TripError.notAllowed(.country)
            }
            let trip = try await store.addTrip(
                patientId: patientId, country: country, firstDay: firstDay, lastDay: lastDay,
                language: language, nowMs: currentMs)
            await refreshTrips()
            return trip
        }

        func changeTrip(
            _ trip: Trip, country: String, firstDay: String, lastDay: String, language: String
        ) async throws {
            guard let store = recordStore else { throw TripError.notAllowed(.country) }
            try await store.changeTrip(
                trip, country: country, firstDay: firstDay, lastDay: lastDay, language: language)
            await refreshTrips()
        }

        /// Deletes a trip (a tombstone, so it also goes from the other devices) and its reminder.
        func deleteTrip(_ id: String) async {
            guard let store = recordStore else { return }
            try? await store.delete(type: Trip.type, id: id)
            if remindersEnabled {
                UNUserNotificationCenter.current().removePendingNotificationRequests(
                    withIdentifiers: [Self.tripReminderPrefix + id])
            }
            await refreshTrips()
        }

        /// Keeps the travel card made for this trip, so it opens without a signal.
        @discardableResult
        func saveTripTranslation(_ id: String, _ translation: TripTranslation) async -> Bool {
            guard let store = recordStore else { return false }
            do {
                try await store.setTripTranslation(id, translation)
            } catch {
                return false
            }
            await refreshTrips()
            return true
        }

        func trip(_ id: String) -> Trip? { trips.first { $0.id == id } }

        private func refreshTrips() async {
            guard let store = recordStore else { return }
            trips = await store.trips(patientId: patientId)
            unreadableTrips = await store.unreadableTrips(patientId: patientId)
            await rescheduleTripReminders()
            // The Lock Screen's copy carries the number to call, which follows the trip.
            publishLockedStart()
        }

        // MARK: The reminder (rule 7)

        /// One notification per upcoming trip of this person, 10:00 three days before. Another
        /// person's reminders are left as they were; a deleted trip's reminder goes.
        func rescheduleTripReminders() async {
            guard remindersEnabled, let store = recordStore else { return }
            let center = UNUserNotificationCenter.current()
            let existing = Set(await store.records(ofType: Trip.type).map(\.id))
            let mine = Set(trips.map(\.id))
            let pending = await center.pendingNotificationRequests().map(\.identifier)
                .filter { $0.hasPrefix(Self.tripReminderPrefix) }
            let stale = pending.filter { identifier in
                let id = String(identifier.dropFirst(Self.tripReminderPrefix.count))
                return mine.contains(id) || !existing.contains(id)
            }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            for trip in trips {
                guard let at = TripRules.reminderAt(trip, nowMs: currentMs, zone: .current)
                else { continue }
                let country = Self.countryName(trip.country)
                let content = UNMutableNotificationContent()
                content.title =
                    tripIsReady(trip)
                    ? String(localized: "Your travel card for \(country) is ready.")
                    : String(localized: "Your travel card for \(country) needs the internet once.")
                content.body = String(localized: "Open AuraTrack7 before you leave.")
                content.sound = .default
                let parts = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute],
                    from: Date(timeIntervalSince1970: Double(at) / 1000))
                try? await center.add(
                    UNNotificationRequest(
                        identifier: Self.tripReminderPrefix + trip.id, content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                    ))
            }
        }

        // MARK: Audit

        /// For the audit and the previews: a trip now, one coming and one past, and a plan to
        /// translate. Fake.
        func seedTripsPreview() async {
            guard trips.isEmpty else { return }
            _ = await setSetting("planFirstAid", .string("Turn on the side. Time the seizure."))
            _ = await setSetting("planCallWhen", .string("After 5 minutes, or if hurt."))
            let day = today
            func shifted(_ days: Int) -> String {
                LocalDates.addingDays(days, to: day, zone: .current) ?? day
            }
            _ = try? await addTrip(
                country: "ES", firstDay: shifted(-2), lastDay: shifted(5), language: "es")
            _ = try? await addTrip(
                country: "JP", firstDay: shifted(30), lastDay: shifted(44), language: "ja")
            _ = try? await addTrip(
                country: "FR", firstDay: shifted(-60), lastDay: shifted(-55), language: "fr")
        }
    }
#endif

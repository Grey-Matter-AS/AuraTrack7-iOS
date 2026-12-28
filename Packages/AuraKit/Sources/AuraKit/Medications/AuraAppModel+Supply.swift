// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import UserNotifications

    /// Medication supply (N11b, docs/spec/rules.md#medication-supply): the amount left from the
    /// boxes and counts and the doses marked taken, days left, running low and its reminder.
    extension AuraAppModel {
        static let supplyReminderId = "aura.supply.low"

        func supplyEntries(of medicationId: String) -> [MedicationSupply] {
            supplyEntries.filter { $0.medicationId == medicationId }
        }

        func supplyState(_ medication: Medication) -> SupplyRules.State? {
            SupplyRules.state(medication: medication, entries: supplyEntries, logs: doseLogs)
        }

        var supplyReminderDays: Int { settings.int("supplyReminderDays") }

        func isLow(_ medication: Medication) -> Bool {
            guard medication.active, let state = supplyState(medication) else { return false }
            return state.needsCount || SupplyRules.isLow(state, reminderDays: supplyReminderDays)
        }

        /// Active medications running low or needing a count, for Home.
        var lowSupply: [Medication] { medications.filter(isLow) }

        /// The last entry's piece and strength: what a new box most likely is.
        func lastSupplyShape(_ medication: Medication) -> MedicationSupply? {
            supplyEntries(of: medication.id).last
        }

        /// Adds entries at once (several boxes, an opened one), so the supply never shows half
        /// of them. On a failure the ones already written are deleted again.
        func addSupply(_ entries: [MedicationSupply]) async -> Bool {
            guard let store = recordStore, !entries.isEmpty else { return false }
            var written: [String] = []
            do {
                for var entry in entries {
                    entry.patientId = patientId
                    written.append(try await store.addSupply(entry))
                }
            } catch {
                for id in written { try? await store.deleteSupply(id: id) }
                return false
            }
            await refresh()
            return true
        }

        /// An entry changed for a mistake: shown in the change log like any record.
        func editSupply(_ entry: MedicationSupply) async -> Bool {
            guard let store = recordStore else { return false }
            do {
                try await store.editSupply(entry)
            } catch {
                return false
            }
            await refresh()
            return true
        }

        func deleteSupply(_ id: String) async -> Bool {
            guard let store = recordStore else { return false }
            do {
                try await store.deleteSupply(id: id)
            } catch {
                return false
            }
            await refresh()
            return true
        }

        /// One notification for the earliest medication to run low, naming none (rules.md
        /// #medication-supply 8). Worked out again after every change.
        func rescheduleSupplyReminder() async {
            guard remindersEnabled else { return }
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [Self.supplyReminderId])
            let days = supplyReminderDays
            let next = medications.filter(\.active).compactMap { medication -> Int64? in
                guard let state = supplyState(medication) else { return nil }
                return SupplyRules.reminderAt(
                    state, reminderDays: days, nowMs: currentMs, zone: .current)
            }.min()
            guard let next else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "A medication is running low.")
            content.body = String(localized: "Open AuraTrack7 to see which.")
            content.sound = .default
            let date = Date(timeIntervalSince1970: Double(next) / 1000)
            let parts = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(
                UNNotificationRequest(
                    identifier: Self.supplyReminderId, content: content, trigger: trigger))
        }

        /// For the audit: 3 unopened boxes of 100 and an opened one with 50 left, then a count
        /// of 320 three days later. Fake.
        func seedSupplyPreview(medicationId: String) async {
            let day: Int64 = 86_400_000
            let now = currentMs
            func entry(_ kind: String, _ atMs: Int64, _ count: Double) -> MedicationSupply {
                MedicationSupply(
                    medicationId: medicationId, kind: kind, atMs: atMs, count: count,
                    strength: 500, strengthUnit: "mg")
            }
            _ = await addSupply(
                [100, 100, 100].map { entry("box", now - 6 * day, $0) }
                    + [entry("box", now - 6 * day, 50)])
            _ = await addSupply([entry("count", now - 3 * day, 320)])
        }
    }

    /// The supply's words: pieces with ¼, ½ and ¾, and the piece's name.
    enum AuraSupplyText {
        static let pieces = ["tablet", "capsule", "sachet", "ml", "piece"]

        /// 0.5 → "½", 1.25 → "1¼", otherwise up to 2 decimals.
        static func amount(_ value: Double) -> String {
            let whole = value.rounded(.towardZero)
            let rest = abs(value - whole)
            let fractions: [(Double, String)] = [(0.25, "¼"), (0.5, "½"), (0.75, "¾")]
            if let match = fractions.first(where: { abs($0.0 - rest) < 0.001 }) {
                let sign = value < 0 ? "-" : ""
                return whole == 0 ? sign + match.1 : "\(Int(whole))\(match.1)"
            }
            return value.formatted(.number.precision(.fractionLength(0...2)))
        }

        /// "½ tablet", "97 tablets", "300 ml".
        static func pieces(_ value: Double, piece: String) -> String {
            let number = amount(value)
            let one = abs(value) <= 1
            switch piece {
            case "tablet":
                return one
                    ? String(localized: "\(number) tablet") : String(localized: "\(number) tablets")
            case "capsule":
                return one
                    ? String(localized: "\(number) capsule")
                    : String(localized: "\(number) capsules")
            case "sachet":
                return one
                    ? String(localized: "\(number) sachet") : String(localized: "\(number) sachets")
            case "ml":
                return String(localized: "\(number) ml")
            default:
                return one
                    ? String(localized: "\(number) piece") : String(localized: "\(number) pieces")
            }
        }

        static func pieceName(_ piece: String) -> String {
            switch piece {
            case "tablet": String(localized: "Tablets")
            case "capsule": String(localized: "Capsules")
            case "sachet": String(localized: "Sachets")
            case "ml": String(localized: "Liquid (ml)")
            default: String(localized: "Other")
            }
        }
    }
#endif

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import CryptoKit
    import Foundation
    import SwiftUI
    import UserNotifications

    #if canImport(AlarmKit)
        import AlarmKit
    #endif

    /// How dose reminders reach the person: a notification with the usual sound, or an alarm that
    /// rings through silent mode and Focus (AlarmKit). A device choice: a carer's phone may want an
    /// alarm where the person's does not.
    public enum AuraReminderStyle: String, CaseIterable, Sendable {
        case notification, alarm
    }

    /// The medicine settings of this device until Settings comes (N12); device settings, as in
    /// the PWA (F-605).
    enum AuraMedicationPreferences {
        private static let assumeKey = "aura.meds.assumeDosesTaken"
        private static let sinceKey = "aura.meds.assumeDosesTakenSince"
        private static let remindersKey = "aura.meds.doseReminders"
        private static let styleKey = "aura.meds.reminderStyle"
        private static let alarmsKey = "aura.meds.alarmIds"

        static var assumeDosesTaken: Bool {
            get { UserDefaults.standard.bool(forKey: assumeKey) }
            set { UserDefaults.standard.set(newValue, forKey: assumeKey) }
        }

        /// The local day "assume doses taken" was turned on; back-filling never goes before it.
        static var assumeSince: String? {
            get { UserDefaults.standard.string(forKey: sinceKey) }
            set { UserDefaults.standard.set(newValue, forKey: sinceKey) }
        }

        static var doseReminders: Bool {
            get { UserDefaults.standard.bool(forKey: remindersKey) }
            set { UserDefaults.standard.set(newValue, forKey: remindersKey) }
        }

        static var reminderStyle: AuraReminderStyle {
            get {
                UserDefaults.standard.string(forKey: styleKey).flatMap(AuraReminderStyle.init)
                    ?? .notification
            }
            set { UserDefaults.standard.set(newValue.rawValue, forKey: styleKey) }
        }

        /// The dose alarms scheduled now, so the next refill can cancel exactly those.
        static var alarmIds: [String] {
            get { UserDefaults.standard.stringArray(forKey: alarmsKey) ?? [] }
            set { UserDefaults.standard.set(newValue, forKey: alarmsKey) }
        }
    }

    /// What a dose reminder carries: which person, day and time, and which medicines. No names.
    struct AuraDoseReminderPayload: Sendable, Equatable {
        var patientId: String
        var day: String
        var time: String
        var slotMs: Int64
        var medicationIds: [String]

        init(_ reminder: DoseReminder) {
            patientId = reminder.patientId
            day = reminder.day
            time = reminder.time
            slotMs = reminder.slotMs
            medicationIds = reminder.medicationIds
        }

        init?(userInfo: [AnyHashable: Any]) {
            guard let patientId = userInfo["patientId"] as? String,
                let day = userInfo["day"] as? String, let time = userInfo["time"] as? String,
                let slot = userInfo["slotMs"] as? NSNumber,
                let ids = userInfo["medicationIds"] as? [String]
            else { return nil }
            self.patientId = patientId
            self.day = day
            self.time = time
            self.slotMs = slot.int64Value
            self.medicationIds = ids
        }

        var userInfo: [String: Any] {
            [
                "patientId": patientId, "day": day, "time": time,
                "slotMs": NSNumber(value: slotMs), "medicationIds": medicationIds,
            ]
        }

        var id: String { "\(patientId)|\(day)|\(time)" }
    }

    /// Dose reminders as local notifications, and as alarms when the person chose them
    /// (docs/spec/rules.md#dose-reminders, X-110, X-702). Rolling: worked out again on opening the
    /// app and after every change.
    enum AuraDoseReminderScheduler {
        static let prefix = "aura.dose."
        static let snoozePrefix = "aura.dose.snooze."
        static let category = "aura.dose"
        static let snoozedCategory = "aura.dose.snoozed"
        static let takenAction = "aura.dose.taken"
        static let snoozeAction = "aura.dose.snooze"
        /// iOS keeps 64 pending notifications per app; these stay free for the recording.
        static let keptFree = 8

        /// Taken needs the phone unlocked; Snooze does not open the app.
        static func registerCategories() {
            let taken = UNNotificationAction(
                identifier: takenAction, title: String(localized: "Taken"),
                options: [.authenticationRequired])
            let snooze = UNNotificationAction(
                identifier: snoozeAction, title: String(localized: "Snooze 10 Minutes"),
                options: [])
            UNUserNotificationCenter.current().setNotificationCategories([
                UNNotificationCategory(
                    identifier: category, actions: [taken, snooze], intentIdentifiers: []),
                UNNotificationCategory(
                    identifier: snoozedCategory, actions: [taken], intentIdentifiers: []),
            ])
        }

        /// "A dose is due at 08:00." No medicine is named outside the app.
        static func text(time: String, count: Int) -> String {
            count == 1
                ? String(localized: "A dose is due at \(time).")
                : String(localized: "\(count) doses are due at \(time).")
        }

        static func content(_ payload: AuraDoseReminderPayload, sound: Bool, snoozed: Bool)
            -> UNMutableNotificationContent
        {
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Dose Reminder")
            content.body = text(time: payload.time, count: payload.medicationIds.count)
            content.userInfo = payload.userInfo
            content.categoryIdentifier = snoozed ? snoozedCategory : category
            content.threadIdentifier = category
            content.sound = sound ? .default : nil
            content.interruptionLevel = .active
            return content
        }

        /// Replaces the pending dose reminders with these (snoozed ones stay), within the budget.
        static func schedule(_ reminders: [DoseReminder], style: AuraReminderStyle) async {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter {
                $0.hasPrefix(prefix) && !$0.hasPrefix(snoozePrefix)
            }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            let others = pending.count - ours.count
            let room = max(0, 64 - keptFree - others)
            let chosen = Array(reminders.prefix(room))
            for reminder in chosen {
                let payload = AuraDoseReminderPayload(reminder)
                let date = Date(timeIntervalSince1970: Double(reminder.slotMs) / 1000)
                let parts = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: date)
                // With alarms the alarm rings; the notification stays silent, for Taken.
                let request = UNNotificationRequest(
                    identifier: prefix + payload.id,
                    content: content(payload, sound: style == .notification, snoozed: false),
                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
                try? await center.add(request)
            }
            await scheduleAlarms(style == .alarm ? chosen : [])
        }

        /// Reminds again 10 minutes later, once, and not after the 90 minutes.
        static func snooze(_ payload: AuraDoseReminderPayload, nowMs: Int64) async {
            let at = nowMs + DoseReminders.snoozeMs
            guard at <= payload.slotMs + DoseRules.graceMs else { return }
            let request = UNNotificationRequest(
                identifier: snoozePrefix + payload.id,
                content: content(payload, sound: true, snoozed: true),
                trigger: UNTimeIntervalNotificationTrigger(
                    timeInterval: Double(DoseReminders.snoozeMs) / 1000, repeats: false))
            try? await UNUserNotificationCenter.current().add(request)
        }

        /// Everything dose-related, pending and shown (reminders turned off).
        static func cancelAll() async {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests().map(\.identifier)
            center.removePendingNotificationRequests(
                withIdentifiers: pending.filter { $0.hasPrefix(prefix) })
            await scheduleAlarms([])
        }

        /// Removes a reminder from Notification Center once its doses are logged.
        static func removeDelivered(_ payload: AuraDoseReminderPayload) {
            UNUserNotificationCenter.current().removeDeliveredNotifications(
                withIdentifiers: [prefix + payload.id, snoozePrefix + payload.id])
        }

        /// A stable alarm id for a reminder, so the same dose never rings twice.
        static func alarmId(_ id: String) -> UUID {
            let bytes = Array(SHA256.hash(data: Data(("aura.dose|" + id).utf8)))
            return UUID(
                uuid: (
                    bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
                    bytes[6] & 0x0F | 0x40,
                    bytes[7], bytes[8] & 0x3F | 0x80, bytes[9], bytes[10], bytes[11], bytes[12],
                    bytes[13], bytes[14], bytes[15]
                ))
        }

        /// One-off alarms for these reminders; the earlier dose alarms are cancelled first.
        static func scheduleAlarms(_ reminders: [DoseReminder]) async {
            #if canImport(AlarmKit)
                for old in AuraMedicationPreferences.alarmIds {
                    if let id = UUID(uuidString: old) { try? AlarmManager.shared.cancel(id: id) }
                }
                AuraMedicationPreferences.alarmIds = []
                guard !reminders.isEmpty,
                    AlarmManager.shared.authorizationState == .authorized
                else { return }
                var scheduled: [String] = []
                for reminder in reminders {
                    let title = LocalizedStringResource(
                        stringLiteral: String(localized: "Doses Due at \(reminder.time)"))
                    let alert: AlarmPresentation.Alert
                    if #available(iOS 26.1, *) {
                        alert = AlarmPresentation.Alert(title: title)
                    } else {
                        alert = AlarmPresentation.Alert(
                            title: title,
                            stopButton: AlarmButton(
                                text: "Stop", textColor: .white, systemImageName: "stop.circle"))
                    }
                    let attributes = AlarmAttributes(
                        presentation: AlarmPresentation(alert: alert),
                        metadata: AuraAlarmMetadata(), tintColor: Color.accentColor)
                    let id = alarmId(AuraDoseReminderPayload(reminder).id)
                    let fire = Date(timeIntervalSince1970: Double(reminder.slotMs) / 1000)
                    if (try? await AlarmManager.shared.schedule(
                        id: id,
                        configuration: .alarm(
                            schedule: .fixed(fire), attributes: attributes, sound: .default)))
                        != nil
                    {
                        scheduled.append(id.uuidString)
                    }
                }
                AuraMedicationPreferences.alarmIds = scheduled
            #endif
        }

        /// Whether alarms may ring: `nil` not asked yet.
        static func alarmsAllowed() -> Bool? {
            #if canImport(AlarmKit)
                switch AlarmManager.shared.authorizationState {
                case .authorized: return true
                case .denied: return false
                default: return nil
                }
            #else
                return false
            #endif
        }

        static func requestAlarms() async {
            #if canImport(AlarmKit)
                _ = try? await AlarmManager.shared.requestAuthorization()
            #endif
        }
    }

    /// Answers the dose reminders: Taken logs the doses, Snooze reminds again, a tap opens
    /// Medications. Other notifications (the recording's) are left as they were: not shown while
    /// the app is open, which has its own alert.
    public final class AuraNotificationDelegate: NSObject, UNUserNotificationCenterDelegate,
        @unchecked Sendable
    {
        public static let shared = AuraNotificationDelegate()
        @MainActor public weak var model: AuraAppModel?

        /// Sets itself as the delegate and registers the reminder actions. Call at launch.
        @MainActor public func install(model: AuraAppModel) {
            self.model = model
            UNUserNotificationCenter.current().delegate = self
            AuraDoseReminderScheduler.registerCategories()
        }

        public func userNotificationCenter(
            _ center: UNUserNotificationCenter, willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            notification.request.identifier.hasPrefix(AuraDoseReminderScheduler.prefix)
                ? [.banner, .list, .sound] : []
        }

        public func userNotificationCenter(
            _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
        ) async {
            guard
                response.notification.request.identifier.hasPrefix(
                    AuraDoseReminderScheduler.prefix),
                let payload = AuraDoseReminderPayload(
                    userInfo: response.notification.request.content.userInfo)
            else { return }
            await handle(action: response.actionIdentifier, payload: payload)
        }

        @MainActor private func handle(action: String, payload: AuraDoseReminderPayload) async {
            guard let model else { return }
            switch action {
            case AuraDoseReminderScheduler.takenAction:
                await model.takeReminder(payload)
            case AuraDoseReminderScheduler.snoozeAction:
                await AuraDoseReminderScheduler.snooze(payload, nowMs: model.currentMs)
            default:
                model.requestWindow(.tab(.medications))
            }
        }
    }
#endif

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraRules
import Foundation
import UserNotifications

/// What the alert relies on, as far as the system says. `nil` means not known or not asked.
public struct AlertPermissions: Sendable, Equatable {
    public var notificationsAllowed: Bool?
    public var timeSensitiveAllowed: Bool?
    public var criticalAlertsAllowed: Bool?
    /// Sound alarms through AlarmKit (X-109): `nil` when the person has not turned them on.
    public var alarmsAllowed: Bool?

    public init(
        notificationsAllowed: Bool? = nil, timeSensitiveAllowed: Bool? = nil,
        criticalAlertsAllowed: Bool? = nil, alarmsAllowed: Bool? = nil
    ) {
        self.alarmsAllowed = alarmsAllowed
        self.notificationsAllowed = notificationsAllowed
        self.timeSensitiveAllowed = timeSensitiveAllowed
        self.criticalAlertsAllowed = criticalAlertsAllowed
    }
}

/// Schedules the recording's alerts so they fire with the app closed. Safety never depends on an
/// extra (D-20): without permission the in-app alert still works and Set-up says what is missing.
public protocol AlertScheduler: Sendable {
    func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) async
    func cancelAll() async
    func permissions() async -> AlertPermissions
    func requestPermission() async
}

/// Local notifications through `UserNotifications`. Time-sensitive; Critical Alerts only when
/// Apple has granted the entitlement and the person allows them.
public struct SystemAlertScheduler: AlertScheduler {
    public init() {}

    private var center: UNUserNotificationCenter { UNUserNotificationCenter.current() }
    private static let identifiers = ["warning", "alert", "autoStop"].map { "recording.\($0)" }

    public func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) async {
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let seconds = max(1, Double(alert.fireAtMs - nowMs) / 1000)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            try? await center.add(
                UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
        }
    }

    public func cancelAll() async {
        center.removePendingNotificationRequests(withIdentifiers: Self.identifiers)
        center.removeDeliveredNotifications(withIdentifiers: Self.identifiers)
    }

    public func permissions() async -> AlertPermissions {
        let settings = await center.notificationSettings()
        let asked = settings.authorizationStatus != .notDetermined
        func allowed(_ setting: UNNotificationSetting) -> Bool? {
            setting == .notSupported ? nil : setting == .enabled
        }
        return AlertPermissions(
            notificationsAllowed: asked
                ? (settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional) : nil,
            timeSensitiveAllowed: asked ? allowed(settings.timeSensitiveSetting) : nil,
            criticalAlertsAllowed: asked ? allowed(settings.criticalAlertSetting) : nil)
    }

    public func requestPermission() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
    }
}

/// Does nothing: for tests and previews.
public actor NoAlertScheduler: AlertScheduler {
    public private(set) var scheduled: [ScheduledAlert] = []
    public private(set) var cancelCount = 0

    public init() {}

    public func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) { scheduled = alerts }
    public func cancelAll() {
        scheduled = []
        cancelCount += 1
    }
    public func permissions() -> AlertPermissions { AlertPermissions() }
    public func requestPermission() {}
}

/// Runs several schedulers as one: the notifications always, and the sound alarms when the person
/// has turned them on. A failure of one never stops another (D-20: safety never depends on an extra).
public struct CombinedAlertScheduler: AlertScheduler {
    private let base: any AlertScheduler
    private let extras: [any AlertScheduler]

    public init(base: any AlertScheduler, extras: [any AlertScheduler]) {
        self.base = base
        self.extras = extras
    }

    public func schedule(_ alerts: [ScheduledAlert], nowMs: Int64) async {
        await base.schedule(alerts, nowMs: nowMs)
        for extra in extras { await extra.schedule(alerts, nowMs: nowMs) }
    }

    public func cancelAll() async {
        await base.cancelAll()
        for extra in extras { await extra.cancelAll() }
    }

    public func permissions() async -> AlertPermissions {
        var merged = await base.permissions()
        for extra in extras {
            let other = await extra.permissions()
            if other.alarmsAllowed != nil { merged.alarmsAllowed = other.alarmsAllowed }
        }
        return merged
    }

    public func requestPermission() async {
        await base.requestPermission()
        for extra in extras { await extra.requestPermission() }
    }
}

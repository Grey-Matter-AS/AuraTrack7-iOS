// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// One local notification to schedule at Start so it fires with the app closed.
public struct ScheduledAlert: Sendable, Equatable {
    public enum Kind: String, Sendable, Equatable { case warning, alert, autoStop }

    public let kind: Kind
    public let fireAtMs: Int64
    public let title: String
    public let body: String

    public var id: String { "recording.\(kind.rawValue)" }
}

/// What to schedule for a recording (docs/AuraTrack7/ios-requirements.md IOS-R-05): the warning one
/// minute before the alert, the alert, and the 12-minute stop, all counted from Start. Wording is
/// neutral. The caller cancels them all when the recording stops.
public enum AlertSchedule {
    /// `lockScreenText` is the person's plan, added to the alert and the 12-minute stop only when
    /// this device shows first aid on the Lock Screen (D-26); a notification's text can be read
    /// there without unlocking.
    public static func make(
        startMs: Int64, plan: EmergencyPlan, nowMs: Int64, lockScreenText: String? = nil
    ) -> [ScheduledAlert] {
        let extra = lockScreenText.map { $0.isEmpty ? "" : "\n\n" + $0 } ?? ""
        var alerts: [ScheduledAlert] = []
        if plan.warnSec > 0 {
            alerts.append(
                ScheduledAlert(
                    kind: .warning, fireAtMs: startMs + Int64(plan.warnSec) * 1000,
                    title: "One minute to the alert",
                    body: "The recording has run for \(plan.warnSec / 60) minutes."))
        }
        alerts.append(
            ScheduledAlert(
                kind: .alert, fireAtMs: startMs + Int64(plan.alertSec) * 1000,
                title: "Long seizure",
                body: "\(plan.alertMinutes) minutes have passed since Start." + extra))
        alerts.append(
            ScheduledAlert(
                kind: .autoStop, fireAtMs: startMs + Int64(EmergencyPlan.autoStopSec) * 1000,
                title: "The timer stopped itself",
                body: "The recording ran for 12 minutes. The end of the seizure is unknown." + extra
            ))
        // Only what is still ahead.
        return alerts.filter { $0.fireAtMs > nowMs }
    }
}

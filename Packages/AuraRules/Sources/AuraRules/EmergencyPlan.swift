// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// How far a recording has got, for the alert (docs/spec/rules.md#recording-state-by-elapsed-time).
public enum AlertState: String, Sendable, Equatable {
    case recording
    case warning
    case alert
    case autoStop = "auto_stop"
}

/// The emergency plan worked out from the person's settings, clamped to the limits
/// (docs/spec/rules.md#emergency-settings). Alert 5 min and cluster 3 in 8 min by default.
public struct EmergencyPlan: Sendable, Equatable {
    /// The 12-minute auto-stop, in seconds. Settled; not a setting.
    public static let autoStopSec = 720

    public let alertMinutes: Int
    public let alertSec: Int
    /// One minute before the alert, never below 0.
    public let warnSec: Int
    public let clusterMinCount: Int
    public let clusterWindowMinutes: Int
    public let clusterWindowMs: Int64

    public init(_ settings: EmergencySettings = EmergencySettings()) {
        alertMinutes = Self.clamp(settings.emergencyAlertMinutes, default: 5, 1...11)
        clusterMinCount = Self.clamp(settings.clusterMinCount, default: 3, 2...20)
        clusterWindowMinutes = Self.clamp(settings.clusterWindowMinutes, default: 8, 1...10_080)
        alertSec = alertMinutes * 60
        warnSec = max(0, alertSec - 60)
        clusterWindowMs = Int64(clusterWindowMinutes) * 60_000
    }

    private static func clamp(_ value: Int?, default fallback: Int, _ limits: ClosedRange<Int>)
        -> Int
    {
        guard let value else { return fallback }
        return min(max(value, limits.lowerBound), limits.upperBound)
    }

    /// The state for a seizure that has not ended, from whole seconds since Start. The alert counts
    /// from Start, an aura included, and the tests are inclusive.
    public func state(elapsedSec: Int) -> AlertState {
        if elapsedSec >= Self.autoStopSec { return .autoStop }
        if elapsedSec >= alertSec { return .alert }
        if elapsedSec >= warnSec { return .warning }
        return .recording
    }
}

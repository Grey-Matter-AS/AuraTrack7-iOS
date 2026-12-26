// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

/// How long the app may be out of sight before it locks again.
public enum AppLockTimeout: Int, Sendable, CaseIterable, Equatable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case oneHour = 3600
}

/// When the app locks (docs/AuraTrack7/ROADMAP.md, N5): after the time away the person set, at
/// every cold start, and **never during a recording**. A pure rule; the unlock itself is the
/// system's (Face ID, Touch ID or the device passcode, with the OS limiting attempts).
public enum AppLockPolicy {
    /// Whether the app must lock now, when it comes back to the front.
    public static func shouldLock(
        enabled: Bool, leftAtMs: Int64?, nowMs: Int64, timeout: AppLockTimeout,
        recordingActive: Bool
    ) -> Bool {
        guard enabled, !recordingActive, let leftAtMs else { return false }
        // A clock set back counts as time away, never as "no time": err on the side of locking.
        let away = nowMs - leftAtMs
        return away < 0 || away >= Int64(timeout.rawValue) * 1000
    }
}

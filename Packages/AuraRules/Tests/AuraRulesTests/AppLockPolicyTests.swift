// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Testing

@testable import AuraRules

struct AppLockPolicyTests {
    private func lock(
        enabled: Bool = true, left: Int64? = 0, now: Int64, _ timeout: AppLockTimeout = .oneMinute,
        recording: Bool = false
    ) -> Bool {
        AppLockPolicy.shouldLock(
            enabled: enabled, leftAtMs: left, nowMs: now, timeout: timeout,
            recordingActive: recording)
    }

    @Test func locksAfterTheTimeAwayAndNotBefore() {
        #expect(!lock(now: 59_999))
        #expect(lock(now: 60_000))
        #expect(lock(now: 1, .immediately))
    }

    @Test func neverLocksDuringARecording() {
        #expect(!lock(now: 10_000_000, recording: true))
    }

    @Test func neverLocksWhenSwitchedOffOrNeverLeft() {
        #expect(!lock(enabled: false, now: 10_000_000))
        #expect(!lock(left: nil, now: 10_000_000))
    }

    @Test func aClockSetBackCountsAsTimeAway() {
        #expect(lock(left: 1_000_000, now: 500))
    }
}

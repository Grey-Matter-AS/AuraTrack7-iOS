// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraRules
import Foundation
import Testing

@testable import AuraStore

private struct FakeAuthenticator: Authenticator {
    let result: AuthenticationResult
    func authenticate(reason: String) async -> AuthenticationResult { result }
}

private final class Time: @unchecked Sendable {
    var value: Int64 = 0
}

@MainActor
struct AppLockTests {
    private func makeLock(
        _ result: AuthenticationResult = .success, enabled: Bool = true,
        timeout: AppLockTimeout = .oneMinute, time: Time = Time()
    ) -> AppLock {
        AppLock(
            settings: AppLockSettings(enabled: enabled, timeout: timeout),
            authenticator: FakeAuthenticator(result: result), now: { time.value })
    }

    @Test func startsLockedAndUnlocksWithTheSystem() async {
        let lock = makeLock()
        #expect(lock.state == .locked)
        await lock.unlock(reason: "test")
        #expect(lock.state == .unlocked)
    }

    @Test func aFailedUnlockStaysLocked() async {
        let lock = makeLock(.failed)
        await lock.unlock(reason: "test")
        #expect(lock.state == .locked)
    }

    @Test func switchedOffNeverLocks() {
        #expect(makeLock(enabled: false).state == .unlocked)
    }

    @Test func aDeviceWithoutAPasscodeIsNotLockedOut() async {
        let lock = makeLock(.unavailable)
        await lock.unlock(reason: "test")
        #expect(lock.state == .unlocked && lock.unavailable)
    }

    @Test func locksAgainAfterTheTimeAwayButNotDuringARecording() async {
        let time = Time()
        let lock = makeLock(time: time)
        await lock.unlock(reason: "test")
        lock.appLeftTheFront()
        time.value = 30_000
        lock.appCameToTheFront(recordingActive: false)
        #expect(lock.state == .unlocked)

        lock.appLeftTheFront()
        time.value = 200_000
        lock.appCameToTheFront(recordingActive: true)
        #expect(lock.state == .unlocked)

        lock.appLeftTheFront()
        time.value = 400_000
        lock.appCameToTheFront(recordingActive: false)
        #expect(lock.state == .locked)
    }
}

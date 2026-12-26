// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraRules
import Foundation
import Observation

#if canImport(LocalAuthentication)
    import LocalAuthentication
#endif

/// The result of asking the system to unlock.
public enum AuthenticationResult: Sendable, Equatable {
    case success
    /// The person cancelled or failed; the OS limits attempts.
    case failed
    /// The device has no passcode or biometrics set up, so a lock would protect nothing.
    case unavailable
}

/// The system's own unlock: Face ID, Touch ID or the device passcode (decision K1: no separate app PIN).
public protocol Authenticator: Sendable {
    func authenticate(reason: String) async -> AuthenticationResult
}

#if canImport(LocalAuthentication)
    public struct SystemAuthenticator: Authenticator {
        public init() {}

        public func authenticate(reason: String) async -> AuthenticationResult {
            let context = LAContext()
            var error: NSError?
            guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
                return .unavailable
            }
            do {
                let ok = try await context.evaluatePolicy(
                    .deviceOwnerAuthentication, localizedReason: reason)
                return ok ? .success : .failed
            } catch {
                return .failed
            }
        }
    }
#endif

public struct AppLockSettings: Sendable, Equatable {
    public var enabled: Bool
    public var timeout: AppLockTimeout

    public init(enabled: Bool = true, timeout: AppLockTimeout = .oneMinute) {
        self.enabled = enabled
        self.timeout = timeout
    }
}

/// The app lock: locked at every cold start, locked again after the time away the person set,
/// never during a recording. While locked the app shows no data. If the device cannot authenticate
/// (no passcode), the app does not lock the person out of their own medical data; it says so.
@MainActor @Observable
public final class AppLock {
    public enum State: Sendable, Equatable { case locked, unlocked }

    public private(set) var state: State
    /// True when the lock is on but the device has nothing to unlock with.
    public private(set) var unavailable = false
    public private(set) var isAuthenticating = false
    public var settings: AppLockSettings

    @ObservationIgnored private let authenticator: any Authenticator
    @ObservationIgnored private let nowMs: @Sendable () -> Int64
    @ObservationIgnored private var leftAtMs: Int64?

    public init(
        settings: AppLockSettings = AppLockSettings(),
        authenticator: any Authenticator = SystemAuthenticator(),
        now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.settings = settings
        self.authenticator = authenticator
        self.nowMs = now
        self.state = settings.enabled ? .locked : .unlocked
    }

    /// The app went out of sight (inactive and background both count).
    public func appLeftTheFront() {
        if leftAtMs == nil { leftAtMs = nowMs() }
    }

    /// The app came back to the front. Locks if the time away has passed, unless recording.
    public func appCameToTheFront(recordingActive: Bool) {
        defer { leftAtMs = nil }
        guard state == .unlocked else { return }
        if AppLockPolicy.shouldLock(
            enabled: settings.enabled, leftAtMs: leftAtMs, nowMs: nowMs(),
            timeout: settings.timeout,
            recordingActive: recordingActive)
        {
            state = .locked
        }
    }

    /// Asks the system to unlock.
    public func unlock(reason: String) async {
        guard state == .locked, !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        switch await authenticator.authenticate(reason: reason) {
        case .success:
            unavailable = false
            state = .unlocked
        case .unavailable:
            unavailable = true
            state = .unlocked
        case .failed:
            break
        }
    }
}

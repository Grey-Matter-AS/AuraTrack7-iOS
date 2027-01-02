// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraRules
import Foundation
import Observation
import Security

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

extension AppLockSettings {
    /// As kept: `on` or `off`, a colon, and the time away in seconds (`on:60`).
    /// Anything unreadable is the safe default (on, after a minute).
    public init(stored data: Data?) {
        guard let data, let text = String(data: data, encoding: .utf8) else {
            self.init()
            return
        }
        let parts = text.split(separator: ":")
        guard parts.count == 2, let seconds = Int(parts[1]),
            let timeout = AppLockTimeout(rawValue: seconds), parts[0] == "on" || parts[0] == "off"
        else {
            self.init()
            return
        }
        self.init(enabled: parts[0] == "on", timeout: timeout)
    }

    public var stored: Data { Data("\(enabled ? "on" : "off"):\(timeout.rawValue)".utf8) }
}

/// The app lock setting in the Keychain, this device only (2027-01-01). In UserDefaults it sat
/// in a plain file a Finder backup could carry and change; here it stays on this device, and
/// anything missing or unreadable means on.
public enum KeychainAppLockSettings {
    static let service = "eu.greymatter.auratrack7.applock"

    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: "settings", kSecUseDataProtectionKeychain as String: true,
        ]
    }

    public static func load() -> AppLockSettings {
        loadIfStored() ?? AppLockSettings()
    }

    /// The setting as stored, or nil when nothing was ever stored on this device (a new install,
    /// or data brought to a new device: the caller decides what that means).
    public static func loadIfStored() -> AppLockSettings? {
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(read as CFDictionary, &item) == errSecSuccess else {
            return nil
        }
        return AppLockSettings(stored: item as? Data)
    }

    /// False when the Keychain refused it; the setting then stays as it was.
    @discardableResult
    public static func save(_ settings: AppLockSettings) -> Bool {
        let update: [String: Any] = [
            kSecValueData as String: settings.stored,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add.merge(update) { $1 }
            return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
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
    /// The lock screen asked by itself once since the app came to the front. The system's own
    /// prompt makes the app inactive and active again, so without this a Cancel brought the
    /// prompt straight back, with no end (2027-01-02). After a Cancel the Unlock button stays.
    @ObservationIgnored private var askedThisVisit = false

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

    /// The app went to the background (not merely inactive, as under the system's own prompt):
    /// the next time in front the lock screen may ask by itself again.
    public func appWentToTheBackground() {
        askedThisVisit = false
    }

    /// Asks the system to unlock, by itself, once per time the app is in front.
    public func unlockOnce(reason: String) async {
        guard state == .locked, !askedThisVisit else { return }
        askedThisVisit = true
        await unlock(reason: reason)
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

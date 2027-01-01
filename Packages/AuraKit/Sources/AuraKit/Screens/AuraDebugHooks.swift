// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if DEBUG && os(iOS)
    import AuraStore
    import Foundation

    /// Test hooks for the UI tests, in debug builds only (the 2027-01-01 test round, question 3):
    /// a release build has none of this code, and `AuraDebugHooksTests` checks the names are not in
    /// the release binary.
    ///
    /// - `-aura-clock-offset <seconds>`: the audit screens' clock (the preview models, never the
    ///   person's records) moves that far forward once the screen is set up. With
    ///   `-aura-screen recording` it gives a recording at any elapsed time, so the 5-minute alert
    ///   and the 12-minute stop are tested without waiting or `sleep`.
    /// - `-aura-fake-unlock success|fail`: the app lock is on, and the system unlock is replaced
    ///   by one that always succeeds or always fails, so the lock screen can be tested.
    /// - `-aura-recording-mode simple|advanced`: the audit screens' Recording Mode before a
    ///   recording starts (the preview store only), so a phase button can be tapped at 4:30.
    enum AuraDebugHooks {
        static let clockOffsetArgument = "-aura-clock-offset"
        static let fakeUnlockArgument = "-aura-fake-unlock"
        static let recordingModeArgument = "-aura-recording-mode"

        /// The Recording Mode asked for, if any.
        static func recordingMode(
            _ arguments: [String] = ProcessInfo.processInfo.arguments
        ) -> String? {
            value(after: recordingModeArgument, in: arguments).flatMap {
                ["simple", "advanced"].contains($0) ? $0 : nil
            }
        }

        static func value(after argument: String, in arguments: [String]) -> String? {
            guard let index = arguments.firstIndex(of: argument), index + 1 < arguments.count
            else { return nil }
            return arguments[index + 1]
        }

        /// Seconds to move the preview clock forward; 0 when not asked for.
        static func clockOffsetSeconds(
            _ arguments: [String] = ProcessInfo.processInfo.arguments
        ) -> Int {
            value(after: clockOffsetArgument, in: arguments).flatMap(Int.init).map { max(0, $0) }
                ?? 0
        }

        /// The fake unlock asked for, if any.
        static func fakeAuthenticator(
            _ arguments: [String] = ProcessInfo.processInfo.arguments
        ) -> FakeAuthenticator? {
            switch value(after: fakeUnlockArgument, in: arguments) {
            case "success": FakeAuthenticator(result: .success)
            case "fail": FakeAuthenticator(result: .failed)
            default: nil
            }
        }

        struct FakeAuthenticator: Authenticator {
            let result: AuthenticationResult
            func authenticate(reason: String) async -> AuthenticationResult { result }
        }
    }
#endif

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraStore
    import SwiftUI

    /// The app lock around the whole app. While locked the app shows no data, only the lock screen
    /// with the system's own unlock (Face ID, Touch ID or the device passcode). Whenever the app is
    /// not in front (the app switcher, a call, Control Centre) a plain cover hides the screen.
    /// It never locks during a recording (`recordingActive`).
    public struct AuraProtectedView<Content: View>: View {
        @Environment(\.scenePhase) private var scenePhase
        @State private var lock: AppLock
        private let recordingActive: Bool
        private let content: Content

        public init(recordingActive: Bool = false, @ViewBuilder content: () -> Content) {
            _lock = State(initialValue: AppLock(settings: Self.launchSettings()))
            self.recordingActive = recordingActive
            self.content = content()
        }

        /// The lock is on. A debug build run by the audit (`-aura-screen`, or `-aura-lock-off`) has
        /// it off so the tests can reach the screens, and so has a debug build hosting the unit
        /// tests: its passcode prompt stayed over the UI test that ran next. A release build
        /// ignores all three.
        private static func launchSettings() -> AppLockSettings {
            #if DEBUG
                let arguments = ProcessInfo.processInfo.arguments
                if arguments.contains("-aura-lock-off")
                    || arguments.contains(AuraScreen.launchArgument)
                    || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
                {
                    return AppLockSettings(enabled: false)
                }
            #endif
            return AuraDevicePreferences.lock
        }

        public var body: some View {
            ZStack {
                content
                    .hidden(lock.state == .locked)
                if lock.state == .locked {
                    AuraLockScreen(lock: lock)
                }
                if scenePhase != .active {
                    AuraPrivacyCover()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    // A change made in Settings counts from the next time away.
                    lock.settings = Self.launchSettings()
                    lock.appCameToTheFront(recordingActive: recordingActive)
                } else {
                    lock.appLeftTheFront()
                }
            }
        }
    }

    extension View {
        /// Not drawn and not read by VoiceOver, but still alive, so a screen keeps its state.
        fileprivate func hidden(_ isHidden: Bool) -> some View {
            opacity(isHidden ? 0 : 1)
                .allowsHitTesting(!isHidden)
                .accessibilityHidden(isHidden)
        }
    }

    /// The lock screen: the name, a line saying why, and the system's button.
    struct AuraLockScreen: View {
        let lock: AppLock
        @Environment(\.scenePhase) private var scenePhase

        var body: some View {
            VStack(spacing: 24) {
                Image(systemName: "lock.fill")
                    .font(.largeTitle)
                    .accessibilityHidden(true)
                Text("AuraTrack7 is locked")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Button("Unlock") { Task { await unlock() } }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(lock.isAuthenticating)
                    .accessibilityIdentifier("aura.lock.unlock")
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
            .task(id: scenePhase) {
                // Ask as soon as the app is in front; the button is there if the person cancels.
                if scenePhase == .active { await unlock() }
            }
        }

        private func unlock() async {
            await lock.unlock(reason: String(localized: "Unlock AuraTrack7"))
        }
    }

    /// A plain screen over everything, so the app switcher never shows records.
    struct AuraPrivacyCover: View {
        var body: some View {
            Rectangle()
                .fill(.background)
                .ignoresSafeArea()
                .overlay {
                    Image(systemName: "lock.fill").font(.largeTitle).accessibilityHidden(true)
                }
                .accessibilityHidden(true)
        }
    }
#endif

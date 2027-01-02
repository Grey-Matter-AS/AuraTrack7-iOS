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
        /// The lock screen and the privacy cover live in a window of their own above the app's,
        /// so they also cover sheets and alerts, and the app's window is hidden from VoiceOver,
        /// Switch Control and the keyboard meanwhile. The app's own window stays alive beneath,
        /// so a form half filled in is still there after unlocking.
        @State private var shield = AuraShield()
        @State private var shieldReady = false
        private let recordingActive: Bool
        private let content: Content

        public init(recordingActive: Bool = false, @ViewBuilder content: () -> Content) {
            _lock = State(initialValue: Self.launchLock())
            self.recordingActive = recordingActive
            self.content = content()
        }

        /// The lock is on. A debug build run by the audit (`-aura-screen`, or `-aura-lock-off`) has
        /// it off so the tests can reach the screens, and so has a debug build hosting the unit
        /// tests: its passcode prompt stayed over the UI test that ran next. A release build
        /// ignores all three.
        /// The lock as launched: in a debug build run with `-aura-fake-unlock`, on and with the
        /// fake unlock (AuraDebugHooks); otherwise the system's own.
        private static func launchLock() -> AppLock {
            #if DEBUG
                if let fake = AuraDebugHooks.fakeAuthenticator() {
                    return AppLock(settings: launchSettings(), authenticator: fake)
                }
            #endif
            return AppLock(settings: launchSettings())
        }

        private static func launchSettings() -> AppLockSettings {
            #if DEBUG
                let arguments = ProcessInfo.processInfo.arguments
                if AuraDebugHooks.fakeAuthenticator(arguments) != nil {
                    return AppLockSettings(enabled: true, timeout: .oneMinute)
                }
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
                // Only until the app's window is known (the first moment, or a preview).
                if !shieldReady {
                    if lock.state == .locked { AuraLockScreen(lock: lock, phase: scenePhase) }
                    if scenePhase != .active { AuraPrivacyCover() }
                }
            }
            .background {
                AuraWindowReader { window in
                    shield.attach(to: window)
                    shieldReady = true
                    updateShield()
                }
            }
            .onChange(of: lock.state) { updateShield() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    // A change made in Settings counts from the next time away.
                    lock.settings = Self.launchSettings()
                    lock.appCameToTheFront(recordingActive: recordingActive)
                } else {
                    lock.appLeftTheFront()
                    if phase == .background { lock.appWentToTheBackground() }
                }
                updateShield()
            }
        }

        private func updateShield() {
            guard shieldReady else { return }
            if lock.state == .locked {
                shield.show(AuraLockScreen(lock: lock, phase: scenePhase))
            } else if scenePhase != .active {
                shield.show(AuraPrivacyCover())
            } else {
                shield.hide()
            }
        }
    }

    /// A window above the app's own (above its sheets and alerts too) for the lock screen and the
    /// privacy cover. While it shows, the app's window is hidden from accessibility and gives up
    /// the keyboard, so neither VoiceOver nor a shortcut reaches what is underneath.
    @MainActor
    final class AuraShield {
        private weak var host: UIWindow?
        private var window: UIWindow?

        var isShown: Bool { window?.isHidden == false }

        func attach(to host: UIWindow) {
            self.host = host
        }

        func show(_ view: some View) {
            guard let host, let scene = host.windowScene else { return }
            let root = AnyView(view)
            if let controller = window?.rootViewController as? UIHostingController<AnyView> {
                controller.rootView = root
            } else {
                let window = UIWindow(windowScene: scene)
                window.windowLevel = .alert + 1
                window.rootViewController = UIHostingController(rootView: root)
                self.window = window
            }
            host.accessibilityElementsHidden = true
            window?.makeKeyAndVisible()
        }

        func hide() {
            guard let window else { return }
            window.isHidden = true
            self.window = nil
            host?.accessibilityElementsHidden = false
            host?.makeKey()
        }
    }

    /// Tells which window the app is drawn in.
    private struct AuraWindowReader: UIViewRepresentable {
        let found: @MainActor (UIWindow) -> Void

        func makeUIView(context: Context) -> ReaderView { ReaderView(found: found) }
        func updateUIView(_ view: ReaderView, context: Context) { view.found = found }

        final class ReaderView: UIView {
            var found: @MainActor (UIWindow) -> Void

            init(found: @escaping @MainActor (UIWindow) -> Void) {
                self.found = found
                super.init(frame: .zero)
                isUserInteractionEnabled = false
                isAccessibilityElement = false
                accessibilityElementsHidden = true
            }

            required init?(coder: NSCoder) { nil }

            override func didMoveToWindow() {
                super.didMoveToWindow()
                if let window { found(window) }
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
        /// The app's scene phase, passed in: the lock screen may be in a window of its own.
        let phase: ScenePhase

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
            .task(id: phase) {
                // Ask once as soon as the app is in front; after a Cancel the button stays.
                if phase == .active {
                    await lock.unlockOnce(reason: String(localized: "Unlock AuraTrack7"))
                }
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

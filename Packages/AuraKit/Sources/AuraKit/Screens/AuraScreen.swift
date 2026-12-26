// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// Which screen the app opens. Normally the title screen. In a debug build the audit can ask for
    /// another with the launch argument `-aura-screen <name>`; a release build ignores it.
    public enum AuraScreen: String, Sendable {
        case title
        case live
        case home
        case recording
        case recordingAlert = "recording-alert"
        case kitchenSink = "kitchen-sink"
        #if DEBUG
            case brokenOverlap = "broken-overlap"
            case brokenSmallTarget = "broken-small-target"
        #endif

        public static let launchArgument = "-aura-screen"

        /// The screen named in the launch arguments, or the title screen.
        public static func requested(in arguments: [String] = ProcessInfo.processInfo.arguments)
            -> AuraScreen
        {
            #if DEBUG
                if let index = arguments.firstIndex(of: launchArgument),
                    index + 1 < arguments.count,
                    let screen = AuraScreen(rawValue: arguments[index + 1])
                {
                    return screen
                }
            #endif
            return .live
        }
    }

    /// The root view of the iPhone and iPad app.
    public struct AuraRootView: View {
        private let screen: AuraScreen

        private let model: AuraAppModel?

        /// `model` is the app's own; the audit's screens make their own with fake data.
        public init(screen: AuraScreen = .requested(), model: AuraAppModel? = nil) {
            self.screen = screen
            self.model = model
        }

        public var body: some View {
            switch screen {
            case .title: AuraTitleView()
            case .live: AuraHomeView(model: model ?? .live())
            case .home: AuraHomeView(model: .preview())
            case .recording: AuraHomeView(model: .preview(recordingStartedSecondsAgo: 20))
            case .recordingAlert: AuraHomeView(model: .preview(recordingStartedSecondsAgo: 310))
            case .kitchenSink: AuraKitchenSinkView()
            #if DEBUG
                case .brokenOverlap: AuraBrokenOverlapView()
                case .brokenSmallTarget: AuraBrokenSmallTargetView()
            #endif
            }
        }
    }
#endif

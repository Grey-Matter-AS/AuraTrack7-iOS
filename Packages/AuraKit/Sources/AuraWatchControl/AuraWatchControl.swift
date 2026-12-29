// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AppIntents

    /// The Watch control's intent on its own (N9), so the widget extension stays small: it only
    /// describes the intent; the Watch app runs it. Nothing else from AuraKit is linked there.

    /// What the Watch app does when the control is pressed. The Watch app sets it at launch
    /// (`AuraWatchControlLink.connect()` in AuraKit); in the widget extension it stays empty.
    public enum AuraWatchControlHandler {
        @MainActor public static var start: (() -> Void)?
    }

    /// The screen the control opens.
    public enum AuraWatchScreen: String, AppEnum {
        case start
        public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Seizure Timer"
        public static let caseDisplayRepresentations: [AuraWatchScreen: DisplayRepresentation] = [
            .start: "Start"
        ]
    }

    /// For the control (Control Centre, Smart Stack, Action Button): opens the Watch app and starts
    /// the timer there, never in the widget extension.
    public struct WatchOpenAndStartIntent: OpenIntent {
        public static let title: LocalizedStringResource = "Start Seizure Timer"
        @Parameter(title: "Screen") public var target: AuraWatchScreen
        public init() { target = .start }
        @MainActor public func perform() async throws -> some IntentResult {
            AuraWatchControlHandler.start?()
            return .result()
        }
    }

    /// Tells the system where the control's intent is.
    public struct AuraWatchControlPackage: AppIntentsPackage {}
#endif

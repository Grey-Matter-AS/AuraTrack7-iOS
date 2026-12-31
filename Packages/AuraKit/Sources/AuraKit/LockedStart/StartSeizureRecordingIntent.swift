// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AppIntents

    /// The one way to start a recording from outside the app. Siri, Shortcuts, the Action Button,
    /// Control Center and the Lock Screen all run this. It runs with the phone locked (the drop
    /// box holds only sealed events) and starts nothing but a recording. It donates no content.
    public struct StartSeizureRecordingIntent: LiveActivityIntent {
        public static let title: LocalizedStringResource = "Start Seizure Recording"
        public static let description = IntentDescription(
            "Starts the seizure timer without showing any records.")
        /// Allowed on the Lock Screen without unlocking: that is the point (F-1003).
        public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

        public init() {}

        @MainActor
        public func perform() async throws -> some IntentResult {
            try await AuraLockedStart.startFromOutside()
            return .result()
        }
    }

    /// The three taps of a recording, from the Live Activity while the phone is locked.
    public struct EndAuraIntent: LiveActivityIntent {
        public static let title: LocalizedStringResource = "End Aura"
        public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            try await AuraLockedStart.tap(.endAura(late: false))
            return .result()
        }
    }

    public struct EndSeizureIntent: LiveActivityIntent {
        public static let title: LocalizedStringResource = "End Seizure"
        public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            try await AuraLockedStart.tap(.endSeizure(late: false))
            return .result()
        }
    }

    public struct BackToNormalIntent: LiveActivityIntent {
        public static let title: LocalizedStringResource = "Back to Usual Self"
        public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            try await AuraLockedStart.tap(.backToNormal(late: false))
            return .result()
        }
    }

    /// Tells the system where this package's intents are, for the app and the widget extension.
    public struct AuraIntentsPackage: AppIntentsPackage {}
#endif

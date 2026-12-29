// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AppIntents
    import AuraModel
    import AuraWatchControl

    /// Hands-free on the Watch (D-26, X-116): Siri starts the timer and marks the phases of the
    /// Watch's own recording. The same taps as the buttons; nothing donated, no screen added.
    public struct WatchStartRecordingIntent: AppIntent {
        public static let title: LocalizedStringResource = "Start Seizure Recording"
        public static let description = IntentDescription("Starts the seizure timer on the Watch.")
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            let recorder = AuraWatchRecorder.shared
            guard !recorder.isRecording else { return .result() }
            guard !recorder.phoneIsRecording else { throw AuraWatchIntentProblem.onPhone }
            recorder.start()
            return .result()
        }
    }

    public struct WatchEndAuraIntent: AppIntent {
        public static let title: LocalizedStringResource = "End Aura"
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            try AuraWatchIntentProblem.tap(.endAura(late: false))
            return .result()
        }
    }

    public struct WatchEndSeizureIntent: AppIntent {
        public static let title: LocalizedStringResource = "End Seizure"
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            try AuraWatchIntentProblem.tap(.endSeizure(late: false))
            return .result()
        }
    }

    public struct WatchBackToUsualSelfIntent: AppIntent {
        public static let title: LocalizedStringResource = "Back to Usual Self"
        public init() {}
        @MainActor public func perform() async throws -> some IntentResult {
            try AuraWatchIntentProblem.tap(.backToNormal(late: false))
            return .result()
        }
    }

    public enum AuraWatchIntentProblem: Error, CustomLocalizedStringResourceConvertible {
        case noRecording, onPhone

        public var localizedStringResource: LocalizedStringResource {
            switch self {
            case .noRecording: "No recording is running on the Watch."
            case .onPhone: "The recording is running on the iPhone."
            }
        }

        @MainActor static func tap(_ kind: RecordingEvent.Kind) throws {
            let recorder = AuraWatchRecorder.shared
            guard recorder.isRecording else {
                throw recorder.phoneIsRecording ? Self.onPhone : Self.noRecording
            }
            recorder.send(kind)
        }
    }

    /// Connects the Watch control (`AuraWatchControl`) to the recorder. Call once at launch.
    public enum AuraWatchControlLink {
        @MainActor public static func connect() {
            AuraWatchControlHandler.start = {
                let recorder = AuraWatchRecorder.shared
                if !recorder.isRecording, !recorder.phoneIsRecording { recorder.start() }
            }
        }
    }

    /// Tells the system where this package's Watch intents are.
    public struct AuraWatchIntentsPackage: AppIntentsPackage {
        public static var includedPackages: [any AppIntentsPackage.Type] {
            [AuraWatchControlPackage.self]
        }
    }
#endif

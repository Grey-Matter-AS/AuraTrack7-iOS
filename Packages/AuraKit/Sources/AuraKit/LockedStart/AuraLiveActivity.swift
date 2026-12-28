// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import ActivityKit
    import AuraRules
    import SwiftUI
    import WidgetKit

    /// The Live Activity of a running recording: the timer and the phase, with no name and no
    /// record (X-101). With Live Activities off, the scheduled notifications still fire.
    public struct AuraRecordingAttributes: ActivityAttributes {
        public struct ContentState: Codable, Hashable {
            /// A phase code: `aura`, `seizure` or `recovery`.
            public var phase: String

            public init(phase: String) { self.phase = phase }
        }

        public var startedAt: Date
        /// The short first-aid card, only when this device shows it on the Lock Screen (D-26).
        public var card: String?

        public init(startedAt: Date, card: String? = nil) {
            self.startedAt = startedAt
            self.card = card
        }
    }

    /// Starts, updates and ends the Live Activity. A failure (Live Activities off, too many) is
    /// silent: the recording and its alerts never depend on it.
    public enum AuraLiveActivity {
        public static func start(startedAt: Date, phase: AuraPhase = .aura, card: String? = nil)
            async
        {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            // One recording at a time: end any older one first.
            await end()
            let content = ActivityContent(
                state: AuraRecordingAttributes.ContentState(phase: phase.rawValue),
                staleDate: startedAt.addingTimeInterval(Double(EmergencyPlan.autoStopSec) + 60))
            _ = try? Activity.request(
                attributes: AuraRecordingAttributes(startedAt: startedAt, card: card),
                content: content)
        }

        public static func update(phase: AuraPhase) async {
            for activity in Activity<AuraRecordingAttributes>.activities {
                let content = ActivityContent(
                    state: AuraRecordingAttributes.ContentState(phase: phase.rawValue),
                    staleDate: activity.content.staleDate)
                await activity.update(content)
            }
        }

        public static func end() async {
            for activity in Activity<AuraRecordingAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// The Live Activity's screens. Listed in the widget extension's bundle.
    public struct AuraRecordingLiveActivity: Widget {
        public init() {}

        public var body: some WidgetConfiguration {
            ActivityConfiguration(for: AuraRecordingAttributes.self) { context in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Recording").font(.headline)
                            Text(Self.title(context.state.phase)).font(.subheadline)
                        }
                        Spacer()
                        Text(
                            timerInterval: context.attributes.startedAt...Date.distantFuture,
                            countsDown: false
                        )
                        .font(.title.monospacedDigit().bold())
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 120, alignment: .trailing)
                    }
                    if let card = context.attributes.card {
                        Text(card).font(.callout).lineLimit(4)
                    }
                }
                .padding()
            } dynamicIsland: { context in
                DynamicIsland {
                    DynamicIslandExpandedRegion(.center) {
                        VStack {
                            Text(Self.title(context.state.phase)).font(.headline)
                            Text(
                                timerInterval: context.attributes.startedAt...Date.distantFuture,
                                countsDown: false
                            )
                            .font(.title.monospacedDigit().bold())
                        }
                    }
                } compactLeading: {
                    Image(systemName: "timer")
                } compactTrailing: {
                    Text(
                        timerInterval: context.attributes.startedAt...Date.distantFuture,
                        countsDown: false
                    )
                    .monospacedDigit().frame(maxWidth: 60)
                } minimal: {
                    Image(systemName: "timer")
                }
            }
        }

        /// The same three taps as the recording screen, nothing more.
        @ViewBuilder private static func buttons(_ phase: String) -> some View {
            HStack {
                switch AuraPhase(rawValue: phase) {
                case .recovery:
                    Button(intent: BackToNormalIntent()) {
                        Text("Back to Usual Self").frame(maxWidth: .infinity)
                    }
                case .seizure:
                    Button(intent: EndSeizureIntent()) {
                        Text("End Seizure").frame(maxWidth: .infinity)
                    }
                default:
                    Button(intent: EndAuraIntent()) { Text("End Aura").frame(maxWidth: .infinity) }
                    Button(intent: EndSeizureIntent()) {
                        Text("End Seizure").frame(maxWidth: .infinity)
                    }
                }
            }
            .buttonStyle(.borderedProminent)
        }

        private static func title(_ phase: String) -> LocalizedStringKey {
            AuraPhase(rawValue: phase)?.title ?? "Recording"
        }
    }
#endif

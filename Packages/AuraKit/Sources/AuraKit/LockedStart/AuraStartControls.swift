// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AppIntents
    import SwiftUI
    import WidgetKit

    /// Control Center, Lock Screen control and Action Button (X-102, X-103, X-104). One press runs
    /// the start intent; nothing is shown that is private.
    public struct AuraStartRecordingControl: ControlWidget {
        public static let kind = "eu.greymatter.auratrack7.control.start"

        public init() {}

        public var body: some ControlWidgetConfiguration {
            StaticControlConfiguration(kind: Self.kind) {
                ControlWidgetButton(action: StartSeizureRecordingIntent()) {
                    Label("Start Timer", systemImage: "timer")
                }
            }
            .displayName("Start Timer")
            .description("Starts the seizure timer.")
        }
    }

    struct AuraStartEntry: TimelineEntry { let date: Date }

    struct AuraStartProvider: TimelineProvider {
        func placeholder(in context: Context) -> AuraStartEntry { AuraStartEntry(date: .now) }
        func getSnapshot(
            in context: Context, completion: @escaping @Sendable (AuraStartEntry) -> Void
        ) { completion(AuraStartEntry(date: .now)) }
        func getTimeline(
            in context: Context, completion: @escaping @Sendable (Timeline<AuraStartEntry>) -> Void
        ) { completion(Timeline(entries: [AuraStartEntry(date: .now)], policy: .never)) }
    }

    /// The widget's content. On the Lock Screen a round icon. On the Home Screen: the small one
    /// starts the timer; the medium one has all four buttons, the same as the recording screen.
    struct AuraStartWidgetView: View {
        @Environment(\.widgetFamily) private var family

        var body: some View {
            switch family {
            case .accessoryCircular:
                Button(intent: StartSeizureRecordingIntent()) {
                    Image(systemName: "timer").font(.title2)
                }
                .buttonStyle(.plain)
            case .systemMedium:
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        tile("Start Timer", icon: "timer", StartSeizureRecordingIntent())
                        tile("End Aura", icon: "sparkles", EndAuraIntent())
                    }
                    GridRow {
                        tile("End Seizure", icon: "stop.circle", EndSeizureIntent())
                        tile("Back to Usual Self", icon: "checkmark.circle", BackToNormalIntent())
                    }
                }
            default:
                tile("Start Timer", icon: "timer", StartSeizureRecordingIntent())
            }
        }

        private func tile(_ title: LocalizedStringKey, icon: String, _ intent: some AppIntent)
            -> some View
        {
            Button(intent: intent) {
                VStack(spacing: 4) {
                    Image(systemName: icon).font(.title3)
                    Text(title).font(.footnote.weight(.semibold)).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    /// A Lock Screen widget: a round Start Timer button with neutral text (X-103).
    public struct AuraStartLockScreenWidget: Widget {
        public static let kind = "eu.greymatter.auratrack7.widget.start"

        public init() {}

        public var body: some WidgetConfiguration {
            StaticConfiguration(kind: Self.kind, provider: AuraStartProvider()) { _ in
                AuraStartWidgetView()
                    .containerBackground(.fill.tertiary, for: .widget)
            }
            .configurationDisplayName("Start Timer")
            .description(
                "Starts the seizure timer. The medium size also has End Aura, End Seizure and Back to Usual Self."
            )
            .supportedFamilies([.accessoryCircular, .systemSmall, .systemMedium])
        }
    }
#endif

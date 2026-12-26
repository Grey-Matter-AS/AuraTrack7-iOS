// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI
import WidgetKit

/// A placeholder widget (N3): it shows the app name and reads no records. Real widgets (the
/// locked-screen start, the last seizure) come in later milestones and read only what the app
/// group allows (threat-model.md).
struct PlaceholderEntry: TimelineEntry {
    let date: Date
}

struct PlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> PlaceholderEntry { PlaceholderEntry(date: .now) }

    func getSnapshot(
        in context: Context, completion: @escaping @Sendable (PlaceholderEntry) -> Void
    ) {
        completion(PlaceholderEntry(date: .now))
    }

    func getTimeline(
        in context: Context, completion: @escaping @Sendable (Timeline<PlaceholderEntry>) -> Void
    ) {
        completion(Timeline(entries: [PlaceholderEntry(date: .now)], policy: .never))
    }
}

struct PlaceholderWidgetView: View {
    var body: some View {
        Text("AuraTrack7")
            .font(.headline)
    }
}

struct AuraTrack7Widgets: Widget {
    let kind = "eu.greymatter.auratrack7.placeholder"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PlaceholderProvider()) { _ in
            PlaceholderWidgetView()
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("AuraTrack7")
        .description("Placeholder. It shows no records.")
        .supportedFamilies([.systemSmall])
    }
}

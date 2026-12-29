// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI
import WidgetKit

/// What the Watch app shares with its complications: only the running recording's Start (N9).
/// No names, no records.
enum AuraWatchShared {
    static let group = "group.eu.greymatter.auratrack7"
    static let runningStartKey = "aura.watch.runningStartMs"

    static var runningStart: Date? {
        let ms = UserDefaults(suiteName: group)?.double(forKey: runningStartKey) ?? 0
        guard ms > 0 else { return nil }
        let start = Date(timeIntervalSince1970: ms / 1000)
        // Never past the 12-minute stop.
        return Date().timeIntervalSince(start) < 12 * 60 ? start : nil
    }
}

struct AuraWatchEntry: TimelineEntry {
    let date: Date
    let runningStart: Date?
}

struct AuraWatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> AuraWatchEntry {
        AuraWatchEntry(date: Date(), runningStart: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (AuraWatchEntry) -> Void) {
        completion(AuraWatchEntry(date: Date(), runningStart: AuraWatchShared.runningStart))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AuraWatchEntry>) -> Void)
    {
        let now = Date()
        guard let start = AuraWatchShared.runningStart else {
            completion(
                Timeline(entries: [AuraWatchEntry(date: now, runningStart: nil)], policy: .never))
            return
        }
        // Running, then back to Start once the 12-minute stop has passed.
        let end = start.addingTimeInterval(12 * 60)
        completion(
            Timeline(
                entries: [
                    AuraWatchEntry(date: now, runningStart: start),
                    AuraWatchEntry(date: end, runningStart: nil),
                ], policy: .never))
    }
}

struct AuraWatchComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AuraWatchEntry

    var body: some View {
        Group {
            if let start = entry.runningStart {
                running(start)
            } else {
                idle
            }
        }
        .widgetURL(URL(string: "auratrack7://watch"))
        .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder private var idle: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("Seizure Timer", systemImage: "timer").font(.headline)
                Text("Tap to open Start")
            }
        case .accessoryInline:
            Label("Seizure Timer", systemImage: "timer")
        case .accessoryCorner:
            Image(systemName: "timer")
                .font(.title2)
                .widgetLabel("Seizure Timer")
        default:
            Image(systemName: "timer")
                .font(.title2)
                .accessibilityLabel("Seizure Timer")
        }
    }

    @ViewBuilder private func running(_ start: Date) -> some View {
        let timer = Text(start, style: .timer).monospacedDigit()
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("Recording", systemImage: "record.circle").font(.headline)
                timer.font(.title2)
            }
            .privacySensitive()
        case .accessoryInline:
            Text("Recording \(start, style: .timer)").privacySensitive()
        case .accessoryCorner:
            Image(systemName: "record.circle")
                .font(.title2)
                .widgetLabel { timer }
                .privacySensitive()
        default:
            timer
                .font(.caption.bold())
                .multilineTextAlignment(.center)
                .privacySensitive()
        }
    }
}

/// Complications and Smart Stack (N9): the seizure timer, and the running recording's time.
struct AuraTrack7WatchWidgets: Widget {
    let kind = "eu.greymatter.auratrack7.watch.timer"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AuraWatchProvider()) { entry in
            AuraWatchComplicationView(entry: entry)
        }
        .configurationDisplayName("Seizure Timer")
        .description("Opens Start, and shows the time while a recording runs.")
        .supportedFamilies([
            .accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner,
        ])
    }
}

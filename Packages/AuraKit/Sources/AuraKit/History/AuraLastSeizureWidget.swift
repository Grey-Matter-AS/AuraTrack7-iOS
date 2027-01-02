// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import Foundation
    import SwiftUI
    import WidgetKit

    /// History's settings until Settings arrives (N12): the page size and the widget switch. Not
    /// record data, so they live in the app's own defaults.
    enum AuraHistoryPreferences {
        private static let pageSizeKey = "aura.history.pageSize"
        private static let widgetsKey = "aura.widgets.showLastSeizure"

        static var pageSize: Int {
            get {
                let stored = UserDefaults.standard.integer(forKey: pageSizeKey)
                return History.pageSizes.contains(stored) ? stored : History.defaultPageSize
            }
            set { UserDefaults.standard.set(newValue, forKey: pageSizeKey) }
        }

        static var showInWidgets: Bool {
            get { UserDefaults.standard.bool(forKey: widgetsKey) }
            set { UserDefaults.standard.set(newValue, forKey: widgetsKey) }
        }
    }

    /// The only thing the widget can read (X-107): when the last counted seizure started and how
    /// long it lasted. No type, no name, no notes. The app writes it after each change, only while
    /// "Show in Widgets" is on, and removes it otherwise; the sealed store stays closed to the
    /// widget.
    public struct AuraWidgetSnapshot: Codable, Sendable, Equatable {
        public var startMs: Int64
        public var seizureLengthSec: Int?
        public var isEmergencyStop: Bool

        static func file() -> URL? {
            FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: AuraLockedStart.appGroup
            )?
            .appendingPathComponent("Widgets", isDirectory: true)
            .appendingPathComponent("last-seizure.json")
        }

        /// Writes the snapshot (or removes it) and asks the widget to redraw when it changed.
        static func write(_ entry: History.Entry?, shown: Bool) {
            guard let url = file() else { return }
            let snapshot = shown ? entry.map(Self.init(entry:)) : nil
            guard snapshot != read() else { return }
            if let snapshot, let data = try? JSONEncoder().encode(snapshot) {
                try? FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(
                    to: url,
                    options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } else {
                try? FileManager.default.removeItem(at: url)
            }
            WidgetCenter.shared.reloadTimelines(ofKind: AuraLastSeizureWidget.kind)
        }

        public static func read() -> AuraWidgetSnapshot? {
            guard let url = file(), let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(AuraWidgetSnapshot.self, from: data)
        }

        init(entry: History.Entry) {
            startMs = entry.startMs
            seizureLengthSec = entry.seizureLengthSec
            isEmergencyStop = entry.isEmergencyStop
        }

        public init(startMs: Int64, seizureLengthSec: Int?, isEmergencyStop: Bool) {
            self.startMs = startMs
            self.seizureLengthSec = seizureLengthSec
            self.isEmergencyStop = isEmergencyStop
        }

        var start: Date { Date(timeIntervalSince1970: Double(startMs) / 1000) }

        /// `00:01:35`, `00:12:00+` when the timer stopped itself, or a dash without an end.
        var lengthText: String {
            if isEmergencyStop { return "00:12:00+" }
            guard let seconds = seizureLengthSec else { return "–" }
            return String(
                format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
    }

    struct AuraLastSeizureEntry: TimelineEntry {
        let date: Date
        let snapshot: AuraWidgetSnapshot?
    }

    struct AuraLastSeizureProvider: TimelineProvider {
        func placeholder(in context: Context) -> AuraLastSeizureEntry {
            AuraLastSeizureEntry(date: .now, snapshot: nil)
        }

        func getSnapshot(in context: Context, completion: @escaping (AuraLastSeizureEntry) -> Void)
        {
            // The widget gallery shows a made-up entry, never the person's own.
            let example = AuraWidgetSnapshot(
                startMs: Int64(Date.now.addingTimeInterval(-2 * 86_400).timeIntervalSince1970)
                    * 1000, seizureLengthSec: 95, isEmergencyStop: false)
            completion(
                AuraLastSeizureEntry(
                    date: .now, snapshot: context.isPreview ? example : AuraWidgetSnapshot.read()))
        }

        func getTimeline(
            in context: Context, completion: @escaping (Timeline<AuraLastSeizureEntry>) -> Void
        ) {
            let snapshot = AuraWidgetSnapshot.read()
            // One entry an hour for a day, so "2 days ago" stays true.
            let entries = (0..<24).map {
                AuraLastSeizureEntry(
                    date: Date.now.addingTimeInterval(Double($0) * 3600), snapshot: snapshot)
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }

    struct AuraLastSeizureWidgetView: View {
        @Environment(\.widgetFamily) private var family
        let entry: AuraLastSeizureEntry

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text("Last Entry").font(.headline)
                if let snapshot = entry.snapshot {
                    Text(Self.ago(snapshot.start, now: entry.date))
                        .font(.title3.bold())
                        .minimumScaleFactor(0.7)
                    if family == .systemMedium {
                        Text(snapshot.start.formatted(date: .abbreviated, time: .shortened))
                        Text("Length \(snapshot.lengthText)")
                    }
                } else {
                    Text("Open AuraTrack7")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // Hidden by the system while the phone is locked.
            .privacySensitive()
            .widgetURL(URL(string: "auratrack7://history"))
        }

        /// "2 days ago", in the person's language.
        static func ago(_ date: Date, now: Date) -> String {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .full
            return formatter.localizedString(for: date, relativeTo: max(now, date))
        }
    }

    /// The last seizure on the Home Screen (X-107): how long ago, and in the medium size when and
    /// how long. Neutral words; hidden while the phone is locked; empty unless the person turned
    /// on "Show in Widgets".
    public struct AuraLastSeizureWidget: Widget {
        public nonisolated static let kind = "eu.greymatter.auratrack7.widget.last"

        public init() {}

        public var body: some WidgetConfiguration {
            StaticConfiguration(kind: Self.kind, provider: AuraLastSeizureProvider()) { entry in
                AuraLastSeizureWidgetView(entry: entry)
                    .containerBackground(.fill.tertiary, for: .widget)
            }
            .configurationDisplayName("Last Entry")
            .description(
                "How long ago the last entry was. Turn it on in AuraTrack7, in Settings > History and Widgets."
            )
            .supportedFamilies([.systemSmall, .systemMedium])
        }
    }
#endif

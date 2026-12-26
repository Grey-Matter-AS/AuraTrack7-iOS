// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import AuraStore
    import SwiftUI

    /// Home: three round buttons, the last five seizures, and the cards that must appear
    /// (docs/AuraTrack7/ios-requirements.md section Home).
    public struct AuraHomeView: View {
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        @Environment(\.scenePhase) private var scenePhase
        let model: AuraAppModel
        @State private var showLogPast = false
        @State private var showSymptoms = false
        @State private var showSetUp = false

        public init(model: AuraAppModel) { self.model = model }

        private var showsRecording: Binding<Bool> {
            Binding(
                get: { model.controller?.session != nil },
                set: {
                    guard !$0 else { return }
                    model.controller?.dismiss()
                    // The finished recording joins the list as soon as it is saved.
                    Task {
                        await model.controller?.waitUntilSaved()
                        await model.refresh()
                    }
                })
        }

        public var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(AuraBrand.displayName)
                            .font(.largeTitle.bold())
                            .accessibilityIdentifier(AuraBrand.titleIdentifier)
                            .accessibilityAddTraits(.isHeader)

                        if let problem = model.storeProblem {
                            AuraEmergencyBanner(
                                title: "Something Is Wrong", message: LocalizedStringKey(problem))
                        }

                        // Three on one line at the usual text sizes, one under another from extra large up
                        if dynamicTypeSize >= .xLarge {
                            VStack(spacing: 16) { roundButtons }
                        } else {
                            HStack(alignment: .top, spacing: 8) { roundButtons }
                        }

                        cards
                        recentList
                    }
                    .padding()
                }
                // Under the recording screen the page is neither read nor tapped.
                .accessibilityHidden(model.controller?.session != nil)
                .navigationDestination(isPresented: $showSetUp) { AuraSetUpView(model: model) }
                .sheet(isPresented: $showLogPast) { AuraLogPastSeizureView(model: model) }
                .sheet(isPresented: $showSymptoms) { AuraSymptomsPlaceholderView() }
                .fullScreenCover(isPresented: showsRecording) {
                    if let controller = model.controller {
                        AuraRecordingView(controller: controller, quickNotes: model.quickNoteLabels)
                    }
                }
                .task { await model.load() }
                // Back in the app: take in anything started from the Lock Screen meanwhile.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await model.load() } }
                }
            }
        }

        @ViewBuilder private var roundButtons: some View {
            AuraRoundButton("Start Timer", systemImage: "play.fill", tint: .red) { model.start() }
            AuraRoundButton(
                "Log past seizure", systemImage: "clock.arrow.circlepath", tint: .orange
            ) {
                showLogPast = true
            }
            AuraRoundButton("Log Symptoms", systemImage: "list.bullet") { showSymptoms = true }
        }

        @ViewBuilder private var cards: some View {
            if needsSetUp {
                Button {
                    showSetUp = true
                } label: {
                    Label(
                        "Set-Up: Some Alerts Need Your Permission",
                        systemImage: "exclamationmark.triangle"
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .foregroundStyle(.primary)
                .accessibilityIdentifier("aura.home.setup")
            }
            if model.unknownRecords > 0 {
                Label(
                    "\(model.unknownRecords) records this device cannot show yet. They are kept and backed up.",
                    systemImage: "tray.full"
                )
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            }
        }

        private var needsSetUp: Bool {
            let p = model.permissions
            return p.notificationsAllowed == false || p.timeSensitiveAllowed == false
                || p.notificationsAllowed == nil
        }

        @ViewBuilder private var recentList: some View {
            Text("Last Seizures").font(.headline).accessibilityAddTraits(.isHeader)
            if model.recent.isEmpty {
                Text("No seizures recorded yet.")
            } else {
                VStack(spacing: 8) {
                    ForEach(model.recent) { AuraSeizureRow(item: $0) }
                }
            }
        }
    }

    /// One saved seizure: when, how long, and the badges.
    struct AuraSeizureRow: View {
        let item: AuraRecentSeizure

        private var length: String {
            if item.summary.isEmergencyStop { return "12:00+" }
            guard let sec = item.summary.seizureLengthSec else { return "–" }
            return String(format: "%d:%02d", sec / 60, sec % 60)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(
                        Date(timeIntervalSince1970: Double(item.summary.startMs) / 1000),
                        format: .dateTime.day().month().year().hour().minute())
                    Spacer()
                    Text(length).monospacedDigit().bold()
                }
                let badges = badgeTitles
                if !badges.isEmpty {
                    Text(badges.joined(separator: " · ")).font(.callout)
                }
            }
            .padding()
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
        }

        private var badgeTitles: [String] {
            var titles: [String] = []
            if item.flags.flags.contains(.longDuration) { titles.append(String(localized: "Long")) }
            if item.flags.flags.contains(.cluster) {
                titles.append(String(localized: "Cluster of \(item.flags.clusterCount)"))
            }
            if item.summary.isEmergencyStop {
                titles.append(String(localized: "The Timer Stopped Itself"))
            }
            if item.summary.cancelled { titles.append(String(localized: "Cancelled")) }
            if item.summary.isManualEntry { titles.append(String(localized: "Typed in Later")) }
            if item.summary.inProgress { titles.append(String(localized: "Still Recording")) }
            return titles
        }
    }

    /// Symptoms between seizures come with the editor (N8); this says so instead of a dead button.
    struct AuraSymptomsPlaceholderView: View {
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                Text("Symptoms between seizures arrive with the editor, in a later step.")
                    .padding()
                    .navigationTitle("Log Symptoms")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Close") { dismiss() } }
            }
        }
    }
#endif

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
        /// The editor open on top of Home (N8), and a seizure waiting to open in it.
        @State private var editor: AuraEditorModel?
        @State private var pendingEdit: String?
        @State private var detailId: String?

        public init(model: AuraAppModel) { self.model = model }

        private var showsRecording: Binding<Bool> {
            Binding(
                get: { model.controller?.session != nil },
                set: {
                    guard !$0 else { return }
                    model.controller?.dismiss()
                    // The finished recording joins the list as soon as it is saved, then the
                    // editor opens if "Add Details" was tapped.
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
                        detailsCards
                        recentList
                        betweenList
                    }
                    .padding()
                }
                // Under the recording screen the page is neither read nor tapped.
                .accessibilityHidden(model.controller?.session != nil)
                .navigationDestination(isPresented: $showSetUp) { AuraSetUpView(model: model) }
                .navigationDestination(
                    isPresented: Binding(
                        get: { detailId != nil }, set: { if !$0 { detailId = nil } })
                ) {
                    if let detailId {
                        AuraSeizureDetailView(
                            model: model, seizureId: detailId,
                            onEdit: { id in Task { await openEditor(id) } })
                    }
                }
                // Log past seizure, then its details, once the sheet has gone.
                .sheet(isPresented: $showLogPast, onDismiss: openPending) {
                    AuraLogPastSeizureView(model: model, onSaved: { pendingEdit = $0 })
                }
                .sheet(isPresented: $showSymptoms) { AuraBetweenSeizuresView(model: model) }
                .sheet(item: $editor) { editor in
                    AuraSeizureEditorView(
                        model: editor, onFinished: { Task { await model.refresh() } })
                }
                .fullScreenCover(isPresented: showsRecording, onDismiss: openPending) {
                    if let controller = model.controller {
                        AuraRecordingView(
                            controller: controller, quickNotes: model.quickNoteLabels,
                            onAddDetails: { pendingEdit = $0 })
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
                "Log Past Seizure", systemImage: "clock.arrow.circlepath", tint: .orange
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

        /// Opens the editor for a seizure that asked for it ("Add Details" after a recording, or
        /// Log past seizure), after its screen has closed and the recording is saved.
        private func openPending() {
            guard let id = pendingEdit else { return }
            pendingEdit = nil
            Task {
                await model.controller?.waitUntilSaved()
                await openEditor(id)
            }
        }

        private func openEditor(_ id: String) async {
            editor = await model.editor(for: id)
        }

        /// "Add details" for each seizure saved but not looked at yet (IOS-H-01), the newest
        /// three, then a count of the rest.
        @ViewBuilder private var detailsCards: some View {
            let waiting = model.needDetails
            ForEach(waiting.prefix(3)) { seizure in
                Button {
                    Task { await openEditor(seizure.id) }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Add Details", systemImage: "square.and.pencil").font(.headline)
                        Text(
                            seizure.recordedWhileLocked
                                ? "Recorded while locked, \(Self.when(seizure.start.atMs))"
                                : "Seizure of \(Self.when(seizure.start.atMs))")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .foregroundStyle(.primary)
                .accessibilityIdentifier("aura.home.addDetails.\(seizure.id)")
            }
            if waiting.count > 3 {
                Text("\(waiting.count - 3) more seizures are waiting for their details.")
            }
        }

        static func when(_ ms: Int64) -> String {
            Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                date: .abbreviated, time: .shortened)
        }

        @ViewBuilder private var betweenList: some View {
            if !model.betweenEntries.isEmpty {
                Text("Between Seizures").font(.headline).accessibilityAddTraits(.isHeader)
                VStack(spacing: 8) {
                    ForEach(model.betweenEntries.prefix(5)) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(AuraLabels.text(entry.symptomCode, custom: model.ownSymptoms))
                                Spacer()
                                Text(Self.when(entry.occurredAtMs)).font(.callout)
                            }
                            if let area = entry.area {
                                Text(AuraLabels.text(area.deepestCode)).font(.callout)
                            }
                            if !entry.notes.isEmpty { Text(verbatim: entry.notes).font(.callout) }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityElement(children: .combine)
                    }
                }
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
                    ForEach(model.recent) { item in
                        Button {
                            detailId = item.id
                        } label: {
                            AuraSeizureRow(item: item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("Opens the seizure."))
                        .accessibilityIdentifier("aura.home.seizure.\(item.id)")
                    }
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

    extension AuraEditorModel: Identifiable {
        nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
    }
#endif

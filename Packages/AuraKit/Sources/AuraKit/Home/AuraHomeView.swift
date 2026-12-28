// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import AuraStore
    import SwiftUI

    /// Home: three round buttons, the last five seizures, and the cards that must appear
    /// (docs/AuraTrack7/ios-requirements.md section Home).
    public struct AuraHomeView: View {
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize
        let model: AuraAppModel
        @State private var showLogPast = false
        @State private var showSymptoms = false
        @State private var showSetUp = false
        /// A seizure waiting for the editor once Log Past Seizure or the recording has closed.
        @State private var pendingEdit: String?
        @State private var detailId: String?
        @State private var deleting: String?

        public init(model: AuraAppModel) { self.model = model }

        /// The recording screen covers Home (the app switches to Home when one starts).
        private var showsRecording: Binding<Bool> {
            Binding(
                get: { model.controller?.session != nil },
                set: {
                    guard !$0 else { return }
                    model.controller?.dismiss()
                    // The finished recording joins the lists as soon as it is saved, then the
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
                        dosesCard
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
                            onEdit: { id in Task { await openEditor(id) } },
                            onDeleted: { self.detailId = nil })
                    }
                }
                // Log past seizure, then its details, once the sheet has gone.
                .sheet(isPresented: $showLogPast, onDismiss: openPending) {
                    AuraLogPastSeizureView(model: model, onSaved: { pendingEdit = $0 })
                }
                .sheet(isPresented: $showSymptoms) { AuraBetweenSeizuresView(model: model) }
                .auraDeleteConfirmation(model: model, id: $deleting)
                .fullScreenCover(isPresented: showsRecording, onDismiss: openPending) {
                    if let controller = model.controller {
                        AuraRecordingView(
                            controller: controller, quickNotes: model.quickNoteLabels,
                            onAddDetails: { pendingEdit = $0 })
                    }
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
        /// Log Past Seizure), after its screen has closed and the recording is saved.
        private func openPending() {
            guard let id = pendingEdit else { return }
            pendingEdit = nil
            Task {
                await model.controller?.waitUntilSaved()
                await openEditor(id)
            }
        }

        private func openEditor(_ id: String) async {
            await model.openEditor(id)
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

        /// The last five seizures (F-103): name, when, length and badges. Tap to open; touch and
        /// hold for View, Edit and Delete.
        /// Today's doses (F-104), when there are any.
        @ViewBuilder private var dosesCard: some View {
            if !model.todayRows().isEmpty {
                Text("Today's Doses").font(.headline).accessibilityAddTraits(.isHeader)
                AuraDosePanel(model: model)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            }
        }

        @ViewBuilder private var recentList: some View {
            Text("Last Seizures").font(.headline).accessibilityAddTraits(.isHeader)
            let recent = model.historyEntries.prefix(5).compactMap { model.seizures[$0.id] }
            if recent.isEmpty {
                Text("No seizures recorded yet.")
            } else {
                let flags = History.dangerFlags(model.historyEntries, plan: model.plan)
                VStack(spacing: 8) {
                    ForEach(recent) { seizure in
                        Button {
                            detailId = seizure.id
                        } label: {
                            AuraSeizureListRow(
                                model: model, seizure: seizure, flags: flags[seizure.id]
                            )
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text("Opens the seizure."))
                        .accessibilityIdentifier("aura.home.seizure.\(seizure.id)")
                        .contextMenu {
                            Button("View", systemImage: "doc.text") { detailId = seizure.id }
                            if seizure.status != "in_progress" {
                                Button("Edit", systemImage: "square.and.pencil") {
                                    Task { await openEditor(seizure.id) }
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    deleting = seizure.id
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    extension AuraEditorModel: Identifiable {
        nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
    }
#endif

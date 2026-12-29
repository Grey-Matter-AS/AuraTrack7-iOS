// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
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
                        AuraWordmark()

                        // From two people on: who is being recorded for (F-111).
                        if model.showsPeople {
                            AuraPersonSwitcher(model: model)
                        }

                        if let problem = model.storeProblem {
                            AuraEmergencyBanner(
                                title: "Something Is Wrong", message: LocalizedStringKey(problem))
                        }

                        watchCard

                        // Three on one line at the usual text sizes, one under another from extra large up
                        if dynamicTypeSize >= .xLarge {
                            VStack(spacing: 16) { roundButtons }
                        } else {
                            HStack(alignment: .top, spacing: 8) { roundButtons }
                        }

                        cards
                        detailsCards
                        dosesCard
                        supplyCard
                        moduleCards
                        recentList
                        betweenList
                    }
                    .padding()
                }
                // Under the recording screen the page is neither read nor tapped.
                .accessibilityHidden(model.controller?.session != nil)
                .navigationDestination(isPresented: $showSetUp) {
                    AuraPermissionsView(model: model)
                }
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
                            onAddDetails: { pendingEdit = $0 },
                            personName: model.showsPeople ? auraDisplayName(model.patient) : nil,
                            haptics: model.settings.bool("recordingHaptics"), model: model)
                    }
                }
            }
        }

        @ViewBuilder private var roundButtons: some View {
            AuraRoundButton("Start Timer", systemImage: "play.fill", tint: .red) { model.start() }
            AuraRoundButton(
                "Log a Past Seizure", systemImage: "clock.arrow.circlepath", tint: .orange
            ) {
                showLogPast = true
            }
            AuraRoundButton("Add Between-Seizure Note", systemImage: "list.bullet") {
                showSymptoms = true
            }
        }

        @ViewBuilder private var cards: some View {
            if needsSetUp {
                Button {
                    showSetUp = true
                } label: {
                    Label(
                        "Some Alerts Need Your Permission",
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

        /// The current trip, What's New once per version, the backup reminder when due, and the
        /// wellbeing and EEG cards while they are on (N12).
        @ViewBuilder private var moduleCards: some View {
            // During a trip, first: the local number (N12.15).
            if let trip = model.currentTrip {
                AuraTripHomeCard(model: model, trip: trip)
            }
            if model.settings.string("whatsNewSeen") != AuraVersion.current {
                AuraWhatsNewCard(model: model)
            }
            if model.autoBackupFailed {
                AuraAutoBackupFailedCard(model: model)
            }
            let backup = model.backupReminder
            if backup.due {
                AuraBackupReminderCard(model: model, state: backup)
            }
            if model.wellbeingOn {
                AuraWellbeingCard(model: model)
            }
            if model.eegOn {
                AuraEegCard(model: model)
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
        /// A recording timed on the Apple Watch (N9 part 1): the time since Start, from the Watch's
        /// own Start, so it matches the Watch. The taps stay on the Watch.
        @ViewBuilder private var watchCard: some View {
            if let session = model.watchRecordingRunning {
                let start = Date(timeIntervalSince1970: Double(session.startMs) / 1000)
                VStack(alignment: .leading, spacing: 6) {
                    Label("Recording on Apple Watch", systemImage: "applewatch")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Text(timerInterval: start...start.addingTimeInterval(720), countsDown: false)
                        .font(.title.monospacedDigit().bold())
                    Text(
                        "The phases are tapped on the Watch. The recording comes here when it ends."
                    )
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("aura.home.watchRecording")
            }
        }

        /// Medications running low or needing a count (N11b), each opening its page.
        @ViewBuilder private var supplyCard: some View {
            let low = model.lowSupply
            if !low.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Running Low", systemImage: "shippingbox")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(low) { medication in
                        NavigationLink {
                            AuraMedicationDetailView(model: model, medicationId: medication.id)
                        } label: {
                            Text(verbatim: lowText(medication))
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .accessibilityIdentifier("aura.home.lowSupply.\(medication.id)")
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            }
        }

        private func lowText(_ medication: Medication) -> String {
            guard let state = model.supplyState(medication) else { return medication.name }
            if state.needsCount {
                return String(localized: "\(medication.name): count again")
            }
            let days = state.daysLeft ?? 0
            return days == 1
                ? String(localized: "\(medication.name): about 1 day left")
                : String(localized: "\(medication.name): about \(days) days left")
        }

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

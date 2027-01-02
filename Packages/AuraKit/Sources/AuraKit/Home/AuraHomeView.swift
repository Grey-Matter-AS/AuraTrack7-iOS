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
        /// The width the start section has: in a narrow window the round buttons go one under
        /// another rather than off the edges.
        @State private var startWidth: CGFloat = 0
        @Environment(\.horizontalSizeClass) private var sizeClass
        let model: AuraAppModel
        /// The window's own sheets and editor (N19 S4); the menu bar opens them too.
        @Environment(AuraWindowState.self) private var window
        /// A seizure waiting for the editor once Log Past Seizure or the recording has closed.
        @State private var pendingEdit: String?
        @State private var detailId: String?
        /// The EEG diary opened from its card.
        @State private var eegSessionId: String?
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
            @Bindable var window = window
            NavigationStack {
                Group {
                    if twoColumns {
                        // iPad, a wide window (N19): what to do on the left (Start Timer, the
                        // person, notices), what has happened on the right. Each column scrolls
                        // on its own, so Start Timer never scrolls away.
                        HStack(alignment: .top, spacing: 0) {
                            List {
                                if !showsRecording.wrappedValue {
                                    startSection
                                    watchSection
                                    sharingSection
                                    setUpSection
                                    detailsSection
                                    noticeSections
                                }
                            }
                            List {
                                if !showsRecording.wrappedValue {
                                    dosesSection
                                    supplySection
                                    careSections
                                    recentSection
                                    betweenSection
                                }
                            }
                        }
                    } else {
                        // A grouped list, as Apple's own apps: the round buttons on the page itself,
                        // then one section per thing to look at.
                        List {
                            // Under the recording screen the rows are not drawn: hidden from
                            // accessibility they would still be found under it, as the modifier
                            // does not reach the list's rows. The recording screen covers the whole
                            // page meanwhile.
                            if !showsRecording.wrappedValue {
                                startSection
                                watchSection
                                sharingSection
                                setUpSection
                                detailsSection
                                dosesSection
                                supplySection
                                moduleSections
                                recentSection
                                betweenSection
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                // Every label on Home wraps: the cards' words are never cut short.
                .labelStyle(.auraWrapping)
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
                .navigationDestination(
                    isPresented: Binding(
                        get: { eegSessionId != nil }, set: { if !$0 { eegSessionId = nil } })
                ) {
                    if let eegSessionId {
                        AuraEegSessionView(model: model, sessionId: eegSessionId)
                    }
                }
                // Log past seizure, then its details, once the sheet has gone.
                .sheet(isPresented: $window.showLogPast, onDismiss: openPending) {
                    AuraLogPastSeizureView(model: model, onSaved: { pendingEdit = $0 })
                }
                .sheet(isPresented: $window.showBetweenNote) {
                    AuraBetweenSeizuresView(model: model)
                }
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

        /// The wordmark, the person, problems and the three round buttons.
        private var startSection: some View {
            Section {
                VStack(alignment: .leading, spacing: 20) {
                    // The logo at its size, or smaller where a narrow window has no room for it.
                    ViewThatFits(in: .horizontal) {
                        AuraWordmark()
                        AuraWordmark(font: .headline, markSize: 28)
                        AuraWordmark(font: .subheadline, markSize: 22)
                    }

                    // From two people on: who is being recorded for (F-111).
                    if model.showsPeople {
                        AuraPersonSwitcher(model: model)
                    }

                    if let problem = model.storeProblem {
                        AuraEmergencyBanner(
                            title: "Something Is Wrong",
                            message: LocalizedStringKey(problem))
                    }

                    // In a Care Circle, a device records only for the people it holds
                    // (care-circle.md rule 20): until someone is linked, it says so.
                    if model.holdsNoOne {
                        Label {
                            Text(
                                "No one is linked to you yet. When you are linked to a person in the Care Circle, their records appear here and you can record for them."
                            )
                        } icon: {
                            Image(systemName: "person.2.slash")
                        }
                        .accessibilityIdentifier("aura.home.noOne")
                    } else if dynamicTypeSize >= .xLarge || (startWidth > 0 && startWidth < 300) {
                        // Three on one line at the usual text sizes, one under another from extra
                        // large up or in a window too narrow for three.
                        VStack(spacing: 16) { roundButtons }
                    } else {
                        HStack(alignment: .top, spacing: 8) { roundButtons }
                    }
                }
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.width
                } action: {
                    startWidth = $0
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }
        }

        /// Two columns at regular width, unless the text is so large that half a screen would
        /// squeeze it; then one, as on iPhone.
        private var twoColumns: Bool {
            AuraDevice.isPad && sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
        }

        @ViewBuilder private var roundButtons: some View {
            AuraRoundButton("Start Timer", systemImage: "play.fill", tint: .red) { model.start() }
                .accessibilityIdentifier("aura.home.start")
            AuraRoundButton(
                "Log a Past Seizure", systemImage: "clock.arrow.circlepath", tint: .orange
            ) {
                window.showLogPast = true
            }
            AuraRoundButton("Add Between-Seizure Note", systemImage: "list.bullet") {
                window.showBetweenNote = true
            }
        }

        /// Permissions the alerts need, and records this version cannot show yet.
        @ViewBuilder private var setUpSection: some View {
            if model.unfinishedSetUp {
                Section {
                    Button {
                        window.setUp = .first
                    } label: {
                        AuraRowLabel(title: "Finish Setting Up", systemImage: "person.crop.circle")
                    }
                    .accessibilityIdentifier("aura.home.finishSetUp")
                } footer: {
                    Text(
                        "Add who the app is for and their name. You can record seizures in the meantime."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            if let careCircle = model.careCircle, !careCircle.versionPauses.isEmpty {
                // D-34: devices of different versions share nothing, not even seizure alerts,
                // until the older one is updated. Shown until then, never dismissed.
                Section {
                    if careCircle.needsUpdate {
                        AuraRowLabel(
                            title:
                                "Update AuraTrack7 to keep sharing with your Care Circle. Seizure alerts to your Care Circle are paused until then.",
                            systemImage: "exclamationmark.triangle.fill", iconTint: .orange)
                        if let url = AuraAppStoreLink.url {
                            Link("Update in the App Store", destination: url)
                                .accessibilityIdentifier("aura.home.versionPause.update")
                        }
                    } else {
                        AuraRowLabel(
                            title:
                                "Seizure alerts to your Care Circle are paused until \(careCircle.outdatedDevices.formatted(.list(type: .and))) is updated.",
                            systemImage: "exclamationmark.triangle.fill", iconTint: .orange)
                    }
                }
                .accessibilityIdentifier("aura.home.versionPause")
            }
            if model.damagedItems > 0 {
                Section {
                    AuraRowLabel(
                        title:
                            "\(model.damagedItems) saved items are damaged and could not be read. They were set apart on this device, not deleted.",
                        systemImage: "exclamationmark.triangle")
                }
                .accessibilityIdentifier("aura.home.damaged")
            }
            if model.alertKitNotSaved {
                Section {
                    AuraRowLabel(
                        title:
                            "Alerts from your Care Circle could not be set up on this device. AuraTrack7 tries again when it opens; if this stays, restart the device.",
                        systemImage: "exclamationmark.triangle.fill", iconTint: .orange)
                }
                .accessibilityIdentifier("aura.home.alertKitNotSaved")
            }
            if !model.watchItemsNotSaved.isEmpty {
                Section {
                    AuraRowLabel(
                        title:
                            "\(model.watchItemsNotSaved.count) entries from the Apple Watch could not be saved yet. Keep AuraTrack7 open; it tries again, and they are lost if it is closed first.",
                        systemImage: "exclamationmark.triangle.fill", iconTint: .orange)
                }
                .accessibilityIdentifier("aura.home.watchItemsNotSaved")
            }
            if needsSetUp || model.unknownRecords > 0 {
                Section {
                    if needsSetUp {
                        NavigationLink {
                            AuraPermissionsView(model: model)
                        } label: {
                            AuraRowLabel(
                                title: "Some Alerts Need Your Permission",
                                systemImage: "exclamationmark.triangle.fill", iconTint: .orange)
                        }
                        .accessibilityIdentifier("aura.home.setup")
                    }
                    if model.unknownRecords > 0 {
                        AuraRowLabel(
                            title:
                                "\(model.unknownRecords) records cannot be shown in this version of the app. They are kept and included in backups.",
                            systemImage: "tray.full")
                    }
                }
            }
        }

        /// The current trip, What's New once per version, the backup reminder when due, and the
        /// wellbeing and EEG cards while they are on (N12), each in a section of its own.
        @ViewBuilder private var moduleSections: some View {
            noticeSections
            careSections
        }

        /// The trip, What's New and the backup cards: things to act on, beside Start Timer.
        @ViewBuilder private var noticeSections: some View {
            // During a trip, first: the local number (N12.15).
            if let trip = model.currentTrip {
                Section { AuraTripHomeCard(model: model, trip: trip) }
            }
            if model.settings.string("whatsNewSeen") != AuraVersion.current {
                Section { AuraWhatsNewCard(model: model) }
            }
            if model.autoBackupFailed {
                Section { AuraAutoBackupFailedCard(model: model) }
            }
            let backup = model.backupReminder
            if backup.due {
                Section { AuraBackupReminderCard(model: model, state: backup) }
            }
        }

        /// The wellbeing and EEG cards while they are on.
        @ViewBuilder private var careSections: some View {
            if model.wellbeingOn {
                Section {
                    AuraWellbeingCard(model: model)
                } header: {
                    AuraSectionHeader("Wellbeing")
                }
            }
            if model.eegOn {
                Section { AuraEegCard(model: model, onOpen: { eegSessionId = $0 }) }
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
            await window.openEditor(id, in: model)
        }

        /// "Add details" for each seizure saved but not looked at yet (IOS-H-01), the newest
        /// three, then a count of the rest.
        @ViewBuilder private var detailsSection: some View {
            let waiting = model.needDetails
            if !waiting.isEmpty {
                Section {
                    ForEach(waiting.prefix(3)) { seizure in
                        Button {
                            Task { await openEditor(seizure.id) }
                        } label: {
                            AuraRowLabel(
                                title: seizure.recordedWhileLocked
                                    ? "Recorded while locked, \(Self.when(seizure.start.atMs))"
                                    : "Seizure of \(Self.when(seizure.start.atMs))",
                                systemImage: "square.and.pencil")
                        }
                        .accessibilityHint(Text("Adds its details."))
                        .accessibilityIdentifier("aura.home.addDetails.\(seizure.id)")
                    }
                } header: {
                    AuraSectionHeader("Add Details")
                } footer: {
                    if waiting.count > 3 {
                        Text(
                            "Details still to add for ^[\(waiting.count - 3) more seizure](inflect: true)."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
        }

        static func when(_ ms: Int64) -> String {
            Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                date: .abbreviated, time: .shortened)
        }

        @ViewBuilder private var betweenSection: some View {
            if !model.betweenEntries.isEmpty {
                Section {
                    ForEach(model.betweenEntries.prefix(5)) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(AuraLabels.text(entry.symptomCode, custom: model.ownSymptoms))
                                Spacer()
                                Text(Self.when(entry.occurredAtMs)).font(.callout)
                            }
                            if let place = AuraLabels.places(
                                entry.places, direction: entry.direction)
                            {
                                Text(place).font(.callout)
                            }
                            if !entry.notes.isEmpty { Text(verbatim: entry.notes).font(.callout) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    AuraSectionHeader("Between Seizures")
                }
            }
        }

        private var needsSetUp: Bool {
            let p = model.permissions
            return p.notificationsAllowed == false || p.timeSensitiveAllowed == false
                || p.notificationsAllowed == nil
        }

        /// The Care Circle's notices (D-33, N16c): only in a circle, only when there is something
        /// to say.
        @ViewBuilder private var sharingSection: some View {
            if let careCircle = model.careCircle, careCircle.sharesInCareCircle {
                Section {
                    AuraCareNotices(model: model, careCircle: careCircle)
                }
            }
        }

        /// A recording timed on the Apple Watch (N9 part 1): the time since Start, from the Watch's
        /// own Start, so it matches the Watch. The taps stay on the Watch.
        @ViewBuilder private var watchSection: some View {
            if let session = model.watchRecordingRunning {
                let start = Date(timeIntervalSince1970: Double(session.startMs) / 1000)
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Recording on Apple Watch", systemImage: "applewatch")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Text(
                            timerInterval: start...start.addingTimeInterval(720), countsDown: false
                        )
                        .font(.title.monospacedDigit().bold())
                        Text(
                            "Tap the phases on the watch. The recording appears here when the watch sends it."
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("aura.home.watchRecording")
                }
            }
        }

        /// Medications running low or needing a count (N11b), each opening its page.
        @ViewBuilder private var supplySection: some View {
            let low = model.lowSupply
            if !low.isEmpty {
                Section {
                    ForEach(low) { medication in
                        NavigationLink {
                            AuraMedicationDetailView(model: model, medicationId: medication.id)
                        } label: {
                            Text(verbatim: lowText(medication))
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .accessibilityIdentifier("aura.home.lowSupply.\(medication.id)")
                    }
                } header: {
                    AuraSectionHeader("Running Low")
                }
            }
        }

        private func lowText(_ medication: Medication) -> String {
            guard let state = model.supplyState(medication) else { return medication.name }
            if state.needsCount {
                return String(localized: "\(medication.name): count what is left")
            }
            let days = state.daysLeft ?? 0
            return days == 1
                ? String(localized: "\(medication.name): about 1 day left")
                : String(localized: "\(medication.name): about \(days) days left")
        }

        /// Today's doses (F-104), when there are any.
        @ViewBuilder private var dosesSection: some View {
            if !model.todayRows().isEmpty {
                Section {
                    AuraDosePanel(model: model)
                } header: {
                    AuraSectionHeader("Today's Doses")
                }
            }
        }

        /// The last five seizures (F-103): name, when, length and badges. Tap to open; touch and
        /// hold, or swipe, for View, Edit and Delete, as in History.
        @ViewBuilder private var recentSection: some View {
            let recent = model.historyEntries.prefix(5).compactMap { model.seizures[$0.id] }
            let flags = History.dangerFlags(model.historyEntries, plan: model.plan)
            Section {
                if recent.isEmpty {
                    Text("No seizures recorded yet.")
                }
                ForEach(recent) { seizure in
                    Button {
                        detailId = seizure.id
                    } label: {
                        AuraSeizureListRow(model: model, seizure: seizure, flags: flags[seizure.id])
                    }
                    .tint(.primary)
                    .accessibilityHint(Text("Opens the seizure."))
                    .accessibilityIdentifier("aura.home.seizure.\(seizure.id)")
                    .swipeActions(edge: .trailing) {
                        if seizure.status != "in_progress" {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                deleting = seizure.id
                            }
                            Button("Edit", systemImage: "square.and.pencil") {
                                Task { await openEditor(seizure.id) }
                            }
                            .tint(.blue)
                        }
                    }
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
            } header: {
                AuraSectionHeader("Last Seizures")
            }
        }
    }

    extension AuraEditorModel: Identifiable {
        nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
    }
#endif

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// Shared wording for the diary.
    enum AuraEegText {
        static func title(_ session: EegSession) -> String {
            session.title.isEmpty ? String(localized: "EEG Session") : session.title
        }

        static func length(_ seconds: Int) -> String {
            Duration.seconds(seconds).formatted(
                .units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        }

        static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

        static func time(_ ms: Int64) -> String {
            date(ms).formatted(date: .omitted, time: .shortened)
        }

        /// The time, and the recorder's time when the clock was checked (D10).
        static func times(_ ms: Int64, session: EegSession) -> String {
            guard let offset = session.recorderOffsetSec else { return time(ms) }
            let recorder = date(EegDiary.recorderMs(ms, offsetSec: offset)).formatted(
                date: .omitted, time: .standard)
            return String(localized: "\(time(ms)) (recorder \(recorder))")
        }

        static func presetName(_ preset: String) -> String {
            switch preset {
            case "2h": String(localized: "2 Hours")
            case "4h": String(localized: "4 Hours")
            case "24h": String(localized: "24 Hours")
            case "48h": String(localized: "48 Hours")
            case "72h": String(localized: "72 Hours")
            default: String(localized: "Other")
            }
        }

        static func activityName(_ activity: EegActivity) -> String {
            if activity.kind == EegActivity.event {
                return String(localized: "Felt Something Unusual")
            }
            if let code = activity.activityCode, !code.isEmpty { return AuraLabels.text(code) }
            return activity.customText.isEmpty ? String(localized: "Activity") : activity.customText
        }

        /// The quick entries on the session screen and the Watch: the commonest ones.
        static let quickCodes = [
            "activity.went_to_bed", "activity.woke_up", "activity.eating_drinking",
        ]
    }

    /// What a sheet of the diary shows.
    enum AuraEegSheet: Identifiable {
        case add(String?)
        case edit(EegActivity)
        case event(EegActivity?)
        case clock

        var id: String {
            switch self {
            case .add(let code): "add.\(code ?? "")"
            case .edit(let entry): "edit.\(entry.id)"
            case .event(let entry): "event.\(entry?.id ?? "")"
            case .clock: "clock"
            }
        }
    }

    /// The Home card while the EEG diary is on (F-107): start a session, or what is running.
    struct AuraEegCard: View {
        let model: AuraAppModel
        /// Opens the running diary: Home pushes it (a button, not a link in the row: on an iPad's
        /// Home the system draws a link as a plain row, under 44 points).
        var onOpen: (String) -> Void = { _ in }
        @State private var starting = false
        @State private var sheet: AuraEegSheet?

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if let session = model.activeEegSession {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: AuraEegText.title(session)).font(.headline)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(
                                "Running for \(AuraEegText.length(EegDiary.elapsedSec(startMs: session.startMs, nowMs: Int64(context.date.timeIntervalSince1970 * 1000))))"
                            )
                            .fixedSize(horizontal: false, vertical: true)
                            if let end = session.plannedEndMs {
                                Text(
                                    "Planned to end \(AuraEegText.date(end).formatted(date: .abbreviated, time: .shortened))"
                                )
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    ForEach(model.openEegEntries(in: session.id)) { open in
                        HStack(alignment: .firstTextBaseline) {
                            Text(
                                "Now: \(AuraEegText.activityName(open)), since \(AuraEegText.time(open.startMs))"
                            )
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Finished") { Task { _ = await model.finishEegEntry(open) } }
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                                .foregroundStyle(.primary)
                                .accessibilityLabel(
                                    Text("Finished: \(AuraEegText.activityName(open))")
                                )
                                .accessibilityIdentifier("aura.home.eegFinished")
                        }
                    }
                    ViewThatFits {
                        HStack { buttons(session) }
                        VStack(alignment: .leading) { buttons(session) }
                    }
                } else {
                    Text("EEG Diary").font(.headline)
                    // Filled in the app's slate, as Check In.
                    Button("Start an EEG Session") { starting = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.home.eegStart")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(isPresented: $starting) {
                NavigationStack { AuraEegStartForm(model: model) }
            }
            .sheet(item: $sheet) { sheet in
                if let session = model.activeEegSession {
                    AuraEegSheetContent(model: model, session: session, sheet: sheet)
                }
            }
        }

        @ViewBuilder
        private func buttons(_ session: EegSession) -> some View {
            // Filled in the app's slate, as Check In.
            Button("Add an Entry") { sheet = .add(nil) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("aura.home.eegAdd")
            Button("Felt Something Unusual") { sheet = .event(nil) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("aura.home.eegEvent")
            Button("Open the Diary") { onOpen(session.id) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("aura.home.eegOpen")
        }
    }

    /// The sheets of the diary, in a navigation stack each.
    struct AuraEegSheetContent: View {
        let model: AuraAppModel
        let session: EegSession
        let sheet: AuraEegSheet

        var body: some View {
            NavigationStack {
                switch sheet {
                case .add(let code):
                    AuraEegEntryForm(model: model, session: session, entry: nil, presetCode: code)
                case .edit(let entry):
                    if entry.kind == EegActivity.event {
                        AuraEegEventForm(model: model, session: session, entry: entry)
                    } else {
                        AuraEegEntryForm(model: model, session: session, entry: entry)
                    }
                case .event(let entry):
                    AuraEegEventForm(model: model, session: session, entry: entry)
                case .clock:
                    AuraEegClockForm(model: model, session: session)
                }
            }
        }
    }

    /// More → EEG Diary (F-581): the running session and the earlier ones.
    struct AuraEegDiaryView: View {
        let model: AuraAppModel
        @State private var starting = false

        var body: some View {
            List {
                Section {
                    if let session = model.activeEegSession {
                        AuraSplitLink(id: "session.\(session.id)") {
                            AuraEegSessionView(model: model, sessionId: session.id)
                        } label: {
                            sessionRow(session, running: true)
                        }
                        .accessibilityIdentifier("aura.eeg.running")
                    } else {
                        Button {
                            starting = true
                        } label: {
                            AuraRowLabel(title: "Start an EEG Session", systemImage: "play.circle")
                        }
                        .accessibilityIdentifier("aura.eeg.start")
                    }
                }
                Section {
                    let earlier = model.eegSessions.filter { !$0.isActive }
                    if earlier.isEmpty { Text("No earlier sessions.") }
                    ForEach(earlier) { session in
                        AuraSplitLink(id: "session.\(session.id)") {
                            AuraEegSessionView(model: model, sessionId: session.id)
                        } label: {
                            sessionRow(session, running: false)
                        }
                    }
                } header: {
                    AuraSectionHeader("Earlier Sessions")
                }
            }
            .navigationTitle("EEG Diary")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $starting) {
                NavigationStack { AuraEegStartForm(model: model) }
            }
        }

        private func sessionRow(_ session: EegSession, running: Bool) -> some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: AuraEegText.title(session)).font(.headline)
                Text(
                    running
                        ? "Running since \(AuraEegText.date(session.startMs).formatted(date: .abbreviated, time: .shortened))"
                        : "\(AuraEegText.date(session.startMs).formatted(date: .abbreviated, time: .shortened))"
                )
                .font(.callout)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }

    /// One session (F-582, F-583, N12d D11): quick entries, what is still going, the drawn
    /// timeline with a zoom, and the same entries as a list in time order with the doses.
    struct AuraEegSessionView: View {
        let model: AuraAppModel
        let sessionId: String
        @Environment(\.dismiss) private var dismiss
        @State private var sheet: AuraEegSheet?
        @State private var deletingEntry: EegActivity?
        @State private var deletingSession = false
        @State private var confirmEnd = false
        @State private var zoom: Double? = 6 * 3600
        @State private var tapped: Date?

        private var session: EegSession? { model.eegSessions.first { $0.id == sessionId } }

        /// One line of the list: an entry or a dose.
        private enum Line: Identifiable {
            case entry(EegActivity)
            case dose(DoseLog)

            var id: String {
                switch self {
                case .entry(let entry): "e.\(entry.id)"
                case .dose(let dose): "d.\(dose.id)"
                }
            }

            var atMs: Int64 {
                switch self {
                case .entry(let entry): entry.startMs
                case .dose(let dose): dose.takenAtMs
                }
            }
        }

        var body: some View {
            List {
                if let session {
                    facts(session)
                    if session.isActive { quick(session) }
                    let open = model.openEegEntries(in: session.id)
                    if session.isActive && !open.isEmpty {
                        Section {
                            ForEach(open) { entry in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(
                                        "\(AuraEegText.activityName(entry)), since \(AuraEegText.time(entry.startMs))"
                                    )
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    Button("Finished") {
                                        Task { _ = await model.finishEegEntry(entry) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.large)
                                    .foregroundStyle(.primary)
                                    .accessibilityLabel(
                                        Text("Finished: \(AuraEegText.activityName(entry))")
                                    )
                                    .accessibilityIdentifier("aura.eeg.finished")
                                }
                            }
                        } header: {
                            AuraSectionHeader("Still Going")
                        }
                    }
                    Section {
                        Picker("Show", selection: $zoom) {
                            Text("2 h").tag(Double?.some(2 * 3600))
                            Text("6 h").tag(Double?.some(6 * 3600))
                            Text("24 h").tag(Double?.some(24 * 3600))
                            Text("All").tag(Double?.none)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("aura.eeg.zoom")
                        AuraEegTimelineChart(
                            input: .init(
                                session: session, entries: model.eegItems(of: session.id),
                                doses: model.eegDoses(in: session), nowMs: model.currentMs,
                                catalogue: model.catalogue),
                            visibleSeconds: zoom,
                            onSelect: { id in
                                if let entry = model.eegItems(of: session.id).first(where: {
                                    $0.id == id && $0.kind != EegActivity.seizureReference
                                }) {
                                    sheet = .edit(entry)
                                }
                            },
                            selected: $tapped
                        )
                        .auraChartZoom(
                            zoomScale(session), maxScale: 48, identifier: "aura.eeg.timeline"
                        )
                        .padding(.vertical, 4)
                        Text(
                            "Bars are entries, faint until they end. Diamonds are moments, red triangles are seizures and things felt, and squares are doses. Tap one to change it."
                        )
                        .font(.callout)
                    } header: {
                        AuraSectionHeader("Timeline")
                    }
                    Section {
                        let lines = self.lines(session)
                        if lines.isEmpty { Text("Nothing added yet.") }
                        ForEach(lines) { line in
                            switch line {
                            case .entry(let entry): row(entry, session: session)
                            case .dose(let dose): doseRow(dose, session: session)
                            }
                        }
                    } header: {
                        AuraSectionHeader("What Happened")
                    }
                    Section {
                        if session.isActive {
                            Button {
                                confirmEnd = true
                            } label: {
                                AuraRowLabel(
                                    title: "End the Session", systemImage: "flag.checkered")
                            }
                            .accessibilityIdentifier("aura.eeg.end")
                        }
                        Button {
                            deletingSession = true
                        } label: {
                            AuraRowLabel(
                                title: "Delete This Session", systemImage: "trash", iconTint: .red)
                        }
                        .accessibilityIdentifier("aura.eeg.delete")
                    }
                } else {
                    Text("This session is no longer there.")
                }
            }
            .navigationTitle(session.map(AuraEegText.title) ?? String(localized: "EEG Session"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { sheet in
                if let session {
                    AuraEegSheetContent(model: model, session: session, sheet: sheet)
                }
            }
            .confirmationDialog(
                "End the session?", isPresented: $confirmEnd, titleVisibility: .visible
            ) {
                Button("End the Session") { Task { _ = await model.endEegSession(sessionId) } }
                    .accessibilityIdentifier("aura.eeg.endConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Anything still going also ends now.")
            }
            .alert("Delete this session?", isPresented: $deletingSession) {
                Button("Delete", role: .destructive) {
                    Task {
                        if await model.deleteEegSession(sessionId) { dismiss() }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "The session and its entries will be removed. The seizures stay in History."
                )
            }
            .alert(
                "Delete this entry?",
                isPresented: Binding(
                    get: { deletingEntry != nil }, set: { if !$0 { deletingEntry = nil } }),
                presenting: deletingEntry
            ) { entry in
                Button("Delete", role: .destructive) {
                    Task { _ = await model.deleteEegActivity(entry.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("It will be removed from the diary. This cannot be undone.")
            }
        }

        private func lines(_ session: EegSession) -> [Line] {
            (model.eegItems(of: session.id).map(Line.entry)
                + model.eegDoses(in: session).map(Line.dose))
                .sorted { ($0.atMs, $0.id) < ($1.atMs, $1.id) }
        }

        @ViewBuilder
        private func facts(_ session: EegSession) -> some View {
            Section {
                LabeledContent("Started") {
                    Text(
                        AuraEegText.date(session.startMs).formatted(
                            date: .abbreviated, time: .shortened)
                    )
                    .foregroundStyle(.primary)
                }
                if let end = session.actualEndMs ?? session.plannedEndMs {
                    LabeledContent(session.actualEndMs == nil ? "Planned End" : "Ended") {
                        Text(AuraEegText.date(end).formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(.primary)
                    }
                }
                if let offset = session.recorderOffsetSec {
                    LabeledContent("Recorder Clock") {
                        Text(Self.offsetText(offset)).foregroundStyle(.primary)
                    }
                    .accessibilityIdentifier("aura.eeg.clock")
                } else if session.isActive {
                    Button {
                        sheet = .clock
                    } label: {
                        AuraRowLabel(title: "Check the Recorder's Clock", systemImage: "clock")
                    }
                    .accessibilityIdentifier("aura.eeg.checkClock")
                }
                if !session.notes.isEmpty { Text(verbatim: session.notes) }
            }
        }

        static func offsetText(_ offset: Int) -> String {
            if offset == 0 { return String(localized: "Same as the phone") }
            let length = AuraEegText.length(abs(offset))
            return offset < 0
                ? String(localized: "\(length) behind the phone")
                : String(localized: "\(length) ahead of this device")
        }

        /// The quick entries: one tap opens the entry filled in, at now.
        /// Pinch zoom over the session: the scale is the whole session over the time shown; back
        /// to 1 shows it all (the same as All).
        private func zoomScale(_ session: EegSession) -> Binding<Double> {
            let end = session.isActive ? model.currentMs : (session.actualEndMs ?? model.currentMs)
            let whole = max(600, Double(end - session.startMs) / 1000)
            return Binding(
                get: { zoom.map { max(1, whole / $0) } ?? 1 },
                set: { scale in zoom = scale <= 1.01 ? nil : max(600, whole / scale) })
        }

        private func quick(_ session: EegSession) -> some View {
            Section {
                ForEach(AuraEegText.quickCodes, id: \.self) { code in
                    Button {
                        sheet = .add(code)
                    } label: {
                        AuraRowLabel(
                            title: LocalizedStringKey(AuraLabels.text(code)),
                            systemImage: Self.symbol(code))
                    }
                    .accessibilityIdentifier("aura.eeg.quick.\(code)")
                }
                Button {
                    sheet = .event(nil)
                } label: {
                    AuraRowLabel(
                        title: "Felt Something Unusual", systemImage: "exclamationmark.circle",
                        iconTint: .red)
                }
                .accessibilityIdentifier("aura.eeg.event")
                Button {
                    sheet = .add(nil)
                } label: {
                    AuraRowLabel(title: "Add an Entry", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("aura.eeg.add")
            } header: {
                AuraSectionHeader("Add")
            }
        }

        static func symbol(_ code: String) -> String {
            switch code {
            case "activity.went_to_bed": "bed.double"
            case "activity.woke_up": "sunrise"
            case "activity.eating_drinking": "fork.knife"
            default: "plus.circle"
            }
        }

        @ViewBuilder
        private func row(_ item: EegActivity, session: EegSession) -> some View {
            let time = AuraEegText.times(item.startMs, session: session)
            switch item.kind {
            case EegActivity.seizureReference:
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "bolt.heart").foregroundStyle(.red)
                            .accessibilityHidden(true)
                        Text("Seizure: \(model.name(of: item.linkedSeizureId ?? ""))")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.headline)
                    Text(
                        item.durationSec.map { "\(time), \(AuraEegText.length($0))" }
                            ?? "\(time), still running")
                }
                .accessibilityElement(children: .combine)
            case EegActivity.event:
                Button {
                    sheet = .edit(item)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: "exclamationmark.circle").foregroundStyle(.red)
                                .accessibilityHidden(true)
                            Text("Felt Something Unusual")
                        }
                        .font(.headline)
                        Text(verbatim: time)
                        if !item.symptomCodes.isEmpty {
                            Text(
                                verbatim: item.symptomCodes.map {
                                    AuraLabels.text($0, custom: model.ownSymptoms)
                                }.formatted(.list(type: .and)))
                        }
                        switch item.eventButton {
                        case true?: Text("Event button pressed").font(.callout)
                        case false?: Text("Event button not pressed").font(.callout)
                        case nil: EmptyView()
                        }
                        if !item.notes.isEmpty { Text(verbatim: item.notes).font(.callout) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions { deleteButton(item) }
                .accessibilityIdentifier("aura.eeg.row.\(item.id)")
            case EegActivity.activity:
                Button {
                    sheet = .edit(item)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle()
                                .fill(color(of: item))
                                .frame(width: 10, height: 10)
                                .accessibilityHidden(true)
                            Text(verbatim: AuraEegText.activityName(item))
                        }
                        .font(.headline)
                        Text(verbatim: when(item, time: time, session: session))
                        if let mood = item.moodCode {
                            Text(
                                verbatim: ([AuraLabels.text(mood)]
                                    + item.feelings.map { AuraLabels.text($0) })
                                    .joined(separator: ", ")
                            )
                            .font(.callout)
                        } else if !item.feelings.isEmpty {
                            Text(verbatim: AuraFeelingText.feelings(item.feelings)).font(.callout)
                        }
                        if !item.notes.isEmpty { Text(verbatim: item.notes).font(.callout) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions { deleteButton(item) }
                .accessibilityIdentifier("aura.eeg.row.\(item.id)")
            default:
                // A kind of entry this version does not know: kept and shown as such.
                Text("An entry this version cannot show. It is kept.")
            }
        }

        private func when(_ item: EegActivity, time: String, session: EegSession) -> String {
            if model.isEegMoment(item) { return time }
            if let end = item.endMs {
                let length = AuraEegText.length(
                    item.durationSec ?? EegDiary.lengthSec(startMs: item.startMs, endMs: end))
                return String(
                    localized: "\(time) to \(AuraEegText.times(end, session: session)), \(length)")
            }
            return String(localized: "\(time), until the next entry")
        }

        private func color(of item: EegActivity) -> Color {
            let group =
                model.catalogue?.eegActivities.first { $0.code == item.activityCode }?.group
                ?? "eeg_group.other"
            return AuraEegTimelineChart.groupColor(group, catalogue: model.catalogue)
        }

        private func deleteButton(_ item: EegActivity) -> some View {
            Button("Delete", systemImage: "trash", role: .destructive) {
                deletingEntry = item
            }
        }

        private func doseRow(_ dose: DoseLog, session: EegSession) -> some View {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "pills").foregroundStyle(.blue).accessibilityHidden(true)
                    Text("Dose: \(model.medication(dose.medicationId)?.name ?? "")")
                }
                .font(.headline)
                Text(verbatim: AuraEegText.times(dose.takenAtMs, session: session))
                Text("From your doses").font(.callout)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Start an EEG session: title, planned length, the recorder's clock (optional), notes.
    struct AuraEegStartForm: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var title = ""
        @State private var preset = "24h"
        @State private var hours: Double?
        @State private var notes = ""
        @State private var checkClock = false
        @State private var recorderSeconds = AuraStartFields.secondOfDay(Date())
        @State private var failed = false

        var body: some View {
            Form {
                Section {
                    TextField("Title (Optional)", text: $title)
                        .accessibilityIdentifier("aura.eegStart.title")
                    AuraChoiceRow(
                        title: "Planned Length", selection: $preset,
                        options: EegDiary.presets.map { ($0, AuraEegText.presetName($0)) })
                    if preset == "custom" {
                        LabeledContent("Hours") {
                            AuraNumberField(title: "Hours", value: $hours)
                        }
                    }
                }
                Section {
                    Toggle("Check the Recorder's Clock", isOn: $checkClock)
                        .accessibilityIdentifier("aura.eegStart.checkClock")
                    if checkClock {
                        AuraDurationField(
                            title: "Time on the Recorder", seconds: $recorderSeconds,
                            maxSeconds: 86_399, identifier: "aura.eegStart.recorderTime",
                            startsOpen: true)
                    }
                } footer: {
                    Text(
                        "Optional. The diary is read alongside the EEG trace. If the recorder's clock is a few minutes off, the report shows each time by both clocks."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle("Start an EEG Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        Task {
                            let offset =
                                checkClock
                                ? EegDiary.recorderOffset(
                                    phoneMs: model.currentMs,
                                    recorderSecondsOfDay: recorderSeconds, zone: .current) : nil
                            if await model.startEegSession(
                                title: title.trimmingCharacters(in: .whitespaces), preset: preset,
                                customHours: hours, notes: notes, recorderOffsetSec: offset)
                            {
                                dismiss()
                            } else {
                                failed = true
                            }
                        }
                    }
                    .disabled(preset == "custom" && !((hours ?? 0) > 0))
                    .accessibilityIdentifier("aura.eegStart.start")
                    .keyboardShortcut(.defaultAction)
                }
            }
            .alert(
                "This could not be started. Nothing was changed. Try again.", isPresented: $failed
            ) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    /// The recorder's clock, checked during a session that skipped it at the start (D10).
    struct AuraEegClockForm: View {
        let model: AuraAppModel
        let session: EegSession
        @Environment(\.dismiss) private var dismiss
        @State private var seconds = AuraStartFields.secondOfDay(Date())
        @State private var failed = false

        var body: some View {
            Form {
                Section {
                    AuraDurationField(
                        title: "Time on the Recorder", seconds: $seconds, maxSeconds: 86_399,
                        identifier: "aura.eegClock.time", startsOpen: true)
                } footer: {
                    Text("Set the time the EEG recorder shows now, then tap Save.")
                        .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Recorder Clock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            var changed = session
                            changed.recorderOffsetSec = EegDiary.recorderOffset(
                                phoneMs: model.currentMs, recorderSecondsOfDay: seconds,
                                zone: .current)
                            if await model.updateEegSession(changed) {
                                dismiss()
                            } else {
                                failed = true
                            }
                        }
                    }
                    .accessibilityIdentifier("aura.eegClock.save")
                    .keyboardShortcut(.defaultAction)
                }
            }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }
    }
#endif

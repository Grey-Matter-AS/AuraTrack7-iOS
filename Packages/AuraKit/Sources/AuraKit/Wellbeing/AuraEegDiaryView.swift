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
            if let code = activity.activityCode, !code.isEmpty { return AuraLabels.text(code) }
            return activity.customText.isEmpty ? String(localized: "Activity") : activity.customText
        }
    }

    /// The Home card while the EEG diary is on (F-107): start a session, or what is running.
    struct AuraEegCard: View {
        let model: AuraAppModel
        @State private var starting = false
        @State private var addingActivity = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if let session = model.activeEegSession {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: AuraEegText.title(session)).font(.headline)
                            Text(
                                "Running for \(AuraEegText.length(EegDiary.elapsedSec(startMs: session.startMs, nowMs: Int64(context.date.timeIntervalSince1970 * 1000))))"
                            )
                            if let end = session.plannedEndMs {
                                Text(
                                    "Planned to end \(AuraEegText.date(end).formatted(date: .abbreviated, time: .shortened))"
                                )
                            }
                            if let running = model.runningEegActivity(in: session.id) {
                                Text(
                                    "Now: \(AuraEegText.activityName(running)), since \(AuraEegText.date(running.startMs).formatted(date: .omitted, time: .shortened))"
                                )
                            }
                        }
                    }
                    ViewThatFits {
                        HStack { buttons(session) }
                        VStack(alignment: .leading) { buttons(session) }
                    }
                } else {
                    Text("EEG Diary").font(.headline)
                    Button("Start an EEG Session") { starting = true }
                        .buttonStyle(.bordered)
                        .foregroundStyle(.primary)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.home.eegStart")
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            .sheet(isPresented: $starting) {
                NavigationStack { AuraEegStartForm(model: model) }
            }
            .sheet(isPresented: $addingActivity) {
                if let session = model.activeEegSession {
                    NavigationStack {
                        AuraEegActivityForm(model: model, sessionId: session.id, activity: nil)
                    }
                }
            }
        }

        @ViewBuilder
        private func buttons(_ session: EegSession) -> some View {
            if let running = model.runningEegActivity(in: session.id) {
                Button("Stop the Activity") { Task { _ = await model.stopEegActivity(running) } }
                    .buttonStyle(.bordered)
                    .foregroundStyle(.primary)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.home.eegStopActivity")
            } else {
                Button("Start an Activity") { addingActivity = true }
                    .buttonStyle(.bordered)
                    .foregroundStyle(.primary)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.home.eegStartActivity")
            }
            NavigationLink("Open the Diary") {
                AuraEegSessionView(model: model, sessionId: session.id)
            }
            .buttonStyle(.bordered)
            .foregroundStyle(.primary)
            .controlSize(.large)
            .accessibilityIdentifier("aura.home.eegOpen")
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
                        NavigationLink {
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
                        NavigationLink {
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

    /// One session (F-582, F-583): what happened in time order, End, Delete.
    struct AuraEegSessionView: View {
        let model: AuraAppModel
        let sessionId: String
        @Environment(\.dismiss) private var dismiss
        @State private var addingActivity = false
        @State private var editing: EegActivity?
        @State private var deletingActivity: EegActivity?
        @State private var deletingSession = false
        @State private var confirmEnd = false

        private var session: EegSession? { model.eegSessions.first { $0.id == sessionId } }

        var body: some View {
            List {
                if let session {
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
                                Text(
                                    AuraEegText.date(end).formatted(
                                        date: .abbreviated, time: .shortened)
                                )
                                .foregroundStyle(.primary)
                            }
                        }
                        if !session.notes.isEmpty { Text(verbatim: session.notes) }
                    }
                    if session.isActive {
                        Section {
                            if let running = model.runningEegActivity(in: session.id) {
                                Button {
                                    Task { _ = await model.stopEegActivity(running) }
                                } label: {
                                    AuraRowLabel(
                                        title: "Stop the Activity", systemImage: "stop.circle")
                                }
                                .accessibilityIdentifier("aura.eeg.stopActivity")
                            } else {
                                Button {
                                    addingActivity = true
                                } label: {
                                    AuraRowLabel(
                                        title: "Start an Activity", systemImage: "plus.circle")
                                }
                                .accessibilityIdentifier("aura.eeg.startActivity")
                            }
                            Button {
                                confirmEnd = true
                            } label: {
                                AuraRowLabel(
                                    title: "End the Session", systemImage: "flag.checkered")
                            }
                            .accessibilityIdentifier("aura.eeg.end")
                        }
                    }
                    Section {
                        let items = model.eegItems(of: session.id)
                        if items.isEmpty { Text("Nothing added yet.") }
                        ForEach(items) { item in
                            itemRow(item)
                        }
                    } header: {
                        AuraSectionHeader("What Happened")
                    }
                    Section {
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
            .sheet(isPresented: $addingActivity) {
                NavigationStack {
                    AuraEegActivityForm(model: model, sessionId: sessionId, activity: nil)
                }
            }
            .sheet(item: $editing) { activity in
                NavigationStack {
                    AuraEegActivityForm(model: model, sessionId: sessionId, activity: activity)
                }
            }
            .confirmationDialog(
                "End the session?", isPresented: $confirmEnd, titleVisibility: .visible
            ) {
                Button("End the Session") { Task { _ = await model.endEegSession(sessionId) } }
                    .accessibilityIdentifier("aura.eeg.endConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("A running activity stops now too.")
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
                    "The session and its activities are removed. The seizures themselves are kept in History."
                )
            }
            .alert(
                "Delete this activity?",
                isPresented: Binding(
                    get: { deletingActivity != nil }, set: { if !$0 { deletingActivity = nil } }),
                presenting: deletingActivity
            ) { activity in
                Button("Delete", role: .destructive) {
                    Task { _ = await model.deleteEegActivity(activity.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("It is removed from the diary and cannot be brought back.")
            }
        }

        @ViewBuilder
        private func itemRow(_ item: EegActivity) -> some View {
            let time = AuraEegText.date(item.startMs).formatted(date: .omitted, time: .shortened)
            if item.kind == EegActivity.seizureReference {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "bolt.heart").foregroundStyle(.red)
                        Text("Seizure: \(model.name(of: item.linkedSeizureId ?? ""))")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.headline)
                    Text(
                        item.durationSec.map { "\(time), \(AuraEegText.length($0))" }
                            ?? "\(time), still running")
                }
                .accessibilityElement(children: .combine)
            } else if item.kind == EegActivity.activity {
                Button {
                    editing = item
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: AuraEegText.activityName(item)).font(.headline)
                        Text(
                            item.durationSec.map { "\(time), \(AuraEegText.length($0))" }
                                ?? "\(time), running")
                        if let mood = item.moodCode { Text(AuraLabels.text(mood)).font(.callout) }
                        if !item.notes.isEmpty { Text(verbatim: item.notes).font(.callout) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        deletingActivity = item
                    }
                }
            } else {
                // A kind of entry this version does not know: kept and shown as such (D-18).
                Text("An entry this version cannot show. It is kept.")
            }
        }
    }

    /// Start an EEG session: title, planned length, notes.
    struct AuraEegStartForm: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var title = ""
        @State private var preset = "24h"
        @State private var hours: Double?
        @State private var notes = ""
        @State private var failed = false

        var body: some View {
            Form {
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
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...6)
            }
            .navigationTitle("Start an EEG Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        Task {
                            if await model.startEegSession(
                                title: title.trimmingCharacters(in: .whitespaces), preset: preset,
                                customHours: hours, notes: notes)
                            {
                                dismiss()
                            } else {
                                failed = true
                            }
                        }
                    }
                    .disabled(preset == "custom" && !((hours ?? 0) > 0))
                    .accessibilityIdentifier("aura.eegStart.start")
                }
            }
            .alert("It could not be started. Nothing was changed.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    /// Start or change an activity: what was happening, the mood, notes.
    struct AuraEegActivityForm: View {
        let model: AuraAppModel
        let sessionId: String
        let activity: EegActivity?
        @Environment(\.dismiss) private var dismiss
        @State private var code = "activity.resting"
        @State private var own = ""
        @State private var mood = ""
        @State private var notes = ""
        @State private var failed = false

        private static let ownCode = "own"

        var body: some View {
            Form {
                AuraChoiceRow(
                    title: "Activity", selection: $code,
                    options: (model.catalogue?.eegActivities ?? []).map {
                        ($0, AuraLabels.text($0))
                    }
                        + [(Self.ownCode, String(localized: "Something Else"))]
                )
                .accessibilityIdentifier("aura.eegActivity.code")
                if code == Self.ownCode {
                    TextField("What Was Happening", text: $own)
                }
                AuraChoiceRow(
                    title: "Mood (Optional)", selection: $mood,
                    options: [("", String(localized: "Not Noted"))]
                        + (model.catalogue?.moods ?? []).map { ($0, AuraLabels.text($0)) })
                TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...6)
            }
            .navigationTitle(activity == nil ? "Start an Activity" : "Change the Activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(activity == nil ? "Start" : "Save") { Task { await save() } }
                        .disabled(
                            code == Self.ownCode && own.trimmingCharacters(in: .whitespaces).isEmpty
                        )
                        .accessibilityIdentifier("aura.eegActivity.save")
                }
            }
            .onAppear {
                guard let activity else { return }
                code = activity.activityCode ?? Self.ownCode
                own = activity.customText
                mood = activity.moodCode ?? ""
                notes = activity.notes
            }
            .alert("It could not be saved. Nothing was changed.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }

        private func save() async {
            let chosen = code == Self.ownCode ? nil : code
            let text = code == Self.ownCode ? own.trimmingCharacters(in: .whitespaces) : ""
            let ok: Bool
            if var changed = activity {
                changed.activityCode = chosen
                changed.customText = text
                changed.moodCode = mood.isEmpty ? nil : mood
                changed.notes = notes
                ok = await model.updateEegActivity(changed)
            } else {
                ok = await model.startEegActivity(
                    sessionId: sessionId, code: chosen, customText: text, notes: notes,
                    moodCode: mood.isEmpty ? nil : mood)
            }
            if ok {
                AccessibilityNotification.Announcement(String(localized: "Saved")).post()
                dismiss()
            } else {
                failed = true
            }
        }
    }
#endif

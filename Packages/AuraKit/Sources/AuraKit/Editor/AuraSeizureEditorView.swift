// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI

    /// The seizure editor (F-300): three tabs, Classification, Timeline and Notes, a Review, and
    /// Save from any tab (F-312). Nothing is written until Save; leaving with changes asks first.
    struct AuraSeizureEditorView: View {
        enum Tab: String, CaseIterable, Identifiable {
            case classification, timeline, notes
            var id: String { rawValue }
            var title: LocalizedStringKey {
                switch self {
                case .classification: "Classification"
                case .timeline: "Timeline"
                case .notes: "Notes"
                }
            }
        }

        @State var model: AuraEditorModel
        /// Called after a save or discard, so the list behind can refresh.
        let onFinished: () -> Void
        /// Beside History on iPad (N19) the editor is not a sheet: this closes it there.
        var close: (() -> Void)?
        @Environment(\.dismiss) private var dismiss
        @Environment(\.scenePhase) private var scenePhase
        /// Classification first, then the timeline (the person's choice, 2026-12-27).
        @State var tab: Tab = .classification
        @State private var adding: AuraPhase?
        @State private var areaFor: DraftItem?
        @State private var customGapFor: DraftItem?
        @State private var customGapSeconds = 0
        @State private var confirmLeave = false
        @State private var confirmDiscard = false
        @State private var confirmTimingOnly = false
        @State private var showReview = false
        @State private var saving = false

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        Picker("Seizure Sections", selection: $tab) {
                            ForEach(Tab.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.extraLarge)
                        .accessibilityIdentifier("aura.editor.tabs")
                    }
                    if let problem = model.problem {
                        Section { Text(problem).accessibilityIdentifier("aura.editor.problem") }
                    }
                    if model.hasNewerDetails {
                        Section {
                            Label(
                                "Parts of this seizure were recorded by a newer version of the app. To change those parts, update the app. Everything else can be edited here.",
                                systemImage: "arrow.down.app"
                            )
                            .accessibilityIdentifier("aura.editor.newerDetails")
                        }
                    }
                    switch tab {
                    case .classification:
                        AuraClassificationTab(model: model) {
                            withAnimation { tab = .timeline }
                        }
                    case .timeline:
                        AuraTimelineTab(
                            model: model, adding: $adding, areaFor: $areaFor,
                            customGapFor: $customGapFor)
                    case .notes: notes
                    }
                }
                // Section titles in the text colour, large enough to pass the contrast audit.
                .headerProminence(.increased)
                .navigationTitle(model.draft.isPast ? "Past Seizure" : "Seizure Details")
                .navigationBarTitleDisplayMode(.inline)
                .interactiveDismissDisabled(model.isDirty)
                .toolbar { toolbar }
                .task { await model.load() }
                // Unsaved changes are kept on this device until Save, Leave or Discard, so iOS
                // ending the app in the background loses nothing (N19b).
                .onChange(of: model.draft) { model.keepSoon() }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { Task { await model.keepNow() } }
                }
                .alert(
                    "Unsaved Changes",
                    isPresented: Binding(get: { model.keptDraft != nil }, set: { _ in })
                ) {
                    Button("Continue") { model.continueKept() }
                        .keyboardShortcut(.defaultAction)
                    // Not "Discard": the glossary keeps that word away from the seizure itself.
                    Button("Delete Changes", role: .destructive) {
                        Task { await model.discardKept() }
                    }
                } message: {
                    if let kept = model.keptDraft {
                        let when = Date(timeIntervalSince1970: Double(kept.savedAtMs) / 1000)
                            .formatted(date: .abbreviated, time: .shortened)
                        Text(
                            "You have unsaved changes from \(when). Continue with them, or delete them? The saved seizure has not changed."
                        )
                    }
                }
                .sheet(item: $adding) { phase in
                    AuraSymptomPicker(
                        phase: phase, catalogue: model.catalogue, usual: model.usual(for: phase),
                        own: model.ownSymptoms,
                        onPick: { code in
                            let item = model.add(code: code, phase: phase)
                            // A symptom with a place on the body asks for it straight away.
                            if model.asksForPlace(code) {
                                Task { @MainActor in
                                    try? await Task.sleep(for: .milliseconds(600))
                                    areaFor = item
                                }
                            }
                        },
                        onAddOwn: { await model.addOwn(kind: "symptom", label: $0) })
                }
                .sheet(item: $areaFor) { item in
                    AuraPlacePicker(
                        title: AuraLabels.text(item.code, custom: model.ownSymptoms),
                        catalogue: model.catalogue, asks: model.placeQuestion(item.code),
                        places: item.places, direction: item.direction, figure: model.figure,
                        shortcuts: model.shortcuts(for: item),
                        onDone: { model.setPlaces($0, direction: $1, for: item.id) })
                }
                .sheet(item: $customGapFor) { item in customGapSheet(item) }
                // The sheet starts from this symptom's own entered time, never an earlier one.
                .onChange(of: customGapFor?.id) {
                    customGapSeconds = Int((customGapFor?.customMs ?? 0) / 1000)
                }
                .sheet(isPresented: $showReview) {
                    AuraReviewView(model: model, onSave: { Task { await save() } })
                }
                .confirmationDialog(
                    "Leave without saving?", isPresented: $confirmLeave, titleVisibility: .visible
                ) {
                    Button("Leave", role: .destructive) { leave() }
                    Button("Keep Editing", role: .cancel) {}
                } message: {
                    Text("Your changes in this editor will be lost.")
                }
                .confirmationDialog(
                    "Save only the times?", isPresented: $confirmTimingOnly,
                    titleVisibility: .visible
                ) {
                    Button("Save Only the Times", role: .destructive) {
                        Task { await saveTimingOnly() }
                    }
                    Button("Keep Editing", role: .cancel) {}
                } message: {
                    Text(
                        "Your other changes, such as symptoms, classification and notes, are not saved yet. To keep them, tap Save."
                    )
                }
                .confirmationDialog(
                    "Cancel this recording?", isPresented: $confirmDiscard,
                    titleVisibility: .visible
                ) {
                    Button("Cancel This Recording", role: .destructive) {
                        Task {
                            saving = true
                            let discarded = await model.discard()
                            saving = false
                            if discarded { finish() }
                        }
                    }
                    Button("Keep Editing", role: .cancel) {}
                } message: {
                    Text(
                        "Nothing is deleted. The seizure is kept and shown as cancelled in the list of seizures."
                    )
                }
            }
        }

        @ToolbarContentBuilder private var toolbar: some ToolbarContent {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if model.isDirty { confirmLeave = true } else { leave() }
                }
                .accessibilityIdentifier("aura.editor.cancel")
                .keyboardShortcut(.cancelAction)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }
                    .disabled(saving)
                    .accessibilityIdentifier("aura.editor.save")
                    .keyboardShortcut(.defaultAction)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Review") { showReview = true }
                    .accessibilityIdentifier("aura.editor.review")
            }
            ToolbarItem(placement: .secondaryAction) {
                Button("Save Timing Only") {
                    // Never drop the other changes without asking.
                    if model.hasChangesBeyondTiming {
                        confirmTimingOnly = true
                    } else {
                        Task { await saveTimingOnly() }
                    }
                }
                .disabled(saving)
                .accessibilityIdentifier("aura.editor.saveTiming")
            }
            if !model.original.cancelled {
                ToolbarItem(placement: .secondaryAction) {
                    Button("Cancel This Recording", role: .destructive) { confirmDiscard = true }
                        .disabled(saving)
                        .accessibilityIdentifier("aura.editor.discard")
                }
            }
        }

        @ViewBuilder private var notes: some View {
            Section("Notes for Your Doctor") {
                TextEditor(text: $model.draft.notes)
                    .frame(minHeight: 140)
                    // No personalised learning of medical text (ROADMAP A3).
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.sentences)
                    .accessibilityLabel(Text("Notes for Your Doctor"))
                    .accessibilityIdentifier("aura.editor.notes")
            }
            if !model.original.quickNotes.isEmpty {
                Section("Quick Notes From the Recording") {
                    ForEach(model.original.quickNotes, id: \.id) { note in
                        let seconds = Int(
                            (Double(note.atMs - model.original.start.atMs) / 1000).rounded())
                        LabeledContent {
                            Text(DurationDigits.text(seconds: seconds)).monospacedDigit()
                        } label: {
                            Text(verbatim: note.label)
                        }
                    }
                }
            }
            Section("Edit History") {
                if model.history.isEmpty {
                    Text("No changes yet.")
                } else {
                    ForEach(model.history) { line in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                Date(timeIntervalSince1970: Double(line.atMs) / 1000),
                                format: .dateTime.day().month().year().hour().minute())
                            Text(Self.historyText(line)).font(.footnote)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(Self.historyLabel(line)))
                    }
                }
            }
        }

        static func historyText(_ line: EditHistoryLine) -> String {
            switch line.kind {
            case .create: return String(localized: "Recorded")
            case .delete: return String(localized: "Deleted")
            case .import: return String(localized: "Taken In From Another Copy")
            case .removedHere: return String(localized: "Removed From This Device")
            case .update:
                let names = line.fields.map(fieldTitle)
                return Array(NSOrderedSet(array: names)).compactMap { $0 as? String }
                    .joined(separator: ", ")
            }
        }

        /// One history line read as a sentence: when, then what changed.
        static func historyLabel(_ line: EditHistoryLine) -> String {
            let when = Date(timeIntervalSince1970: Double(line.atMs) / 1000).formatted(
                date: .abbreviated, time: .shortened)
            return "\(when): \(historyText(line))"
        }

        static func fieldTitle(_ field: String) -> String {
            switch field {
            case "phases": String(localized: "Times")
            case "symptoms": String(localized: "Symptoms")
            case "triggerCodes": String(localized: "Triggers")
            case "afterFindings": String(localized: "How the Person Was Afterwards")
            case "notes": String(localized: "Notes")
            case "prodromeSecondsBefore": String(localized: "Warning Signs")
            case "status": String(localized: "Status")
            case "quickNotes": String(localized: "Quick Notes")
            case "ilae2025": String(localized: "Classification")
            case "profile": String(localized: "Seizure Profile")
            case "recoveryOngoing": String(localized: "Recovery")
            case "cancelled": String(localized: "Cancelled")
            default: String(localized: "Other Details")
            }
        }

        private func customGapSheet(_ item: DraftItem) -> some View {
            NavigationStack {
                Form {
                    AuraDurationField(
                        title: "Time Since the Symptom Before", seconds: $customGapSeconds,
                        identifier: "aura.editor.customGap", startsOpen: true)
                    Text("A time entered from memory is saved as approximate.")
                }
                .navigationTitle("Other Time")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { customGapFor = nil }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            let sec = customGapSeconds
                            model.setGap(
                                item.id, gap: .custom, customMs: sec > 0 ? Int64(sec) * 1000 : nil)
                            customGapSeconds = 0
                            customGapFor = nil
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .presentationDetents([.medium])
        }

        private func save() async {
            saving = true
            let saved = await model.save()
            saving = false
            if saved {
                showReview = false
                finish()
            }
        }

        private func saveTimingOnly() async {
            saving = true
            let saved = await model.saveTimingOnly()
            saving = false
            if saved { finish() }
        }

        private func finish() {
            onFinished()
            leave()
        }

        /// Closes the editor: the sheet, or the column beside History. Changes kept on this device
        /// go with it.
        private func leave() {
            Task { await model.close() }
            if let close { close() } else { dismiss() }
        }
    }

    /// Review before saving (F-312): the timeline as it will be saved, the classification,
    /// findings, triggers and notes.
    struct AuraReviewView: View {
        let model: AuraEditorModel
        let onSave: () -> Void
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(AuraIlaeText.result(model.draft.ilae2025)).font(.headline)
                        if let profile = model.draft.profile {
                            Text("Profile: \(profile.name)")
                        }
                        AuraSeizureTimeline(
                            data: AuraEditorModel.timeline(model.draft, model: model))
                        AuraDetailsSummary(
                            findings: model.draft.findings,
                            customFindings: model.draft.customFindings,
                            triggers: model.draft.triggers, notes: model.draft.notes,
                            own: model.ownFindings)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle("Review")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Back") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: onSave).accessibilityIdentifier("aura.review.save")
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
    }

    /// Findings, triggers and notes, as read on Review and the detail screen.
    struct AuraDetailsSummary: View {
        let findings: [String]
        let customFindings: [String]
        let triggers: [String]
        let notes: String
        let own: [CustomCode]

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                let afterwards = findings.map { AuraLabels.text($0, custom: own) } + customFindings
                if !afterwards.isEmpty {
                    block("How the Person Was Afterwards", afterwards.joined(separator: ", "))
                }
                if !triggers.isEmpty {
                    block("Triggers", triggers.map { AuraLabels.text($0) }.joined(separator: ", "))
                }
                if !notes.isEmpty { block("Notes", notes) }
            }
        }

        private func block(_ title: LocalizedStringKey, _ text: String) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    extension AuraEditorModel {
        /// The timeline of a draft, as it will be saved.
        static func timeline(_ draft: SeizureDraft, model: AuraEditorModel) -> AuraTimelineData {
            AuraTimelineData(
                phases: draft.phases, entries: SeizureEditing.entries(draft.items),
                visible: SeizureEditing.timelinePhases(ilae: draft.ilae2025, items: draft.items),
                prodromeSec: SeizureEditing.prodromeSeconds(draft),
                stoppedByTimer: draft.stoppedByTimer && draft.seizureEndMs == nil,
                notBackYet: draft.notBackYet, custom: model.ownSymptoms)
        }
    }

#endif

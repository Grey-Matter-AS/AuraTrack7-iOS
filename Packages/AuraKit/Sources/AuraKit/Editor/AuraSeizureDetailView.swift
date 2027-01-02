// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI

    /// One seizure in full (F-403): its name, the classification, the badges and danger flags,
    /// the timeline, findings, triggers, notes, the edit history, Edit and Delete.
    struct AuraSeizureDetailView: View {
        let model: AuraAppModel
        let seizureId: String
        let onEdit: (String) -> Void
        var onDeleted: () -> Void = {}
        @State private var deleting: String?
        @State private var seizure: SeizureRecord?
        @State private var history: [EditHistoryLine] = []
        @State private var missing = false
        @State private var asking = false
        @State private var combining: String?

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let seizure {
                        content(seizure)
                    } else if missing {
                        Text("This seizure could not be opened.")
                    } else {
                        ProgressView()
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Seizure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let seizure, seizure.status != "in_progress" {
                    Button("Edit") { onEdit(seizureId) }
                        .accessibilityIdentifier("aura.detail.edit")
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        deleting = seizureId
                    }
                    .accessibilityIdentifier("aura.detail.delete")
                }
            }
            .auraDeleteConfirmation(model: model, id: $deleting) { _ in onDeleted() }
            .sheet(item: combinePair) { pair in
                NavigationStack {
                    AuraCombineView(model: model, pair: pair) { kept in
                        combining = nil
                        if kept != seizureId { onDeleted() }
                    }
                }
            }
            .task(id: model.revision) { await load() }
        }

        private var combinePair: Binding<AuraCombinePair?> {
            Binding(
                get: { combining.map { AuraCombinePair(first: seizureId, second: $0) } },
                set: { combining = $0?.second })
        }

        private func load() async {
            seizure = await model.seizure(id: seizureId)
            history = await model.history(id: seizureId)
            missing = seizure == nil
        }

        @ViewBuilder private func content(_ s: SeizureRecord) -> some View {
            Text(
                Date(timeIntervalSince1970: Double(s.start.atMs) / 1000),
                format: .dateTime.weekday().day().month().year().hour().minute().second()
            )
            .font(.title3.bold())
            Text(verbatim: model.name(of: s.id)).font(.headline)
            if s.profile != nil {
                Text(AuraIlaeText.result(s.ilae2025 ?? IlaeAnswers()))
            }
            Text("Length: \(AuraSeizureBadges.lengthText(s))")
            let flags = History.dangerFlags(model.historyEntries, plan: model.plan)[s.id]
            if let flags, flags.flags.contains(.longDuration) {
                Label(
                    "Long seizure: \(model.plan.alertMinutes) minutes or more.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .bold()
            }
            if let flags, flags.flags.contains(.cluster) {
                Label(
                    "Part of a cluster: \(flags.clusterCount) seizures within \(model.plan.clusterWindowMinutes) minutes.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .bold()
            }
            let twice = model.recordedTwice[s.id] ?? []
            let badges = AuraSeizureBadges.titles(s, flags: nil, recordedTwice: !twice.isEmpty)
            if !badges.isEmpty { Text(badges.joined(separator: " · ")) }
            if let other = twice.first, s.status != "in_progress" {
                // Recorded Twice (D-35): offered, never done automatically.
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        "This seizure seems to have been recorded on two devices: their times overlap. Both records are kept until you combine them."
                    )
                    Button("Combine") { combining = other }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("aura.detail.combine")
                }
            }
            AuraSeizureTimeline(
                data: AuraTimelineData(
                    phases: s.phases, entries: s.symptoms,
                    visible: SeizureEditing.timelinePhases(
                        ilae: s.ilae2025 ?? IlaeAnswers(),
                        items: s.symptoms.map {
                            DraftItem(id: $0.id, code: $0.code, phase: $0.phase)
                        }),
                    prodromeSec: s.prodromeSecondsBefore,
                    stoppedByTimer: s.isEmergencyStop && s.seizureEnd == nil,
                    notBackYet: s.recoveryOngoing, custom: model.ownSymptoms))
            if !s.spread.isEmpty {
                AuraSpreadSummary(
                    spread: s.spread, symptoms: s.symptoms,
                    figure: model.patient?.shownFigure ?? Patient.figures[0],
                    own: model.ownSymptoms)
            }
            AuraDetailsSummary(
                findings: s.afterFindings.filter { $0.code != FindingEntry.customCode }.map(\.code),
                customFindings: s.afterFindings.filter { $0.code == FindingEntry.customCode }
                    .compactMap(\.customLabel),
                triggers: s.triggerCodes, notes: s.notes, own: model.ownFindings)
            let rescue = model.rescueGiven(for: s)
            if !rescue.isEmpty {
                Text("Rescue Medication").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(rescue) { dose in
                    let at = Date(timeIntervalSince1970: Double(dose.takenAtMs) / 1000)
                    let after = DurationDigits.text(seconds: abs(dose.afterStartSec))
                    let line = [dose.name, AuraMedText.dose(dose.dose, dose.unit)]
                        .filter { !$0.isEmpty }.joined(separator: " ")
                    Text(
                        dose.afterStartSec >= 0
                            ? "\(line) at \(at.formatted(date: .omitted, time: .standard)), \(after) after the start"
                            : "\(line) at \(at.formatted(date: .omitted, time: .standard)), \(after) before the start"
                    )
                    .accessibilityIdentifier("aura.detail.rescue.\(dose.id)")
                }
            }
            if !s.quickNotes.isEmpty {
                Text("Quick Notes").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(s.quickNotes, id: \.id) { note in
                    Text(
                        "\(DurationDigits.text(seconds: Int((Double(note.atMs - s.start.atMs) / 1000).rounded()))) \(note.label)"
                    )
                }
            }
            AuraVideoSection(model: model, seizure: s)
            // A question about this seizure for the next visit (D-26, N14).
            Button {
                asking = true
            } label: {
                Label("Add a Question for the Doctor", systemImage: "questionmark.bubble")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("aura.detail.question")
            .sheet(isPresented: $asking) {
                NavigationStack {
                    AuraQuestionForm(
                        model: model,
                        start: Date(timeIntervalSince1970: Double(s.start.atMs) / 1000))
                }
            }
            Text("Edit History").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(history) { line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        Date(timeIntervalSince1970: Double(line.atMs) / 1000),
                        format: .dateTime.day().month().year().hour().minute())
                    Text(AuraSeizureEditorView.historyText(line)).font(.footnote)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(AuraSeizureEditorView.historyLabel(line)))
            }
        }
    }

    /// Profiles (F-301): rename, change the order, remove. Adding is in the editor ("Keep these
    /// answers as a profile"). Past seizures keep their own copy whatever happens here.
    struct AuraProfilesView: View {
        let model: AuraAppModel
        @State private var profiles: [SeizureProfile] = []
        @State private var renaming: SeizureProfile?
        @State private var newName = ""
        @State private var problem: LocalizedStringKey?

        var body: some View {
            List {
                Section {
                    Text(
                        "Changing or removing a profile never changes the seizures that used it."
                    )
                    if profiles.count > SeizureProfile.maxCount {
                        Text(
                            "More than 12 profiles arrived from another device. All are kept and shown."
                        )
                    }
                    if let problem { Text(problem) }
                }
                Section("Profiles") {
                    if profiles.isEmpty {
                        Text(
                            "No profiles yet. In the seizure editor, answer the questions, then save them as a profile."
                        )
                    }
                    ForEach(profiles) { profile in
                        Button {
                            newName = profile.name
                            renaming = profile
                        } label: {
                            VStack(alignment: .leading) {
                                Text(verbatim: profile.name).foregroundStyle(.primary)
                                Text(AuraIlaeText.result(profile.ilae)).font(.footnote)
                                    .foregroundStyle(.primary)
                            }
                            .frame(minHeight: AuraMetrics.minimumTarget)
                        }
                    }
                    .onMove { from, to in
                        profiles.move(fromOffsets: from, toOffset: to)
                        Task {
                            if !(await model.reorderProfiles(profiles.map(\.id))) { await failed() }
                        }
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { profiles[$0].id }
                        Task {
                            for id in ids where !(await model.deleteProfile(id)) { await failed() }
                            profiles = await model.profiles()
                        }
                    }
                }
            }
            .navigationTitle("Seizure Profiles")
            .toolbar { EditButton() }
            .task { profiles = await model.profiles() }
            .alert(
                "Rename",
                isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
            ) {
                TextField("Name", text: $newName)
                Button("Save") {
                    guard var profile = renaming else { return }
                    profile.name = newName
                    Task {
                        if let reason = await model.saveProfile(profile) {
                            problem = LocalizedStringKey(reason)
                        }
                        profiles = await model.profiles()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }

        private func failed() async {
            problem = "This could not be saved. Nothing was changed. Try again."
        }
    }

    /// Saved symptom sets (F-304): rename and remove. Saving one is in the editor.
    struct AuraSymptomSetsView: View {
        let model: AuraAppModel
        @State private var sets: [SymptomSet] = []
        @State private var renaming: SymptomSet?
        @State private var newName = ""
        @State private var problem: LocalizedStringKey?

        var body: some View {
            List {
                if let problem { Section { Text(problem) } }
                Section("Saved Symptom Sets") {
                    if sets.isEmpty { Text("No sets yet. Save one from the seizure editor.") }
                    ForEach(sets) { set in
                        Button {
                            newName = set.name
                            renaming = set
                        } label: {
                            VStack(alignment: .leading) {
                                Text(
                                    verbatim: set.name.isEmpty
                                        ? String(localized: "Set Without a Name") : set.name
                                )
                                .foregroundStyle(.primary)
                                Text(
                                    set.items.map {
                                        AuraLabels.text($0.code, custom: model.ownSymptoms)
                                    }
                                    .joined(separator: ", ")
                                )
                                .font(.footnote).foregroundStyle(.primary)
                            }
                            .frame(minHeight: AuraMetrics.minimumTarget)
                        }
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { sets[$0].id }
                        Task {
                            for id in ids where !(await model.deleteSymptomSet(id)) {
                                problem = "This could not be saved. Nothing was changed. Try again."
                            }
                            sets = await model.symptomSets()
                        }
                    }
                }
            }
            .navigationTitle("Saved Symptom Sets")
            .toolbar { EditButton() }
            .task { sets = await model.symptomSets() }
            .alert(
                "Rename",
                isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
            ) {
                TextField("Name", text: $newName)
                Button("Save") {
                    guard var set = renaming else { return }
                    set.name = newName
                    Task {
                        if let reason = await model.saveSymptomSet(set) {
                            problem = LocalizedStringKey(reason)
                        }
                        sets = await model.symptomSets()
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    /// Between seizures (F-313): one symptom, when, where on the body, and a note.
    struct AuraBetweenSeizuresView: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var code: String?
        @State private var when = Date()
        @State private var places: [BodyPlace] = []
        @State private var direction: String?
        @State private var notes = ""
        @State private var picking = false
        @State private var pickingArea = false
        @State private var problem: LocalizedStringKey?
        @State private var saving = false

        var body: some View {
            NavigationStack {
                Form {
                    Section("Symptom") {
                        Button {
                            picking = true
                        } label: {
                            LabeledContent("Symptom") {
                                Text(
                                    code.map { AuraLabels.text($0, custom: model.ownSymptoms) }
                                        ?? String(localized: "Choose a Symptom"))
                            }
                            .frame(minHeight: AuraMetrics.minimumTarget)
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("aura.between.symptom")
                    }
                    Section("When") {
                        DatePicker("When", selection: $when, in: ...Date.now)
                    }
                    if let code, let catalogue = model.catalogue,
                        SeizureEditing.placeQuestion(code: code, catalogue: catalogue) != .nothing
                    {
                        Section("Where on the Body") {
                            Button {
                                pickingArea = true
                            } label: {
                                LabeledContent("Where") {
                                    Text(
                                        AuraLabels.places(places, direction: direction)
                                            ?? String(localized: "Not Chosen"))
                                }
                                .frame(minHeight: AuraMetrics.minimumTarget)
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                    Section("Note") {
                        TextField("Note", text: $notes, axis: .vertical)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("aura.between.note")
                    }
                    if let problem { Section { Text(problem) } }
                }
                .navigationTitle("Between Seizures")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }
                            .disabled(code == nil || saving)
                            .accessibilityIdentifier("aura.between.save")
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .sheet(isPresented: $picking) {
                    if let catalogue = model.catalogue {
                        AuraSymptomPicker(
                            phase: .seizure, catalogue: catalogue, usual: [],
                            own: model.ownSymptoms,
                            onPick: { picked in
                                code = picked
                                places = []
                                direction = nil
                            },
                            onAddOwn: { await model.addOwnSymptom($0) },
                            title: "Choose a Symptom")
                    }
                }
                .sheet(isPresented: $pickingArea) {
                    if let catalogue = model.catalogue, let code {
                        AuraPlacePicker(
                            title: String(localized: "Where on the Body"), catalogue: catalogue,
                            asks: AuraCode.isCustom(code)
                                ? .place
                                : SeizureEditing.placeQuestion(code: code, catalogue: catalogue),
                            places: places, direction: direction,
                            figure: model.patient?.shownFigure ?? Patient.figures[0],
                            onDone: {
                                places = $0
                                direction = $1
                            })
                    }
                }
            }
        }

        private func save() async {
            guard let code else { return }
            let ms = Int64(when.timeIntervalSince1970.rounded()) * 1000
            guard ms <= Int64(Date().timeIntervalSince1970 * 1000) else {
                problem = "It cannot be in the future."
                return
            }
            saving = true
            let saved = await model.saveBetween(
                occurredAtMs: ms, symptomCode: code, places: places, direction: direction,
                notes: notes)
            saving = false
            if saved {
                dismiss()
            } else {
                problem = "This could not be saved. Nothing was changed. Try again."
            }
        }
    }
#endif

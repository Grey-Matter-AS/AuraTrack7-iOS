// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// Adds or changes an entry of the EEG diary (N12d D7, D11): what was happening, when (now by
    /// default, any time in the session), an end that is optional, how they felt, notes.
    struct AuraEegEntryForm: View {
        let model: AuraAppModel
        let session: EegSession
        let entry: EegActivity?
        /// A quick button's choice: the entry is filled in, ready to save.
        var presetCode: String?
        @Environment(\.dismiss) private var dismiss
        @State private var code: String?
        @State private var own = ""
        @State private var start = Date()
        @State private var hasEnd = false
        @State private var end = Date()
        /// A length chosen when adding: nil is Still Going.
        @State private var lengthMinutes: Int?
        @State private var ending: Set<String> = []
        @State private var mood: String?
        @State private var feelings: Set<String> = []
        @State private var notes = ""
        @State private var failed = false

        static let ownCode = "own"

        private var isMoment: Bool {
            guard let code else { return false }
            return model.eegMomentCodes.contains(code)
        }

        private var startMs: Int64 { Int64(start.timeIntervalSince1970 * 1000) }
        private var tooEarly: Bool { startMs < session.startMs }
        private var open: [EegActivity] {
            model.openEegEntries(in: session.id).filter { $0.id != entry?.id }
        }

        var body: some View {
            Form {
                Section {
                    NavigationLink {
                        AuraEegActivityPicker(model: model, selection: $code)
                    } label: {
                        AuraTimeRowLabel(title: "What Was Happening", value: chosenName)
                    }
                    .accessibilityIdentifier("aura.eegEntry.what")
                    if code == Self.ownCode {
                        TextField("In Your Own Words", text: $own)
                            .accessibilityIdentifier("aura.eegEntry.own")
                    }
                }
                Section {
                    AuraStartFields(start: $start, identifier: "aura.eegEntry.start")
                    if isMoment {
                        Text("A moment: it has no length.")
                    } else if entry == nil {
                        AuraChoiceRow(
                            title: "Length", selection: $lengthMinutes,
                            options: [(Int?.none, String(localized: "Still Going"))]
                                + [15, 30, 45, 60].map {
                                    (Int?.some($0), String(localized: "\($0) Minutes"))
                                }
                        )
                        .accessibilityIdentifier("aura.eegEntry.length")
                    } else {
                        Toggle("It Has Ended", isOn: $hasEnd)
                            .accessibilityIdentifier("aura.eegEntry.hasEnd")
                        if hasEnd {
                            AuraStartFields(start: $end, identifier: "aura.eegEntry.end")
                            AuraDurationField(
                                title: "Length",
                                seconds: Binding(
                                    get: { max(0, Int(end.timeIntervalSince(start).rounded())) },
                                    set: { end = start.addingTimeInterval(Double($0)) }),
                                identifier: "aura.eegEntry.lengthWheels")
                        }
                    }
                } header: {
                    AuraSectionHeader("When")
                } footer: {
                    if tooEarly {
                        Text("This is before the session started. Choose a later time.")
                            .foregroundStyle(Color.primary)
                    } else if entry == nil && !isMoment {
                        Text(
                            "Still Going lasts until the next entry, or until you tap Finished. Times can be changed later."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
                if entry == nil, !open.isEmpty, code != nil {
                    Section {
                        ForEach(open) { item in
                            Toggle(
                                "End \(AuraEegText.activityName(item)) Here",
                                isOn: Binding(
                                    get: { ending.contains(item.id) },
                                    set: {
                                        if $0 {
                                            ending.insert(item.id)
                                        } else {
                                            ending.remove(item.id)
                                        }
                                    }))
                        }
                    } header: {
                        AuraSectionHeader("Still Going")
                    } footer: {
                        Text("Turn on what ended when this began. Eating and talking may overlap.")
                            .foregroundStyle(Color.primary)
                    }
                }
                AuraScaleSection(
                    model: model, selection: $mood, header: "How Did They Feel? (Optional)",
                    identifier: "aura.eegEntry.scale")
                AuraFeelingsSection(
                    model: model, chosen: $feelings, identifier: "aura.eegEntry.feeling")
                Section {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle(entry == nil ? "Add an Entry" : "Change the Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(!canSave)
                        .accessibilityIdentifier("aura.eegEntry.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                // Once: onAppear runs again on coming back from a list the form opened, and
                // filling again would undo what was just chosen.
                guard !filled else { return }
                filled = true
                fill()
            }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        private var canSave: Bool {
            guard let code, !tooEarly else { return false }
            return code != Self.ownCode || !own.trimmingCharacters(in: .whitespaces).isEmpty
        }

        private var chosenName: String {
            switch code {
            case nil: String(localized: "Choose")
            case Self.ownCode?: String(localized: "Other")
            case let code?: AuraLabels.text(code)
            }
        }

        @State private var filled = false

        private func fill() {
            guard let entry else {
                code = presetCode
                return
            }
            code = entry.activityCode ?? Self.ownCode
            own = entry.customText
            start = AuraEegText.date(entry.startMs)
            hasEnd = entry.endMs != nil
            end = AuraEegText.date(entry.endMs ?? entry.startMs)
            mood = entry.moodCode
            feelings = Set(entry.feelings)
            notes = entry.notes
        }

        private func save() async {
            guard let code else { return }
            let chosen = code == Self.ownCode ? nil : code
            let text = code == Self.ownCode ? own.trimmingCharacters(in: .whitespaces) : ""
            let feelingList =
                model.catalogue.map {
                    Wellbeing.cleanFeelings(Array(feelings), catalogue: $0)
                } ?? []
            var item =
                entry
                ?? EegActivity(
                    patientId: model.patientId, sessionId: session.id, startMs: startMs)
            item.activityCode = chosen
            item.customText = text
            item.moodCode = mood
            item.feelings = feelingList
            item.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            item = EegDiary.withStart(item, startMs: startMs)
            let ok: Bool
            if entry == nil {
                if isMoment {
                    item = EegDiary.withEnd(item, endMs: nil)
                } else if let minutes = lengthMinutes {
                    item = EegDiary.withLength(item, seconds: minutes * 60)
                }
                ok = await model.addEegEntry(item, ending: open.filter { ending.contains($0.id) })
            } else {
                let endMs = hasEnd && !isMoment ? Int64(end.timeIntervalSince1970 * 1000) : nil
                ok = await model.updateEegActivity(EegDiary.withEnd(item, endMs: endMs))
            }
            if ok {
                AccessibilityNotification.Announcement(String(localized: "Saved")).post()
                dismiss()
            } else {
                failed = true
            }
        }
    }

    /// The diary's list in its five groups, and Other in the person's own words.
    struct AuraEegActivityPicker: View {
        let model: AuraAppModel
        @Binding var selection: String?
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            List {
                ForEach(model.catalogue?.eegActivityGroups ?? [], id: \.self) { group in
                    Section {
                        ForEach(
                            (model.catalogue?.eegActivities ?? []).filter { $0.group == group },
                            id: \.code
                        ) { kind in
                            row(kind.code, name: AuraLabels.text(kind.code))
                        }
                        if group == "eeg_group.other" {
                            row(
                                AuraEegEntryForm.ownCode,
                                name: String(localized: "Other (Own Words)"))
                        }
                    } header: {
                        AuraSectionHeader(verbatim: AuraLabels.text(group))
                    }
                }
            }
            .navigationTitle("What Was Happening")
            .navigationBarTitleDisplayMode(.inline)
        }

        private func row(_ code: String, name: String) -> some View {
            Button {
                selection = code
                dismiss()
            } label: {
                HStack {
                    Text(verbatim: name)
                    Spacer(minLength: 8)
                    if selection == code {
                        Image(systemName: "checkmark").accessibilityHidden(true)
                    }
                }
                .frame(minHeight: AuraMetrics.minimumTarget)
                .contentShape(Rectangle())
            }
            .tint(.primary)
            .accessibilityAddTraits(selection == code ? .isSelected : [])
            .accessibilityIdentifier("aura.eegPick.\(code)")
        }
    }

    /// "Felt Something Unusual" (N12d D8): when, what was felt (the seizure editor's symptom
    /// picker, one vocabulary), and whether the recorder's event button was pressed.
    struct AuraEegEventForm: View {
        let model: AuraAppModel
        let session: EegSession
        let entry: EegActivity?
        @Environment(\.dismiss) private var dismiss
        @State private var at = Date()
        @State private var symptoms: [String] = []
        @State private var button: Bool?
        @State private var notes = ""
        @State private var picking = false
        @State private var failed = false

        private var atMs: Int64 { Int64(at.timeIntervalSince1970 * 1000) }

        var body: some View {
            Form {
                Section {
                    AuraStartFields(start: $at, identifier: "aura.eegEvent.at")
                } footer: {
                    if atMs < session.startMs {
                        Text("This is before the session started. Choose a later time.")
                            .foregroundStyle(Color.primary)
                    }
                }
                Section {
                    ForEach(symptoms, id: \.self) { code in
                        Text(AuraLabels.text(code, custom: model.ownSymptoms))
                            .swipeActions {
                                Button("Remove", systemImage: "minus.circle", role: .destructive) {
                                    symptoms.removeAll { $0 == code }
                                }
                            }
                    }
                    Button {
                        picking = true
                    } label: {
                        AuraRowLabel(title: "Add What Was Felt", systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("aura.eegEvent.addSymptom")
                } header: {
                    AuraSectionHeader("What Was Felt (Optional)")
                }
                Section {
                    AuraChoiceRow(
                        title: "Event Button Pressed", selection: $button,
                        options: [
                            (Bool?.none, String(localized: "Not Said")),
                            (Bool?.some(true), String(localized: "Yes")),
                            (Bool?.some(false), String(localized: "No")),
                        ]
                    )
                    .accessibilityIdentifier("aura.eegEvent.button")
                } footer: {
                    Text("The button on the EEG recorder, if it has one.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle("Felt Something Unusual")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(atMs < session.startMs)
                        .accessibilityIdentifier("aura.eegEvent.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .sheet(isPresented: $picking) {
                if let catalogue = model.catalogue {
                    AuraSymptomPicker(
                        phase: .aura, catalogue: catalogue, usual: [], own: model.ownSymptoms,
                        onPick: { code in
                            if !symptoms.contains(code) { symptoms.append(code) }
                        },
                        onAddOwn: { await model.addOwnSymptom($0) },
                        title: "What Was Felt")
                }
            }
            .onAppear {
                guard let entry else { return }
                at = AuraEegText.date(entry.startMs)
                symptoms = entry.symptomCodes
                button = entry.eventButton
                notes = entry.notes
            }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        private func save() async {
            var item =
                entry
                ?? EegActivity(
                    patientId: model.patientId, sessionId: session.id, kind: EegActivity.event,
                    startMs: atMs)
            item.startMs = atMs
            item.symptomCodes = symptoms
            item.eventButton = button
            item.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            let ok =
                entry == nil
                ? await model.addEegEntry(item) : await model.updateEegActivity(item)
            if ok {
                AccessibilityNotification.Announcement(String(localized: "Saved")).post()
                dismiss()
            } else {
                failed = true
            }
        }
    }
#endif

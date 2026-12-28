// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// Add a medicine, or change one (F-501 to F-504, F-506). A change is confirmed on a sheet
    /// with when it takes effect, and is added to the medicine's history.
    struct AuraMedicationForm: View {
        /// One scheduled time with its own dose and unit; they move with the time.
        struct Slot: Identifiable, Equatable {
            let id = UUID()
            var time: String
            var dose: Double?
            var unit: String
        }

        static let ownIngredient = "__own__"

        let model: AuraAppModel
        let before: Medication?
        @Environment(\.dismiss) private var dismiss

        @State private var name = ""
        @State private var renaming = false
        @State private var reason: MedicationChanges.RenameReason?
        @State private var askingWhy = false
        /// The time whose wheel is open, if any.
        @State private var openTime: UUID?
        @State private var confirming = false
        @State private var ingredient = ""
        @State private var ownIngredient = ""
        @State private var form = "form.tablet"
        @State private var frequency = "BD"
        @State private var slots: [Slot] = []
        @State private var prnDose: Double?
        @State private var prnUnit = "mg"
        @State private var days: Set<Int> = [0, 1, 2, 3, 4, 5, 6]
        @State private var rescue = false
        @State private var emergency = false
        @State private var reminder = false
        @State private var startDay = Date.now
        @State private var problem: String?
        @State private var loaded = false
        @State private var saved = false

        var body: some View {
            Form {
                aboutSection
                scheduleSection
                if frequency != "PRN" && !slots.isEmpty { totalSection }
                optionsSection
                Section {
                    if let before {
                        if let started = before.startedAtMs {
                            Text(
                                "Started \(Self.date(started).formatted(date: .abbreviated, time: .omitted))"
                            )
                        }
                    } else {
                        DatePicker(
                            "Started On", selection: $startDay, in: ...Date.now,
                            displayedComponents: .date
                        )
                        .accessibilityIdentifier("aura.medForm.start")
                    }
                } footer: {
                    if before == nil {
                        Text("Doses are counted from this day.").foregroundStyle(Color.primary)
                    }
                }
                if let problem {
                    Section { Text(verbatim: problem).bold() }
                        .accessibilityIdentifier("aura.medForm.problem")
                }
            }
            .navigationTitle(before == nil ? "Add Medication" : "Change Medication")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(before == nil ? "Save" : "Review") { save() }
                        .disabled(!isValid)
                        .accessibilityIdentifier("aura.medForm.save")
                }
            }
            .confirmationDialog(
                "Why Is the Name Changing?", isPresented: $askingWhy, titleVisibility: .visible
            ) {
                Button("A Spelling Mistake") { renamed(.typo) }
                Button("The Brand Name") { renamed(.brand) }
                Button("A Different Medicine") { renamed(.different) }
            } message: {
                Text(
                    "A different medicine is not a new name: the old one is stopped and the new one started, each with its own history."
                )
            }
            // Back to the medicine once the sheet has closed after a save.
            .sheet(isPresented: $confirming, onDismiss: { if saved { dismiss() } }) {
                AuraConfirmChangeSheet(
                    kind: reason.flatMap(MedicationChanges.type(renaming:)) ?? "changed"
                ) { type, effective, note in
                    guard let before else { return nil }
                    let problem = await model.applyChange(
                        before: before, next: next, type: type, effectiveAtMs: effective,
                        note: note)
                    if problem == nil { saved = true }
                    return problem
                }
            }
            .onAppear(perform: load)
        }

        // MARK: Sections

        private var aboutSection: some View {
            Section {
                TextField("Name", text: $name)
                    .disabled(!renaming)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("aura.medForm.name")
                if before != nil && !renaming {
                    Button("Rename") { renaming = true }
                        .accessibilityIdentifier("aura.medForm.rename")
                }
                AuraChoiceRow(
                    title: "Active Ingredient", selection: $ingredient,
                    options: [("", String(localized: "Not Chosen"))]
                        + AuraMedText.ingredients.map { ($0, $0) }
                        + [(Self.ownIngredient, String(localized: "Another Ingredient"))])
                if ingredient == Self.ownIngredient {
                    TextField("Ingredient", text: $ownIngredient)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                }
                AuraChoiceRow(
                    title: "Form", selection: $form,
                    options: AuraMedText.forms.map { ($0, AuraLabels.text($0)) })
            } header: {
                AuraSectionHeader("Medicine")
            }
        }

        private var scheduleSection: some View {
            Section {
                AuraChoiceRow(
                    title: "How Often", selection: $frequency,
                    options: AuraMedText.frequencies.map { ($0, AuraMedText.frequencyName($0)) }
                )
                .accessibilityIdentifier("aura.medForm.frequency")
                .onChange(of: frequency) { _, new in resetTimes(for: new) }
                if frequency == "PRN" {
                    doseRow(
                        title: "Dose", dose: $prnDose, unit: $prnUnit, id: "aura.medForm.dose")
                } else {
                    ForEach($slots) { $slot in
                        // A full-width row that opens a wheel, as in the seizure editor: the
                        // compact time button is smaller than 44 points.
                        Button {
                            withAnimation { openTime = openTime == slot.id ? nil : slot.id }
                        } label: {
                            AuraTimeRowLabel(title: "Time", value: slot.time)
                        }
                        .tint(.primary)
                        .accessibilityIdentifier("aura.medForm.time.\(slot.time)")
                        if openTime == slot.id {
                            DatePicker(
                                "Time", selection: timeBinding($slot.time),
                                displayedComponents: .hourAndMinute
                            )
                            .datePickerStyle(.wheel)
                            .labelsHidden()
                        }
                        doseRow(
                            title: "Dose at \(slot.time)", dose: $slot.dose, unit: $slot.unit,
                            id: "aura.medForm.dose.\(slot.time)")
                    }
                    ForEach(AuraMedText.weekdays(), id: \.day) { weekday in
                        Toggle(
                            isOn: Binding(
                                get: { days.contains(weekday.day) },
                                set: { on in
                                    if on {
                                        days.insert(weekday.day)
                                    } else {
                                        days.remove(weekday.day)
                                    }
                                })
                        ) {
                            Text(verbatim: weekday.name)
                        }
                    }
                }
            } header: {
                AuraSectionHeader("Schedule")
            }
        }

        private var totalSection: some View {
            Section {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                    GridRow {
                        Text("Time").bold()
                        Text("Dose").bold().gridColumnAlignment(.trailing)
                    }
                    ForEach(slots.sorted { $0.time < $1.time }) { slot in
                        GridRow {
                            Text(verbatim: slot.time)
                            Text(
                                verbatim: slot.dose == nil
                                    ? "–" : AuraMedText.dose(slot.dose, slot.unit))
                        }
                        .accessibilityElement(children: .combine)
                    }
                    GridRow {
                        Text("Total a Day").bold()
                        Text(verbatim: totalText).bold()
                    }
                    .accessibilityElement(children: .combine)
                }
                .accessibilityIdentifier("aura.medForm.total")
            } header: {
                AuraSectionHeader("Daily Total")
            } footer: {
                Text("Doses in different units are never added together.")
                    .foregroundStyle(Color.primary)
            }
        }

        private var optionsSection: some View {
            Section {
                Toggle("Rescue Medicine", isOn: $rescue)
                Toggle("Show on the Emergency Screen", isOn: $emergency)
                Toggle("Dose Reminders", isOn: $reminder)
                    .accessibilityIdentifier("aura.medForm.reminder")
            } header: {
                AuraSectionHeader("Options")
            } footer: {
                Text(
                    "Rescue medicine is given in an emergency and shows with the seizure. Dose reminders also need to be on in Set-Up."
                )
                .foregroundStyle(Color.primary)
            }
        }

        @ViewBuilder
        private func doseRow(
            title: LocalizedStringKey, dose: Binding<Double?>, unit: Binding<String>, id: String
        ) -> some View {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                AuraNumberField(title: "Dose", value: dose)
                    .frame(minWidth: 60)
                    .accessibilityIdentifier(id)
            }
            AuraChoiceRow(
                title: "Unit", selection: unit,
                options: Array(Set(AuraMedText.units + [unit.wrappedValue])).sorted().map {
                    ($0, $0)
                })
        }

        // MARK: State

        private var totalText: String {
            let totals = RegimenRules.dailyTotals(regimen)
            guard !totals.isEmpty else { return "–" }
            return totals.map { AuraMedText.dose($0.total, $0.unit) }.joined(separator: " + ")
        }

        private var isValid: Bool {
            !name.trimmingCharacters(in: .whitespaces).isEmpty
                // NaN (a number that could not be read) fails ">= 0" too.
                && (prnDose ?? 0) >= 0 && slots.allSatisfy { ($0.dose ?? 0) >= 0 }
        }

        private var regimen: Regimen {
            let scheduled = frequency != "PRN"
            let sorted = slots.sorted { $0.time < $1.time }
            let first = sorted.first
            return Regimen(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                activeIngredient: ingredient == Self.ownIngredient
                    ? ownIngredient.trimmingCharacters(in: .whitespacesAndNewlines) : ingredient,
                form: form,
                dose: scheduled ? first?.dose : prnDose,
                unit: scheduled ? (first?.unit ?? prnUnit) : prnUnit,
                slotDoses: scheduled
                    ? Dictionary(
                        sorted.compactMap { slot in slot.dose.map { (slot.time, $0) } },
                        uniquingKeysWith: { a, _ in a }) : [:],
                slotUnits: scheduled
                    ? Dictionary(sorted.map { ($0.time, $0.unit) }, uniquingKeysWith: { a, _ in a })
                    : [:],
                frequency: frequency,
                scheduledTimes: scheduled ? sorted.map(\.time) : [],
                scheduledDays: days.sorted())
        }

        private var next: MedicationChanges.Next {
            .init(
                regimen: regimen, isRescue: rescue, showInEmergency: emergency,
                reminderEnabled: reminder)
        }

        private func load() {
            guard !loaded else { return }
            loaded = true
            guard let before else {
                renaming = true
                resetTimes(for: frequency)
                return
            }
            let regimen = before.regimen
            name = regimen.name
            let known = AuraMedText.ingredients.contains(regimen.activeIngredient)
            ingredient =
                regimen.activeIngredient.isEmpty
                ? "" : known ? regimen.activeIngredient : Self.ownIngredient
            ownIngredient = known ? "" : regimen.activeIngredient
            form = regimen.form ?? "form.other"
            frequency = regimen.frequency
            prnDose = regimen.dose
            prnUnit = regimen.unit.isEmpty ? "mg" : regimen.unit
            slots = regimen.scheduledTimes.map {
                Slot(
                    time: $0, dose: RegimenRules.slotDose(regimen, time: $0),
                    unit: RegimenRules.slotUnit(regimen, time: $0))
            }
            days =
                regimen.scheduledDays.isEmpty ? [0, 1, 2, 3, 4, 5, 6] : Set(regimen.scheduledDays)
            rescue = before.isRescue
            emergency = before.showInEmergency
            reminder = before.reminderEnabled
        }

        /// A new frequency starts from its usual times, keeping the first dose and unit.
        private func resetTimes(for frequency: String) {
            guard loaded else { return }
            let keep = slots.sorted { $0.time < $1.time }.first
            let times = RegimenRules.defaultTimes(frequency: frequency)
            if frequency != "PRN", Set(times) == Set(slots.map(\.time)) { return }
            slots = times.map {
                Slot(time: $0, dose: keep?.dose ?? prnDose, unit: keep?.unit ?? prnUnit)
            }
        }

        private func timeBinding(_ time: Binding<String>) -> Binding<Date> {
            Binding(
                get: {
                    let parts = time.wrappedValue.split(separator: ":").compactMap { Int($0) }
                    return Calendar.current.date(
                        bySettingHour: parts.first ?? 8, minute: parts.last ?? 0, second: 0,
                        of: .now) ?? .now
                },
                set: { date in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                    time.wrappedValue = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
                })
        }

        private func save() {
            problem = nil
            guard let before else {
                // A start today is now; an earlier day starts at its beginning.
                let now = model.currentMs
                let day = Calendar.current.startOfDay(for: startDay)
                let effective =
                    Calendar.current.isDateInToday(startDay)
                    ? now : Int64(day.timeIntervalSince1970 * 1000)
                Task {
                    problem = await model.applyChange(
                        before: nil, next: next, type: "started", effectiveAtMs: effective,
                        note: "")
                    if problem == nil { dismiss() }
                }
                return
            }
            if regimen.name != before.name && reason == nil {
                askingWhy = true
            } else {
                confirming = true
            }
        }

        private func renamed(_ why: MedicationChanges.RenameReason) {
            reason = why
            guard why == .different, let before else {
                confirming = true
                return
            }
            Task {
                problem = await model.replaceWithNew(before: before, next: next)
                if problem == nil { dismiss() }
            }
        }

        static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
    }

    /// The confirm sheet (F-502): what kind of change, when it takes effect, an optional note.
    /// Also used, without the kind, to stop a medicine or take it up again.
    struct AuraConfirmChangeSheet: View {
        let kind: String
        var title: LocalizedStringKey = "Confirm the Change"
        var confirmTitle: LocalizedStringKey = "Confirm"
        var showsKind = true
        /// Saves; returns why it was refused, or `nil`.
        let confirm: (String, Int64, String) async -> String?

        @Environment(\.dismiss) private var dismiss
        @State private var type = "changed"
        @State private var when = Date.now
        @State private var note = ""
        @State private var problem: String?

        var body: some View {
            NavigationStack {
                Form {
                    if showsKind {
                        Section {
                            Picker("Kind of Change", selection: $type) {
                                Text("A Change").tag("changed")
                                Text("A Correction").tag("correction")
                            }
                            .pickerStyle(.inline)
                            .labelsHidden()
                            .accessibilityIdentifier("aura.confirm.kind")
                        } footer: {
                            Text(
                                type == "correction"
                                    ? "A correction fixes something entered wrongly; the medicine was always taken like this."
                                    : "A change: the medicine is taken differently from the day and time below."
                            )
                            .foregroundStyle(Color.primary)
                        }
                    }
                    Section {
                        DatePicker("Takes Effect", selection: $when, in: ...Date.now)
                            .accessibilityIdentifier("aura.confirm.when")
                        TextField("Note", text: $note, axis: .vertical)
                    }
                    if let problem { Section { Text(verbatim: problem).bold() } }
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(confirmTitle) {
                            Task {
                                problem = await confirm(
                                    showsKind ? type : kind,
                                    Int64(when.timeIntervalSince1970 * 1000),
                                    note.trimmingCharacters(in: .whitespacesAndNewlines))
                                if problem == nil { dismiss() }
                            }
                        }
                        .accessibilityIdentifier("aura.confirm.save")
                    }
                }
                .onAppear { type = kind }
            }
        }
    }
#endif

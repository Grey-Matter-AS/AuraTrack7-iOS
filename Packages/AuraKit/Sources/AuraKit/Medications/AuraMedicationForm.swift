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
        /// In a sheet of its own: a Cancel button, as there is no Back (2027-01-02).
        var showsCancel = false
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
        /// Doses to ask about before saving (the dose check, rules.md#checking-a-dose).
        @State private var doseFlags: [DoseCheck.Flag] = []
        @FocusState private var focusedDose: String?
        /// The box scan (N11b): only for a new medication; the person checks and saves.
        @State private var scanning = false
        @State private var scanResult: BoxScan.Result?
        @State private var scanned = false

        var body: some View {
            Form {
                aboutSection
                scheduleSection
                doseSections
                if frequency != "PRN" && !slots.isEmpty { totalSection }
                if frequency != "PRN" { remindersSection }
                emergencySection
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
                if showsCancel {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .accessibilityIdentifier("aura.medForm.cancel")
                            .keyboardShortcut(.cancelAction)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(before == nil ? "Save" : "Review") { save() }
                        .disabled(!isValid)
                        .accessibilityIdentifier("aura.medForm.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .alert(
                Text(verbatim: Self.checkTitle(doseFlags)),
                isPresented: Binding(
                    get: { !doseFlags.isEmpty }, set: { if !$0 { doseFlags = [] } })
            ) {
                Button(
                    doseFlags.count > 1 ? "Correct the Doses" : "Correct the Dose", role: .cancel
                ) {
                    let first = doseFlags.first
                    doseFlags = []
                    focusedDose = first.map {
                        $0.time.map { "aura.medForm.dose.\($0)" } ?? "aura.medForm.dose"
                    }
                }
                .keyboardShortcut(.defaultAction)
                Button("Save as Entered") {
                    doseFlags = []
                    save(checked: true)
                }
            } message: {
                Text(verbatim: Self.checkMessage(doseFlags))
            }
            .confirmationDialog(
                "Why Is the Name Changing?", isPresented: $askingWhy, titleVisibility: .visible
            ) {
                Button("A Spelling Mistake") { renamed(.typo) }
                Button("The Brand Name") { renamed(.brand) }
                Button("A Different Medication") { renamed(.different) }
            } message: {
                Text(
                    "A different medication is not just a new name. The old one is stopped and the new one is started, each with its own history."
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
                    if problem == nil {
                        saved = true
                        await model.medicineReminderTurnedOn(reminder)
                    }
                    return problem
                }
            }
            .onAppear(perform: load)
        }

        // MARK: Sections

        private var aboutSection: some View {
            Section {
                if before == nil {
                    Button {
                        scanning = true
                    } label: {
                        AuraRowLabel(title: "Scan the Box", systemImage: "camera.viewfinder")
                    }
                    .accessibilityIdentifier("aura.medForm.scan")
                }
                TextField("Name", text: $name)
                    .disabled(!renaming)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("aura.medForm.name")
                    // The scan's sheet and question are on this row, which is always there: on a
                    // Section in a Form they would go to every row.
                    .sheet(isPresented: $scanning) {
                        NavigationStack { AuraBoxScanView { scanResult = $0 } }
                    }
                    .confirmationDialog(
                        "Which Is the Name?",
                        isPresented: askingName, titleVisibility: .visible
                    ) {
                        ForEach(nameChoices, id: \.self) { line in
                            Button {
                                if let result = scanResult { applyScan(result, name: line) }
                            } label: {
                                Text(verbatim: line)
                            }
                        }
                        Button("None of These", role: .cancel) {
                            if let result = scanResult { applyScan(result, name: nil) }
                        }
                    }
                    .onChange(of: scanResult) { _, result in
                        if let result, result.nameCandidates.isEmpty {
                            applyScan(result, name: nil)
                        }
                    }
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
                AuraSectionHeader("Medication")
            } footer: {
                if scanned {
                    Text(
                        "Filled in from the box. Check the name, and that the dose below is the prescribed dose, not only the strength of one tablet."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }

        /// The lines the scan read that could be the name (at most 6).
        private var nameChoices: [String] {
            Array((scanResult?.nameCandidates ?? []).prefix(6))
        }

        private var askingName: Binding<Bool> {
            Binding(
                get: { !nameChoices.isEmpty },
                set: { shown in
                    if !shown, let result = scanResult { applyScan(result, name: nil) }
                })
        }

        /// Fills in what the scan read; nothing typed already is overwritten except an empty
        /// field. Saving still goes through the dose check.
        private func applyScan(_ result: BoxScan.Result, name chosen: String?) {
            scanResult = nil
            if let chosen, name.isEmpty { name = chosen }
            if let found = result.ingredient, ingredient.isEmpty { ingredient = found }
            switch result.piece {
            case "capsule": form = "form.capsule"
            case "ml": form = "form.liquid"
            case "tablet": form = "form.tablet"
            default: break
            }
            if let strength = result.strength, let unit = result.strengthUnit, !result.perMl {
                if frequency == "PRN" {
                    if prnDose == nil {
                        prnDose = strength
                        prnUnit = unit
                    }
                } else {
                    for index in slots.indices where slots[index].dose == nil {
                        slots[index].dose = strength
                        slots[index].unit = unit
                    }
                }
            }
            scanned = true
        }

        /// How often, and on which days (one row that opens the list, as Repeat for an alarm).
        private var scheduleSection: some View {
            Section {
                AuraChoiceRow(
                    title: "How Often", selection: $frequency,
                    options: AuraMedText.frequencies.map { ($0, AuraMedText.frequencyName($0)) }
                )
                .accessibilityIdentifier("aura.medForm.frequency")
                .onChange(of: frequency) { _, new in resetTimes(for: new) }
                if frequency != "PRN" {
                    NavigationLink {
                        AuraWeekdaysView(days: $days)
                    } label: {
                        AuraTimeRowLabel(title: "Days", value: AuraMedText.daysSummary(days))
                    }
                    .accessibilityIdentifier("aura.medForm.days")
                }
            } header: {
                AuraSectionHeader("Schedule")
            }
        }

        /// One section per dose time: its time, amount and unit together.
        @ViewBuilder private var doseSections: some View {
            if frequency == "PRN" {
                Section {
                    doseRow(dose: $prnDose, unit: $prnUnit, id: "aura.medForm.dose")
                } header: {
                    AuraSectionHeader("Dose")
                }
            } else {
                ForEach($slots) { $slot in
                    Section {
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
                            dose: $slot.dose, unit: $slot.unit,
                            id: "aura.medForm.dose.\(slot.time)")
                    } header: {
                        AuraSectionHeader(verbatim: doseHeader(slot.id))
                    }
                }
            }
        }

        /// "Dose", or "Dose 1 of 3" when there are more.
        private func doseHeader(_ id: UUID) -> String {
            guard slots.count > 1, let index = slots.firstIndex(where: { $0.id == id }) else {
                return String(localized: "Dose")
            }
            return String(localized: "Dose \(index + 1) of \(slots.count)")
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
                            // What will be stored: a time left empty takes the first dose
                            // (RegimenRules.slotDose), as the total counts it. Never "–" while
                            // the total includes it.
                            let dose = RegimenRules.slotDose(regimen, time: slot.time)
                            Text(
                                verbatim: dose == nil
                                    ? "–"
                                    : AuraMedText.dose(
                                        dose, RegimenRules.slotUnit(regimen, time: slot.time)))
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

        /// This medicine's reminders. Turning one on also turns on dose reminders on this iPhone
        /// (Settings → Medications), so the two never disagree without it showing.
        private var remindersSection: some View {
            Section {
                Toggle("Remind at Dose Times", isOn: $reminder)
                    .accessibilityIdentifier("aura.medForm.reminder")
            } header: {
                AuraSectionHeader("Reminders")
            }
        }

        private var emergencySection: some View {
            Section {
                Toggle("Rescue Medication", isOn: $rescue)
                Toggle("Show on the Emergency Screen", isOn: $emergency)
            } header: {
                AuraSectionHeader("Emergency")
            }
        }

        @ViewBuilder
        private func doseRow(dose: Binding<Double?>, unit: Binding<String>, id: String) -> some View
        {
            HStack {
                Text("Amount")
                Spacer(minLength: 8)
                AuraNumberField(title: "Dose", value: dose)
                    .frame(minWidth: 60)
                    .focused($focusedDose, equals: id)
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

        private func save(checked: Bool = false) {
            problem = nil
            if !checked {
                let flags = DoseCheck.check(before: before?.regimen, next: regimen)
                if !flags.isEmpty {
                    doseFlags = flags
                    return
                }
            }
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
                    if problem == nil {
                        await model.medicineReminderTurnedOn(reminder)
                        dismiss()
                    }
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

        // MARK: The dose check's question (wording approved 2026-12-28)

        static func checkTitle(_ flags: [DoseCheck.Flag]) -> String {
            guard flags.count == 1, let flag = flags.first else {
                return String(localized: "Check These Doses")
            }
            guard let time = flag.time else { return String(localized: "Check the Dose") }
            return String(localized: "Check the Dose at \(time)")
        }

        static func checkMessage(_ flags: [DoseCheck.Flag]) -> String {
            func amount(_ dose: Double, _ unit: String) -> String { AuraMedText.dose(dose, unit) }
            if flags.count == 1, let flag = flags.first {
                let entered = amount(flag.dose, flag.unit)
                if flag.reason == .aboveLimit {
                    return String(
                        localized:
                            "You entered \(entered) for one dose. This is a very large number for a single dose, so it may be a typing mistake.\nSave it only if this is the prescribed dose."
                    )
                }
                let until = amount(flag.until ?? 0, flag.unit)
                return String(
                    localized:
                        "You entered \(entered). Until now it was \(until).\nIf this is the new prescribed dose, save it. If it is a typing mistake, correct it."
                )
            }
            let lines = flags.map { flag in
                let time = flag.time ?? String(localized: "When needed")
                let entered = amount(flag.dose, flag.unit)
                if flag.reason == .aboveLimit {
                    return String(
                        localized:
                            "\(time): you entered \(entered) for one dose, a very large number for a single dose."
                    )
                }
                let until = amount(flag.until ?? 0, flag.unit)
                return String(localized: "\(time): you entered \(entered), until now \(until).")
            }
            return
                (lines
                + [
                    String(
                        localized:
                            "If these are the new prescribed doses, save them. If not, correct them."
                    )
                ]).joined(separator: "\n")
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
                                    ? "A correction fixes something entered wrongly. The medication was always taken this way."
                                    : "A change means the medication is taken differently from the day and time below."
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
                            .keyboardShortcut(.cancelAction)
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
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .onAppear { type = kind }
            }
        }
    }

    /// The days a medicine is taken: a checklist, as Repeat for an alarm in the Clock app.
    struct AuraWeekdaysView: View {
        @Binding var days: Set<Int>

        var body: some View {
            List {
                ForEach(AuraMedText.weekdays(full: true), id: \.day) { weekday in
                    Button {
                        if days.contains(weekday.day) {
                            days.remove(weekday.day)
                        } else {
                            days.insert(weekday.day)
                        }
                    } label: {
                        HStack {
                            Text(verbatim: weekday.name).foregroundStyle(Color.primary)
                            Spacer()
                            if days.contains(weekday.day) {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.tint)
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: AuraMetrics.minimumTarget)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(days.contains(weekday.day) ? .isSelected : [])
                    .accessibilityIdentifier("aura.days.\(weekday.day)")
                }
            }
            .navigationTitle("Days")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
#endif

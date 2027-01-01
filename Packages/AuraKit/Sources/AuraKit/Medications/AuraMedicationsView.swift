// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// Medications (F-501 to F-509): today's doses, the medicines being taken and those stopped,
    /// Add Medication, Extra Dose and Dose History.
    struct AuraMedicationsView: View {
        let model: AuraAppModel
        /// Inside More's stack (before the first medicine) it must not make a stack of its own.
        var ownStack = true

        var body: some View {
            if ownStack {
                NavigationStack { AuraMedicationsList(model: model) }
            } else {
                AuraMedicationsList(model: model)
            }
        }
    }

    struct AuraMedicationsList: View {
        let model: AuraAppModel
        @Environment(\.auraSplitDetail) private var split
        @State private var adding = false
        @State private var extra = false

        var body: some View {
            let active = model.medications.filter(\.active)
            let stopped = model.medications.filter { !$0.active }
            List {
                if model.medicinesNotShown > 0 {
                    Section {
                        Label(
                            "\(model.medicinesNotShown) medication entries from a newer version of the app are not shown here. They are kept and included in backups.",
                            systemImage: "tray.full")
                    }
                }
                if !model.todayRows().isEmpty {
                    Section {
                        AuraDosePanel(model: model)
                    } header: {
                        AuraSectionHeader("Today's Doses")
                    }
                }
                Section {
                    Button {
                        AuraSplitDetail.open(in: split, id: "add", elsewhere: { adding = true }) {
                            AuraMedicationForm(model: model, before: nil)
                        }
                    } label: {
                        AuraRowLabel(title: "Add Medication", systemImage: "plus")
                    }
                    .accessibilityIdentifier("aura.meds.add")
                    if !active.isEmpty {
                        Button {
                            extra = true
                        } label: {
                            AuraRowLabel(title: "Extra Dose", systemImage: "pills")
                        }
                        .accessibilityIdentifier("aura.meds.extra")
                    }
                    if !model.medications.isEmpty {
                        AuraSplitLink(id: "doseHistory") {
                            AuraDoseHistoryView(model: model)
                        } label: {
                            AuraRowLabel(title: "Dose History", systemImage: "calendar")
                        }
                        .accessibilityIdentifier("aura.meds.history")
                    }
                }
                Section {
                    if active.isEmpty {
                        Text("No medications added yet.")
                    }
                    ForEach(active) { row($0) }
                } header: {
                    AuraSectionHeader("Being Taken")
                }
                if !stopped.isEmpty {
                    Section {
                        ForEach(stopped) { row($0) }
                    } header: {
                        AuraSectionHeader("Stopped")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Medications")
            .navigationDestination(isPresented: $adding) {
                AuraMedicationForm(model: model, before: nil)
            }
            .sheet(isPresented: $extra) { AuraExtraDoseSheet(model: model) }
        }

        private func row(_ medication: Medication) -> some View {
            AuraSplitLink(id: "medication.\(medication.id)") {
                AuraMedicationDetailView(model: model, medicationId: medication.id)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: medication.name).font(.headline)
                    Text(verbatim: AuraMedText.summary(medication.regimen))
                    if medication.isRescue { Text("Rescue Medication").font(.callout) }
                }
            }
            .accessibilityIdentifier("aura.meds.medicine.\(medication.id)")
        }
    }

    /// An extra dose (F-105): rescue medicine, or a dose outside the schedule.
    struct AuraExtraDoseSheet: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var medicationId = ""
        @State private var amount: Double?
        @State private var when = Date.now
        @State private var note = ""
        @State private var problem: String?

        var body: some View {
            let active = model.medications.filter(\.active)
            let chosen = active.first { $0.id == medicationId }
            NavigationStack {
                Form {
                    Picker("Medication", selection: $medicationId) {
                        ForEach(active) { medication in
                            Text(verbatim: medication.name).tag(medication.id)
                        }
                    }
                    .accessibilityIdentifier("aura.extra.medicine")
                    HStack {
                        Text("Amount")
                        Spacer(minLength: 8)
                        AuraNumberField(title: "Amount", value: $amount)
                            .accessibilityIdentifier("aura.extra.amount")
                        Text(verbatim: chosen?.regimen.unit ?? "")
                    }
                    DatePicker("When", selection: $when, in: ...Date.now)
                    TextField("Note", text: $note, axis: .vertical)
                    if let problem { Text(verbatim: problem).bold() }
                }
                .navigationTitle("Extra Dose")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            guard let chosen else { return }
                            Task {
                                let ms = Int64(when.timeIntervalSince1970 * 1000)
                                if await model.logExtra(
                                    chosen, amount: amount, atMs: ms,
                                    note: note.trimmingCharacters(in: .whitespacesAndNewlines))
                                {
                                    dismiss()
                                } else {
                                    problem = AuraAppModel.saveProblem
                                }
                            }
                        }
                        .disabled(chosen == nil || !((amount ?? 0) >= 0))
                        .accessibilityIdentifier("aura.extra.save")
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .onAppear {
                    // Rescue medicine first: it is what an extra dose usually is.
                    let first = active.first(where: \.isRescue) ?? active.first
                    medicationId = first?.id ?? ""
                    amount = first?.regimen.dose
                }
                .onChange(of: medicationId) {
                    amount = active.first { $0.id == medicationId }?.regimen.dose
                }
            }
        }
    }

    /// Dose History (F-405): 7, 14 or 30 days, each scheduled dose with its state; tap to change
    /// it. A changed dose is marked "Edited".
    struct AuraDoseHistoryView: View {
        let model: AuraAppModel
        @State private var span = 7
        @State private var editing: DoseRow?

        var body: some View {
            let today = model.todayKey
            let from = LocalDates.addingDays(-(span - 1), to: today, zone: .current) ?? today
            let days = DoseDay.grid(
                fromDay: from, toDay: today, medications: model.medications,
                changes: model.medicationChanges, logs: model.doseLogs, nowMs: model.currentMs,
                zone: .current
            ).filter { !$0.rows.isEmpty }
            List {
                Section {
                    Picker("Days", selection: $span) {
                        Text("7 Days").tag(7)
                        Text("14 Days").tag(14)
                        Text("30 Days").tag(30)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("aura.doseHistory.span")
                }
                if days.isEmpty {
                    Text("No doses were scheduled on these days.")
                }
                ForEach(days, id: \.day) { day in
                    Section {
                        ForEach(day.rows) { row in
                            Button {
                                editing = row
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(
                                        verbatim: [
                                            row.time, row.name,
                                            AuraMedText.dose(row.dose, row.unit),
                                        ].filter { !$0.isEmpty }.joined(separator: " · "))
                                    AuraDoseStatus(
                                        state: row.state,
                                        label: row.state == DoseRow.due
                                            ? String(localized: "Not Marked")
                                            : AuraMedText.state(row.state),
                                        detail: statusDetail(row))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .tint(.primary)
                            .accessibilityIdentifier("aura.doseHistory.\(row.id)")
                        }
                    } header: {
                        AuraSectionHeader(verbatim: dayTitle(day.day))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Dose History")
            .sheet(item: $editing) { row in AuraEditDoseSheet(model: model, row: row) }
        }

        /// The time taken and "Edited", beside the state's pill.
        private func statusDetail(_ row: DoseRow) -> String? {
            var parts: [String] = []
            if let log = row.log, log.status != "missed" {
                let at = Date(timeIntervalSince1970: Double(log.takenAtMs) / 1000)
                parts.append(at.formatted(date: .omitted, time: .shortened))
            }
            if let log = row.log, model.editedDoses.contains(log.id) {
                parts.append(String(localized: "Edited"))
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }

        private func dayTitle(_ day: String) -> String {
            let ms = LocalDates.parseDate(day, zone: .current) ?? 0
            return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                .dateTime.weekday(.wide).day().month(.wide))
        }
    }

    /// Changes one dose in Dose History: status, when, note.
    struct AuraEditDoseSheet: View {
        let model: AuraAppModel
        let row: DoseRow
        @Environment(\.dismiss) private var dismiss
        @State private var status = "taken"
        @State private var when = Date.now
        @State private var note = ""
        @State private var problem: String?

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        Picker("Status", selection: $status) {
                            ForEach(["taken", "early", "late", "assumed", "missed"], id: \.self) {
                                Text(verbatim: AuraMedText.state($0)).tag($0)
                            }
                        }
                        .accessibilityIdentifier("aura.editDose.status")
                        DatePicker("Taken At", selection: $when)
                        TextField("Note", text: $note, axis: .vertical)
                            .accessibilityIdentifier("aura.editDose.note")
                    } footer: {
                        Text("The change is kept in the dose's history and shown as Edited.")
                            .foregroundStyle(Color.primary)
                    }
                    if let problem { Text(verbatim: problem).bold() }
                }
                .navigationTitle(Text(verbatim: "\(row.time) · \(row.name)"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            Task {
                                if await model.setDose(
                                    row, status: status,
                                    takenAtMs: Int64(when.timeIntervalSince1970 * 1000),
                                    note: note.trimmingCharacters(in: .whitespacesAndNewlines))
                                {
                                    dismiss()
                                } else {
                                    problem = AuraAppModel.saveProblem
                                }
                            }
                        }
                        .accessibilityIdentifier("aura.editDose.save")
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .onAppear {
                    status = row.log?.status ?? "taken"
                    when = Date(
                        timeIntervalSince1970: Double(row.log?.takenAtMs ?? row.slotMs) / 1000)
                    note = row.log?.note ?? ""
                }
            }
        }
    }
#endif

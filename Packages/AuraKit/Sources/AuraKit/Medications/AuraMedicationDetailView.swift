// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// One medicine (F-502, F-504, F-505): what it is now, its change history, and Change, Stop,
    /// Restart and Delete (for a mistake only).
    struct AuraMedicationDetailView: View {
        let model: AuraAppModel
        let medicationId: String
        @Environment(\.dismiss) private var dismiss
        @State private var changing = false
        @State private var sheet: Sheet?
        @State private var supplyForm: AuraSupplyForm.Mode?
        @State private var deleting = false

        enum Sheet: String, Identifiable {
            case stop, restart
            var id: String { rawValue }
        }

        var body: some View {
            if let medication = model.medication(medicationId) {
                content(medication)
            } else {
                ContentUnavailableView {
                    Label("This Medication Is Gone", systemImage: "pills")
                } description: {
                    Text("This medication was deleted, on this device or on another one.")
                        .foregroundStyle(Color.primary)
                }
            }
        }

        private func content(_ medication: Medication) -> some View {
            List {
                Section {
                    Text(verbatim: AuraMedText.summary(medication.regimen)).font(.headline)
                    if !medication.regimen.activeIngredient.isEmpty {
                        Text(verbatim: medication.regimen.activeIngredient)
                    }
                    if let form = medication.regimen.form {
                        Text(verbatim: AuraLabels.text(form))
                    }
                    Text(verbatim: dates(medication))
                    let flags = [
                        medication.isRescue ? String(localized: "Rescue Medication") : nil,
                        medication.showInEmergency
                            ? String(localized: "On the Emergency Screen") : nil,
                        medication.reminderEnabled
                            ? String(localized: "Reminds at Dose Times") : nil,
                    ].compactMap { $0 }
                    if !flags.isEmpty { Text(verbatim: flags.joined(separator: " · ")) }
                }
                AuraSupplySection(model: model, medication: medication, form: $supplyForm)
                Section {
                    if medication.active {
                        Button {
                            changing = true
                        } label: {
                            AuraRowLabel(title: "Change", systemImage: "square.and.pencil")
                        }
                        .accessibilityIdentifier("aura.med.change")
                        Button(role: .destructive) {
                            sheet = .stop
                        } label: {
                            AuraRowLabel(
                                title: "Stop Medication", systemImage: "stop.circle", iconTint: .red
                            )
                        }
                        .accessibilityIdentifier("aura.med.stop")
                    } else {
                        Button {
                            sheet = .restart
                        } label: {
                            AuraRowLabel(
                                title: "Restart Medication", systemImage: "arrow.uturn.backward")
                        }
                        .accessibilityIdentifier("aura.med.restart")
                    }
                    Button(role: .destructive) {
                        deleting = true
                    } label: {
                        AuraRowLabel(
                            title: "Delete, Entered by Mistake", systemImage: "trash",
                            iconTint: .red)
                    }
                    .accessibilityIdentifier("aura.med.delete")
                }
                Section {
                    let history = model.changes(of: medication.id)
                    if history.isEmpty { Text("No changes recorded.") }
                    ForEach(history) { change in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: title(change)).font(.headline)
                            if let from = change.from, change.type != "started" {
                                Text(verbatim: AuraMedText.summary(from))
                            }
                            if let to = change.to {
                                Text(verbatim: "→ \(AuraMedText.summary(to))")
                            }
                            if let from = change.from, let to = change.to, from.name != to.name {
                                Text(verbatim: "\(from.name) → \(to.name)")
                            }
                            if !change.note.isEmpty { Text(verbatim: change.note).font(.callout) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    AuraSectionHeader("Changes")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(Text(verbatim: medication.name))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $changing) {
                AuraMedicationForm(model: model, before: medication)
            }
            .sheet(item: $supplyForm) { mode in
                NavigationStack {
                    AuraSupplyForm(model: model, medication: medication, mode: mode)
                }
            }
            .sheet(item: $sheet) { which in
                AuraConfirmChangeSheet(
                    kind: which == .stop ? "stopped" : "started",
                    title: which == .stop
                        ? "Stop \(medication.name)" : "Restart \(medication.name)",
                    confirmTitle: which == .stop ? "Stop" : "Restart",
                    showsKind: false
                ) { type, effective, note in
                    await model.applyChange(
                        before: medication,
                        next: .init(
                            regimen: medication.regimen, isRescue: medication.isRescue,
                            showInEmergency: medication.showInEmergency,
                            reminderEnabled: medication.reminderEnabled),
                        type: type, effectiveAtMs: effective, note: note)
                }
            }
            .confirmationDialog(
                "Delete \(medication.name)?", isPresented: $deleting, titleVisibility: .visible
            ) {
                Button("Delete Medication", role: .destructive) {
                    Task { if await model.deleteMedication(medication.id) { dismiss() } }
                }
                .accessibilityIdentifier("aura.med.delete.confirm")
                Button("Keep It", role: .cancel) {}
            } message: {
                Text(
                    "Only for a medication entered by mistake. To end a medication, stop it instead, so its history is kept. This cannot be undone."
                )
            }
        }

        private func dates(_ medication: Medication) -> String {
            func day(_ ms: Int64) -> String {
                AuraMedicationForm.date(ms).formatted(date: .abbreviated, time: .omitted)
            }
            var parts: [String] = []
            if medication.active {
                parts.append(String(localized: "Being Taken"))
            } else if let stopped = medication.stoppedAtMs {
                parts.append(String(localized: "Stopped \(day(stopped))"))
            } else {
                parts.append(String(localized: "Stopped"))
            }
            if let started = medication.startedAtMs {
                parts.append(String(localized: "Started \(day(started))"))
            }
            return parts.joined(separator: " · ")
        }

        private func title(_ change: MedicationChange) -> String {
            let when = AuraMedicationForm.date(change.effectiveAtMs).formatted(
                date: .abbreviated, time: .shortened)
            var parts = [when, AuraMedText.changeType(change.type)]
            if change.isBaseline {
                parts.append(String(localized: "As It Was When Tracking Began"))
            }
            return parts.joined(separator: " · ")
        }
    }
#endif

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraReports
    import SwiftUI
    import UniformTypeIdentifiers

    /// Import a CSV file (F-801, docs/spec/csv.md): choose the file and how its dates are written,
    /// see per block what would come in, what is already here and every row that cannot be read
    /// with its line and reason; nothing is written until Import, then all of it in one go.
    struct AuraImportView: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var choosing = false
        @State private var text: String?
        @State private var fileName = ""
        @State private var order: CSVReader.DateOrder = .dmy
        @State private var plan: CSVImportPlan?
        @State private var imported: Int?
        @State private var problem: String?
        @State private var working = false

        var body: some View {
            Form {
                if let imported {
                    Section {
                        Label("Imported: \(imported)", systemImage: "checkmark.circle")
                            .accessibilityIdentifier("aura.import.done")
                    }
                } else {
                    choose
                    if let plan { preview(plan) }
                }
            }
            .navigationTitle("Import a CSV File")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(imported == nil ? "Cancel" : "Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .fileImporter(
                isPresented: $choosing,
                allowedContentTypes: [.commaSeparatedText, .plainText, .text]
            ) {
                if case .success(let url) = $0 { read(url) }
            }
            .onChange(of: order) { Task { await makePlan() } }
        }

        @ViewBuilder private var choose: some View {
            Section {
                Button {
                    choosing = true
                } label: {
                    LabeledContent("File") {
                        Text(verbatim: fileName.isEmpty ? String(localized: "Choose…") : fileName)
                            .foregroundStyle(Color.primary)
                    }
                }
                .accessibilityIdentifier("aura.import.choose")
                Picker("Dates Are Written", selection: $order) {
                    Text("Day First (31.12.2026)").tag(CSVReader.DateOrder.dmy)
                    Text("Month First (12/31/2026)").tag(CSVReader.DateOrder.mdy)
                    Text("Year First (2026-12-31)").tag(CSVReader.DateOrder.ymd)
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("aura.import.order")
            } footer: {
                Text(
                    problem
                        ?? String(
                            localized:
                                "Seizures, symptoms between seizures and wellbeing check-ins are imported for the person chosen here. Medications and the EEG diary are moved with a backup instead."
                        )
                )
                .foregroundStyle(Color.primary)
            }
        }

        @ViewBuilder private func preview(_ plan: CSVImportPlan) -> some View {
            if plan.newerVersion {
                Section {
                    AuraRowLabel(
                        title:
                            "This file was made by a newer version of AuraTrack7. Update the app to import it.",
                        systemImage: "exclamationmark.triangle.fill", iconTint: .orange)
                }
                .accessibilityIdentifier("aura.import.newerVersion")
            }
            if !plan.firstStarts.isEmpty {
                Section {
                    ForEach(Array(plan.firstStarts.enumerated()), id: \.offset) { _, start in
                        Text(Date(timeIntervalSince1970: Double(start) / 1000), format: .dateTime)
                    }
                } header: {
                    AuraSectionHeader("First Seizures as Read")
                } footer: {
                    Text("If these dates look wrong, change how dates are written above.")
                        .foregroundStyle(Color.primary)
                }
            }
            Section {
                ForEach(plan.blocks, id: \.section) { block in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: block.section).font(.headline)
                        Text(
                            "Rows: \(block.found). To import: \(block.ready). Already here: \(block.alreadyThere). Cannot be read: \(block.rejected)."
                        )
                    }
                    .accessibilityElement(children: .combine)
                }
                ForEach(plan.unknownSections, id: \.self) { section in
                    Text("A section this version does not know: \(section)")
                }
            } header: {
                AuraSectionHeader("In the File")
            }
            if !plan.problems.isEmpty {
                Section {
                    ForEach(Array(plan.problems.enumerated()), id: \.offset) { _, problem in
                        Text(
                            verbatim: "\(problem.section), line \(problem.line): \(problem.reason)")
                    }
                } header: {
                    AuraSectionHeader("Not Imported")
                } footer: {
                    Text(
                        "These rows are listed, never dropped silently. The file itself is not changed."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            Section {
                Button("Import \(plan.records.count)") { Task { await commit(plan) } }
                    .disabled(plan.records.isEmpty || working || model.isRecording)
                    .accessibilityIdentifier("aura.import.import")
                if working { ProgressView() }
            }
        }

        private func read(_ url: URL) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url),
                let value = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1)
            else {
                problem = String(localized: "The file could not be read. Nothing was changed.")
                return
            }
            fileName = url.lastPathComponent
            text = value
            problem = nil
            Task { await makePlan() }
        }

        private func makePlan() async {
            guard let text else { return }
            plan = await model.planImport(text: text, order: order)
        }

        private func commit(_ plan: CSVImportPlan) async {
            working = true
            defer { working = false }
            if await model.commitImport(plan) {
                imported = plan.records.count
            } else {
                problem = String(
                    localized: "Nothing was imported and nothing was changed. Try again.")
            }
        }
    }
#endif

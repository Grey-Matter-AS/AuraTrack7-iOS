// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraStore
    import SwiftUI

    /// Restore a backup (F-802): choose the file (or open it from Files, Mail or AirDrop), type
    /// its passphrase, see what is in it, restore, then compare per type what the file held with
    /// what this iPhone holds after. Each record merges with what is here, so nothing newer on
    /// this iPhone is lost; a file from before 7.0.8 is refused before anything is written.
    struct AuraRestoreView: View {
        let model: AuraAppModel
        @State var file: URL?
        @Environment(\.dismiss) private var dismiss
        @State private var choosing = false
        @State private var passphrase = ""
        @State private var contents: BackupContents?
        @State private var current: [String: Int] = [:]
        @State private var summary: AuraRestoreSummary?
        @State private var problem: String?
        @State private var working = false
        @State private var confirming = false

        var body: some View {
            Form {
                if let summary {
                    done(summary)
                } else if let contents {
                    preview(contents)
                } else {
                    open
                }
            }
            .navigationTitle("Restore a Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(summary == nil ? "Cancel" : "Done") { dismiss() }
                        .accessibilityIdentifier("aura.restore.done")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.auraBackup, .data]) {
                if case .success(let url) = $0 { file = url }
            }
            .confirmationDialog(
                "Restore this backup?", isPresented: $confirming, titleVisibility: .visible
            ) {
                Button("Restore") { Task { await restore() } }
                    .accessibilityIdentifier("aura.restore.confirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "Records in the backup are added to what is on this device. Where a record was changed in both, the newer change is kept. Nothing on this device is deleted."
                )
            }
        }

        // MARK: Steps

        @ViewBuilder private var open: some View {
            Section {
                Button {
                    choosing = true
                } label: {
                    LabeledContent("Backup File") {
                        Text(verbatim: file?.lastPathComponent ?? String(localized: "Choose…"))
                            .foregroundStyle(Color.primary)
                    }
                }
                .accessibilityIdentifier("aura.restore.choose")
                SecureField("Passphrase", text: $passphrase)
                    .textContentType(.password)
                    .accessibilityIdentifier("aura.restore.passphrase")
            } footer: {
                Text(
                    problem
                        ?? String(
                            localized: "The passphrase chosen when the backup was made.")
                )
                .foregroundStyle(Color.primary)
            }
            Section {
                // Never greyed out (too faint to read): what is missing is said instead.
                Button("Open the Backup") { Task { await openFile() } }
                    .disabled(working)
                    .accessibilityIdentifier("aura.restore.open")
                if working { ProgressView() }
            }
        }

        @ViewBuilder private func preview(_ contents: BackupContents) -> some View {
            Section {
                if let made = contents.exportedAtMs {
                    LabeledContent("Made") {
                        Text(Date(timeIntervalSince1970: Double(made) / 1000), format: .dateTime)
                            .foregroundStyle(Color.primary)
                    }
                }
                ForEach(types(contents.perType, current), id: \.self) { type in
                    LabeledContent(AuraRestoreText.name(type)) {
                        Text(
                            "In the backup: \(contents.perType[type] ?? 0). Here now: \(current[type] ?? 0)."
                        )
                        .foregroundStyle(Color.primary)
                    }
                    .accessibilityIdentifier("aura.restore.type.\(type)")
                }
            } header: {
                AuraSectionHeader("In the Backup")
            } footer: {
                if contents.unknownTypeRecords > 0 {
                    Text(
                        "\(contents.unknownTypeRecords) records come from a newer version of the app. They are kept, backed up and counted, never dropped."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            Section {
                Button("Restore") { confirming = true }
                    .disabled(working || model.isRecording)
                    .accessibilityIdentifier("aura.restore.restore")
                if working { ProgressView() }
                if let problem { Text(verbatim: problem).foregroundStyle(Color.primary) }
            } footer: {
                if model.isRecording {
                    Text("Not during a recording.").foregroundStyle(Color.primary)
                }
            }
        }

        @ViewBuilder private func done(_ summary: AuraRestoreSummary) -> some View {
            Section {
                Label("The backup was restored.", systemImage: "checkmark.circle")
                    .accessibilityIdentifier("aura.restore.restored")
                ForEach(summary.lines) { line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: AuraRestoreText.name(line.type)).font(.headline)
                        Text(
                            "In the backup: \(line.inFile). Before: \(line.before). Now: \(line.after)."
                        )
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                AuraSectionHeader("Comparison")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if !summary.report.differsFromBackup.isEmpty {
                        Text(
                            "\(summary.report.differsFromBackup.count) records were newer on this device, so they now differ from the backup's copy."
                        )
                    }
                    if summary.report.unknownTypeRecords > 0 {
                        Text(
                            "\(summary.report.unknownTypeRecords) records from a newer version of the app were kept as they are."
                        )
                    }
                    Text("Videos are not included in backups, so they are not restored.")
                }
                .foregroundStyle(Color.primary)
            }
        }

        // MARK: Work

        private func types(_ file: [String: Int], _ here: [String: Int]) -> [String] {
            Set(file.keys).union(here.keys).sorted {
                (AuraRestoreText.order($0), $0) < (AuraRestoreText.order($1), $1)
            }
        }

        private func openFile() async {
            guard let file, !passphrase.isEmpty else {
                problem = String(localized: "Choose the backup file and type its passphrase.")
                return
            }
            working = true
            defer { working = false }
            problem = nil
            let phrase = passphrase
            let opened = await Task.detached { () -> Result<BackupContents, Error> in
                Result { try AuraAppModel.openBackup(at: file, passphrase: phrase) }
            }.value
            switch opened {
            case .success(let value):
                current = await model.storeCounts()?.records ?? [:]
                contents = value
                passphrase = ""
            case .failure(let error):
                problem = AuraRestoreText.problem(error)
            }
        }

        private func restore() async {
            guard let contents else { return }
            working = true
            defer { working = false }
            do {
                summary = try await model.restore(contents)
                AccessibilityNotification.Announcement(
                    String(localized: "The backup was restored.")
                )
                .post()
            } catch {
                // Merging is safe to repeat: what was restored stays, nothing was deleted.
                problem = String(
                    localized:
                        "The restore stopped partway. What was restored is kept and nothing was deleted. Try again."
                )
            }
        }
    }

    /// Words for the restore and import screens.
    enum AuraRestoreText {
        static func name(_ type: String) -> String {
            switch type {
            case "patient": String(localized: "People")
            case "seizure": String(localized: "Seizures")
            case "interictalEvent": String(localized: "Symptoms Between Seizures")
            case "medication": String(localized: "Medications")
            case "medicationChange": String(localized: "Medication Changes")
            case "doseLog": String(localized: "Doses")
            case "medicationSupply": String(localized: "Medication Supply")
            case "wellbeingEntry": String(localized: "Wellbeing Check-Ins")
            case "eegSession": String(localized: "EEG Sessions")
            case "eegActivity": String(localized: "EEG Diary Entries")
            case "seizureProfile": String(localized: "Seizure Profiles")
            case "symptomSet": String(localized: "Saved Symptom Sets")
            case "customCode": String(localized: "Own Symptoms and Findings")
            case "setting": String(localized: "Settings")
            case "doctorQuestion": String(localized: "Questions for the Doctor")
            case "trip": String(localized: "Trips")
            default: String(localized: "From a newer version: \(type)")
            }
        }

        static func order(_ type: String) -> Int {
            [
                "patient", "seizure", "interictalEvent", "medication", "medicationChange",
                "doseLog",
                "medicationSupply", "wellbeingEntry", "eegSession", "eegActivity", "seizureProfile",
                "symptomSet", "customCode", "doctorQuestion", "trip", "setting",
            ].firstIndex(of: type) ?? 99
        }

        static func problem(_ error: Error) -> String {
            switch error as? BackupError {
            case .wrongPassphraseOrDamaged:
                String(localized: "Wrong passphrase, or the file is damaged. Nothing was changed.")
            case .recordsFromBefore708:
                String(
                    localized:
                        "This backup holds data from before version 7.0.8, which this app does not accept. Nothing was changed."
                )
            case .recordsFromNewerVersion:
                String(
                    localized:
                        "This file was made by a newer version of AuraTrack7. Update the app to restore it. Nothing was changed."
                )
            case .countsMismatch:
                String(
                    localized:
                        "The file is incomplete: its counts do not match. Nothing was changed.")
            default:
                String(localized: "This file is not an AuraTrack7 backup. Nothing was changed.")
            }
        }
    }
#endif

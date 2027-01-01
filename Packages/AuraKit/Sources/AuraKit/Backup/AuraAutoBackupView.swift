// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraCrypto
    import SwiftUI
    import UniformTypeIdentifiers

    /// Settings → Backup → Automatic Backup (N15, D-27): a folder (Files, iCloud Drive or a drive),
    /// how often, how many to keep, and the passphrase typed twice. The passphrase is kept in
    /// this iPhone's Keychain only; turning it off deletes it. A failed run shows on Home.
    struct AuraAutoBackupView: View {
        let model: AuraAppModel
        @State private var folder: URL?
        @State private var choosing = false
        @State private var passphrase = ""
        @State private var again = ""
        @State private var working = false
        @State private var problem: String?

        private let minimum = 8

        var body: some View {
            Form {
                if model.settings.bool("autoBackupEnabled") { on } else { off }
            }
            .navigationTitle("Automatic Backup")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) {
                if case .success(let url) = $0 { folder = url }
            }
        }

        @ViewBuilder private var on: some View {
            Section {
                LabeledContent("Folder") {
                    Text(verbatim: model.settings.string("autoBackupFolderName"))
                        .foregroundStyle(Color.primary)
                }
                LabeledContent("Last Automatic Backup") {
                    Text(verbatim: date(model.settings.int("autoBackupLastAt")))
                        .foregroundStyle(Color.primary)
                }
                .accessibilityIdentifier("aura.autoBackup.last")
                if model.autoBackupFailed {
                    Label(
                        "The last automatic backup could not be made. Check that the folder is still there.",
                        systemImage: "exclamationmark.triangle")
                }
                Button("Back Up Now") {
                    Task {
                        working = true
                        await model.runAutoBackup()
                        working = false
                    }
                }
                .disabled(working)
                .accessibilityIdentifier("aura.autoBackup.now")
                if working { ProgressView() }
            }
            Section {
                Picker(
                    "How Often",
                    selection: Binding(
                        get: { model.settings.int("autoBackupIntervalDays") },
                        set: { model.set("autoBackupIntervalDays", .int($0)) })
                ) {
                    Text("Every Day").tag(1)
                    Text("Every Week").tag(7)
                }
                Stepper(
                    "Keep the Last \(model.settings.int("autoBackupKeep"))",
                    value: Binding(
                        get: { model.settings.int("autoBackupKeep") },
                        set: { model.set("autoBackupKeep", .int($0)) }),
                    in: 1...60)
            } footer: {
                Text(
                    "Runs at night while this device is not in use, and when you open the app if a backup is due. Older automatic backups in the folder are removed. Other files are never touched."
                )
                .foregroundStyle(Color.primary)
            }
            Section {
                Button("Turn Off Automatic Backup", role: .destructive) {
                    Task { await model.turnOffAutoBackup() }
                }
                .accessibilityIdentifier("aura.autoBackup.off")
            } footer: {
                Text(
                    "Turning it off deletes the passphrase kept on this device. Backups already made stay in the folder."
                )
                .foregroundStyle(Color.primary)
            }
        }

        @ViewBuilder private var off: some View {
            Section {
                Button {
                    choosing = true
                } label: {
                    LabeledContent("Folder") {
                        Text(verbatim: folder?.lastPathComponent ?? String(localized: "Choose…"))
                            .foregroundStyle(Color.primary)
                    }
                }
                .accessibilityIdentifier("aura.autoBackup.folder")
            } footer: {
                Text(
                    "A folder in Files, on iCloud Drive, another provider or an external drive. Avoid a folder only on this device: if the device is lost, the backups are lost with it."
                )
                .foregroundStyle(Color.primary)
            }
            Section {
                SecureField("Passphrase", text: $passphrase)
                    .textContentType(.password)
                    .accessibilityIdentifier("aura.autoBackup.passphrase")
                SecureField("Passphrase Again", text: $again)
                    .textContentType(.password)
                    .accessibilityIdentifier("aura.autoBackup.again")
            } footer: {
                Text(
                    problem ?? passphraseProblem
                        ?? String(
                            localized:
                                "Kept only in this device's Keychain, never synced. Write it down too: without it no one can open the backups, not even us."
                        )
                )
                .foregroundStyle(Color.primary)
            }
            Section {
                // Never greyed out (too faint to read): what is missing is said instead.
                Button("Turn On Automatic Backup") { Task { await turnOn() } }
                    .disabled(working)
                    .accessibilityIdentifier("aura.autoBackup.on")
                if working { ProgressView() }
            }
        }

        private var passphraseProblem: String? {
            if passphrase.count < minimum {
                return String(localized: "At least \(minimum) characters.")
            }
            if BackupCrypto.passphraseProblem(passphrase) == .passphraseTooWeak {
                return String(
                    localized:
                        "Too easy to guess: avoid repeats, runs such as 12345678 and common words.")
            }
            if passphrase != again {
                return String(localized: "The two passphrases are not the same.")
            }
            return nil
        }

        private func turnOn() async {
            guard let folder else {
                problem = String(localized: "Choose a folder for the backups.")
                return
            }
            if let passphraseProblem {
                problem = passphraseProblem
                return
            }
            working = true
            defer { working = false }
            if await model.turnOnAutoBackup(folder: folder, passphrase: passphrase) {
                passphrase = ""
                again = ""
                problem = nil
            } else {
                problem = String(
                    localized:
                        "The first backup could not be written to that folder. Choose another folder."
                )
            }
        }

        private func date(_ ms: Int) -> String {
            guard ms > 0 else { return String(localized: "Never") }
            return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                date: .abbreviated, time: .shortened)
        }
    }

    /// Clear All Data (F-805): every record and video on this iPhone, after a backup is offered
    /// and the person types the confirmation word. Other devices keep their copies.
    struct AuraClearAllView: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var typed = ""
        @State private var wordMissing = false
        @State private var makingBackup = false
        @State private var working = false
        @State private var failed = false
        @State private var cleared = false

        private var word: String { String(localized: "DELETE") }

        var body: some View {
            Form {
                if cleared {
                    Section {
                        Label(
                            "All data on this device was deleted.", systemImage: "checkmark.circle"
                        )
                        .accessibilityIdentifier("aura.clearAll.done")
                    }
                } else {
                    Section {
                        Button("Make a Backup First") { makingBackup = true }
                            .accessibilityIdentifier("aura.clearAll.backup")
                    } footer: {
                        Text(
                            "This deletes every person, seizure, medication, dose, check-in, EEG diary entry, question, trip and video on this device, and turns off automatic backup. This cannot be undone."
                        )
                        .foregroundStyle(Color.primary)
                    }
                    Section {
                        TextField("Type \(word) to confirm", text: $typed, axis: .vertical)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("aura.clearAll.word")
                        // Never greyed out (too faint to read): without the word it deletes
                        // nothing and says so.
                        Button("Delete All Data", role: .destructive) { Task { await clear() } }
                            .disabled(working || model.isRecording)
                            .accessibilityIdentifier("aura.clearAll.delete")
                        if working { ProgressView() }
                    } footer: {
                        Text(
                            model.isRecording
                                ? String(localized: "Not during a recording.")
                                : wordMissing
                                    ? String(localized: "Type \(word) first. Nothing was deleted.")
                                    : String(
                                        localized:
                                            "Other devices and backups already made keep their copies."
                                    )
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle("Clear All Data")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $makingBackup) {
                NavigationStack { AuraBackupView(model: model) }
            }
            .alert("Not everything could be deleted. Try again.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }

        private func clear() async {
            guard typed.trimmingCharacters(in: .whitespacesAndNewlines) == word else {
                wordMissing = true
                return
            }
            wordMissing = false
            working = true
            defer { working = false }
            if await model.clearAllData() {
                cleared = true
                typed = ""
            } else {
                failed = true
            }
        }
    }
#endif

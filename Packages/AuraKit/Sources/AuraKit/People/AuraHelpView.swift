// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import SwiftUI

    /// The app's version, always three parts (D-22).
    enum AuraVersion {
        static var current: String {
            let text =
                Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            let parts = (text ?? "7.0.8").split(separator: ".").map(String.init)
            return (parts + ["0", "0", "0"]).prefix(3).joined(separator: ".")
        }

        /// What this version adds, for What's New and Help.
        static var whatsNew: LocalizedStringKey {
            "The first version for iPhone, iPad and Apple Watch: start a recording from the Lock Screen or the watch, show the emergency plan on the Lock Screen, make reports for the doctor, share records between your devices in a Care Circle, and keep encrypted backups."
        }
    }

    /// More → Help (F-901): what each part does, written for this app.
    struct AuraHelpView: View {
        private let sections: [(LocalizedStringKey, LocalizedStringKey)] = [
            ("What Is New", AuraVersion.whatsNew),
            (
                "Recording a Seizure",
                "Tap Start Timer when a seizure begins. In Simple mode, tap Stop when it is over. In Advanced mode, tap End Aura, End Seizure and Back to Usual Self as they happen. The app warns a minute before the alert, alerts at 5 minutes unless the plan says otherwise, and stops by itself at 12 minutes."
            ),
            (
                "Adding Details",
                "After a recording, Add Details opens the editor: the type, what happened before, during and after, and notes. Fill in only what you know. You can come back to it later."
            ),
            (
                "A Seizure That Was Not Recorded",
                "Log a Past Seizure takes when it began and how long each part lasted. Times added afterwards are marked Entered Later."
            ),
            (
                "Medications",
                "Add each medication with its doses and times. Today's doses are on Home, where you mark them as taken. Every change is kept in the medication's history. A dose far from the usual one is checked with you before it is saved."
            ),
            (
                "Wellbeing",
                "Optional, for each person: turn it on in Settings. A short daily check-in on mood and factors such as sleep and stress. The overview shows what happened on the same days as seizures. It does not show what caused them."
            ),
            (
                "EEG Diary",
                "Optional, for each person: turn it on in Settings. Start a session when the EEG starts and note what is happening. A seizure recorded during a session is added to the diary automatically."
            ),
            (
                "History",
                "All seizures in one list, with filters, a chart and a timeline. Open one to see it in full or to change it."
            ),
            (
                "Reports",
                "Reports for your doctor are made on this device and can be shared as a PDF or CSV file."
            ),
            (
                "Backup",
                "Make a Backup in Settings creates a single encrypted file with every person and record on this device, protected by your passphrase. Keep the file somewhere other than this device, and the passphrase somewhere safe: without it no one can open the file, not even us."
            ),
            (
                "Settings",
                "People, Recording Mode, the emergency plan, medications, the Care Circle, backup, the app lock, the doctor's details and the permissions the alerts rely on."
            ),
        ]

        var body: some View {
            List {
                ForEach(sections.indices, id: \.self) { index in
                    NavigationLink {
                        ScrollView {
                            Text(sections[index].1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                        }
                        .navigationTitle(sections[index].0)
                        .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Text(sections[index].0)
                    }
                    .accessibilityIdentifier("aura.help.section.\(index)")
                }
            }
            .navigationTitle("Help")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// More → About (F-902): version, what the app is and is not, the licence and the source.
    struct AuraAboutView: View {
        var body: some View {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(AuraBrand.displayName).font(.title2.bold())
                        Text("Version \(AuraVersion.current)")
                            .accessibilityIdentifier("aura.about.version")
                        Text("A seizure diary for people with epilepsy and their caregivers.")
                    }
                    .accessibilityElement(children: .combine)
                }
                Section {
                    Text(
                        "Everything is stored encrypted on this device. There is no account, no tracking and no server holding your records."
                    )
                } header: {
                    AuraSectionHeader("Your Data")
                }
                Section {
                    Text(
                        "AuraTrack7 records and reminds. It does not diagnose or treat. It is a diary, not a medical device, and does not replace the emergency plan from your doctor. In an emergency, call the emergency number."
                    )
                } header: {
                    AuraSectionHeader("Please Note")
                }
                Section {
                    Text(
                        "Free software under the GNU General Public License, version 3 or later, with an exception for the App Store. Made by Grey Matter AS."
                    )
                    if let url = URL(string: "https://github.com/Grey-Matter-AS/AuraTrack7-iOS") {
                        Link(destination: url) {
                            AuraRowLabel(
                                title: "Source Code",
                                systemImage: "chevron.left.forwardslash.chevron.right")
                        }
                    }
                    if let url = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html") {
                        Link(destination: url) {
                            AuraRowLabel(title: "The Licence", systemImage: "doc.text")
                        }
                    }
                } header: {
                    AuraSectionHeader("Licence and Source")
                }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// What's New on Home, once per version (F-906), then in Help.
    struct AuraWhatsNewCard: View {
        let model: AuraAppModel

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("New in Version \(AuraVersion.current)").font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Text(AuraVersion.whatsNew)
                    .fixedSize(horizontal: false, vertical: true)
                Button("OK") {
                    model.set("whatsNewSeen", .string(AuraVersion.current))
                }
                .buttonStyle(.bordered)
                .foregroundStyle(.primary)
                .controlSize(.large)
                .accessibilityIdentifier("aura.home.whatsNewOK")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
    }

    /// The backup reminder on Home when due (F-906): Back Up Now, Remind Me in 3 Days, Turn Off.
    /// The automatic backup did not work after its last success (N15): never silent.
    struct AuraAutoBackupFailedCard: View {
        let model: AuraAppModel
        @State private var working = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    Text("The automatic backup could not be made.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.headline)
                Text("Check that the backup folder is still there, then try again.")
                Button("Try Again") {
                    Task {
                        working = true
                        await model.runAutoBackup()
                        working = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(working)
                .accessibilityIdentifier("aura.home.autoBackupRetry")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("aura.home.autoBackupFailed")
        }
    }

    struct AuraBackupReminderCard: View {
        let model: AuraAppModel
        let state: BackupReminder.State
        @State private var makingBackup = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    if let days = state.days {
                        Text("The last backup was \(days) days ago.")
                    } else {
                        Text("You have not made a backup yet.")
                    }
                } icon: {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                }
                .font(.headline)
                ViewThatFits {
                    HStack { buttons }
                    VStack(alignment: .leading) { buttons }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(isPresented: $makingBackup) {
                NavigationStack { AuraBackupView(model: model) }
            }
        }

        @ViewBuilder private var buttons: some View {
            Button("Back Up Now") { makingBackup = true }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("aura.home.backupNow")
            Button("Remind Me in 3 Days") { Task { await model.snoozeBackupReminder() } }
                .buttonStyle(.bordered)
                .foregroundStyle(.primary)
            Button("Turn Off") { model.set("backupReminderEnabled", .bool(false)) }
                .buttonStyle(.bordered)
                .foregroundStyle(.primary)
        }
    }
#endif

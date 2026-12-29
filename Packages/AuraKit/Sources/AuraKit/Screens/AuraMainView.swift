// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// The app's main places (F-409): Home, History, Medications (shown once medicines are on or
    /// there are any, N11) and More. On iPad the tab bar can become a sidebar. The editor opens
    /// over whichever tab is showing; a recording brings Home to the front and covers it.
    public struct AuraMainView: View {
        public enum TabId: Hashable, Sendable {
            case home, history, medications, more
        }

        @Environment(\.scenePhase) private var scenePhase
        @Bindable var model: AuraAppModel

        public init(model: AuraAppModel) { self.model = model }

        /// The theme setting; System follows the device (N12 decision 3).
        private var colorScheme: ColorScheme? {
            switch model.settings.string("theme") {
            case "light": .light
            case "dark": .dark
            default: nil
            }
        }

        public var body: some View {
            TabView(selection: $model.tab) {
                Tab("Home", systemImage: "house", value: TabId.home) {
                    AuraHomeView(model: model)
                }
                .accessibilityIdentifier("aura.tab.home")
                Tab("History", systemImage: "chart.bar.xaxis", value: TabId.history) {
                    AuraHistoryView(model: model)
                }
                .accessibilityIdentifier("aura.tab.history")
                if model.medicationsInUse {
                    Tab("Medications", systemImage: "pills", value: TabId.medications) {
                        AuraMedicationsView(model: model)
                    }
                    .accessibilityIdentifier("aura.tab.medications")
                }
                Tab("More", systemImage: "ellipsis.circle", value: TabId.more) {
                    AuraMoreView(model: model)
                }
                .accessibilityIdentifier("aura.tab.more")
            }
            .tabViewStyle(.sidebarAdaptable)
            .preferredColorScheme(colorScheme)
            .sheet(item: $model.editing) { editor in
                AuraSeizureEditorView(
                    model: editor, onFinished: { Task { await model.refresh() } })
            }
            // The set-up wizard (12.9): on first launch, or again from Settings.
            .fullScreenCover(
                isPresented: Binding(
                    get: { model.setUp != nil }, set: { if !$0 { model.setUp = nil } })
            ) {
                AuraSetUpWizard(model: model, mode: model.setUp ?? .first) {
                    model.setUp = nil
                }
            }
            // A recording, also one started from the Lock Screen, shows over Home: it closes the
            // wizard (what was saved stays).
            .onChange(of: model.controller?.session != nil, initial: true) { _, recording in
                if recording {
                    model.setUp = nil
                    model.tab = .home
                }
            }
            .task { await model.load() }
            // Back in the app: take in anything started from the Lock Screen meanwhile.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task {
                        await model.load()
                        // An automatic backup that is due runs now too, not only at night (N15).
                        if !model.isRecording { await model.runAutoBackupIfDue() }
                    }
                }
                if phase == .background {
                    AuraAutoBackupTask.schedule(model: model)
                    AuraSyncTask.schedule()
                }
            }
            // The last-entry widget opens History; a backup file opened from Files, Mail or
            // AirDrop opens the restore screen (N15).
            .onOpenURL { url in
                if url.scheme == "auratrack7" && url.host == "history" { model.tab = .history }
                model.open(url)
            }
            .sheet(item: $model.openedBackup) { opened in
                NavigationStack { AuraRestoreView(model: model, file: opened.url) }
            }
            // The Medications tab goes when the last medicine does (deleted as a mistake).
            .onChange(of: model.medicationsInUse) { _, inUse in
                if !inUse && model.tab == .medications { model.tab = .home }
            }
        }
    }

    /// More (N12): People, Settings, Wellbeing and the EEG diary while they are on, Reports and
    /// the questions for the doctor (N14), Help and About. Before the first medicine there is no
    /// Medications tab, so the way in is here (F-409).
    struct AuraMoreView: View {
        let model: AuraAppModel

        var body: some View {
            NavigationStack {
                List {
                    Section {
                        link("People", "person.2", "aura.more.people") {
                            AuraPeopleView(model: model)
                        }
                        link("Settings", "gearshape", "aura.more.settings") {
                            AuraSettingsView(model: model)
                        }
                    }
                    Section {
                        if !model.medicationsInUse {
                            link("Medications", "pills", "aura.more.medications") {
                                AuraMedicationsView(model: model, ownStack: false)
                            }
                        }
                        if model.wellbeingOn {
                            link("Wellbeing", "heart.text.square", "aura.more.wellbeing") {
                                AuraWellbeingView(model: model)
                            }
                        }
                        if model.eegOn {
                            link("EEG Diary", "waveform.path.ecg", "aura.more.eeg") {
                                AuraEegDiaryView(model: model)
                            }
                        }
                    }
                    Section {
                        link("Reports", "doc.richtext", "aura.more.reports") {
                            AuraReportsView(model: model)
                        }
                        link(
                            "Questions for the Doctor", "questionmark.bubble", "aura.more.questions"
                        ) {
                            AuraDoctorQuestionsView(model: model)
                        }
                    }
                    Section {
                        link("Help", "questionmark.circle", "aura.more.help") {
                            AuraHelpView()
                        }
                        link("About", "info.circle", "aura.more.about") { AuraAboutView() }
                    }
                }
                .navigationTitle("More")
            }
        }

        private func link<Destination: View>(
            _ title: LocalizedStringKey, _ image: String, _ id: String,
            @ViewBuilder destination: @escaping () -> Destination
        ) -> some View {
            NavigationLink(destination: destination) {
                AuraRowLabel(title: title, systemImage: image)
            }
            .accessibilityIdentifier(id)
        }
    }
#endif

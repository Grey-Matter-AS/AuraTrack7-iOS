// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// The app's main places (F-409): Home, History, Medications (shown once medicines are on or
    /// there are any, N11) and More. On iPad the tab bar can become a sidebar, and at regular
    /// width More's pages are places of their own in it (N19); at compact width (iPhone, a narrow
    /// window) they stay inside More. The editor opens over whichever tab is showing; a recording
    /// brings Home to the front and covers it.
    public struct AuraMainView: View {
        public enum TabId: Hashable, Sendable {
            case home, history, medications, more
            // More's pages as places of their own at regular width (N19).
            case people, settings, wellbeing, eeg, reports, questions, help, about

            /// A page of More: at compact width it is reached through More.
            var isMorePage: Bool {
                switch self {
                case .home, .history, .medications, .more: false
                default: true
                }
            }
        }

        @Environment(\.scenePhase) private var scenePhase
        @Environment(\.horizontalSizeClass) private var sizeClass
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
                        AuraSplitOrStack {
                            AuraMedicationsView(model: model, ownStack: false)
                        } placeholder: {
                            AuraChooseHint(title: "Choose a Medication", systemImage: "pills")
                        }
                    }
                    .accessibilityIdentifier("aura.tab.medications")
                }
                if AuraDevice.isPad && sizeClass == .regular {
                    morePages
                } else {
                    Tab("More", systemImage: "ellipsis.circle", value: TabId.more) {
                        AuraMoreView(model: model)
                    }
                    .accessibilityIdentifier("aura.tab.more")
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            // Moving between widths (rotation, Split View, Stage Manager) keeps the place when it
            // exists at the new width: a page of More becomes More, and More becomes People.
            .onChange(of: sizeClass, initial: true) { _, size in
                if AuraDevice.isPad, size == .regular, model.tab == .more { model.tab = .people }
                if !AuraDevice.isPad || size != .regular, model.tab.isMorePage { model.tab = .more }
            }
            .preferredColorScheme(colorScheme)
            .sheet(
                item: Binding(
                    get: { model.editorShowsBeside ? nil : model.editing },
                    set: { model.editing = $0 })
            ) { editor in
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
                .auraReadableWidth()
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

    extension AuraMainView {
        /// More's pages at regular width (N19), grouped as in More. Lists with something to open
        /// show it beside them; Help and About are single pages.
        @TabContentBuilder<TabId> fileprivate var morePages: some TabContent<TabId> {
            TabSection("More") {
                Tab("People", systemImage: "person.2", value: TabId.people) {
                    // People's rows open sheets, so there is nothing to show beside them.
                    NavigationStack { AuraPeopleView(model: model).auraReadableWidth() }
                }
                .accessibilityIdentifier("aura.tab.people")
                Tab("Settings", systemImage: "gearshape", value: TabId.settings) {
                    AuraSplitOrStack {
                        AuraSettingsView(model: model)
                    } placeholder: {
                        AuraChooseHint(title: "Choose a Setting", systemImage: "gearshape")
                    }
                }
                .accessibilityIdentifier("aura.tab.settings")
                if !model.medicationsInUse {
                    Tab("Medications", systemImage: "pills", value: TabId.medications) {
                        AuraSplitOrStack {
                            AuraMedicationsView(model: model, ownStack: false)
                        } placeholder: {
                            AuraChooseHint(title: "Choose a Medication", systemImage: "pills")
                        }
                    }
                    .accessibilityIdentifier("aura.tab.medications")
                }
                if model.wellbeingOn {
                    Tab("Wellbeing", systemImage: "heart.text.square", value: TabId.wellbeing) {
                        AuraSplitOrStack {
                            AuraWellbeingView(model: model)
                        } placeholder: {
                            AuraChooseHint(
                                title: "Choose a Check-In", systemImage: "heart.text.square")
                        }
                    }
                    .accessibilityIdentifier("aura.tab.wellbeing")
                }
                if model.eegOn {
                    Tab("EEG Diary", systemImage: "waveform.path.ecg", value: TabId.eeg) {
                        AuraSplitOrStack {
                            AuraEegDiaryView(model: model)
                        } placeholder: {
                            AuraChooseHint(
                                title: "Choose a Session", systemImage: "waveform.path.ecg")
                        }
                    }
                    .accessibilityIdentifier("aura.tab.eeg")
                }
                Tab("Reports", systemImage: "doc.richtext", value: TabId.reports) {
                    // A single form (the report opens in a sheet), kept at a readable width.
                    NavigationStack { AuraReportsView(model: model).auraReadableWidth() }
                }
                .accessibilityIdentifier("aura.tab.reports")
                Tab(
                    "Questions for the Doctor", systemImage: "questionmark.bubble",
                    value: TabId.questions
                ) {
                    NavigationStack { AuraDoctorQuestionsView(model: model) }
                }
                .accessibilityIdentifier("aura.tab.questions")
                Tab("Help", systemImage: "questionmark.circle", value: TabId.help) {
                    NavigationStack { AuraHelpView().auraReadableWidth() }
                }
                .accessibilityIdentifier("aura.tab.help")
                Tab("About", systemImage: "info.circle", value: TabId.about) {
                    NavigationStack { AuraAboutView().auraReadableWidth() }
                }
                .accessibilityIdentifier("aura.tab.about")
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

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// The app's main places (F-409): Home, History, Medications (shown once medicines are on or
    /// there are any, N11) and More. On iPad the tab bar can become a sidebar, and at regular
    /// width More's pages are places of their own in it (N19); at compact width (iPhone, a narrow
    /// window) they stay inside More. The editor opens over whichever tab is showing; a recording
    /// brings Home to the front and covers it.
    public struct AuraMainView: View {
        public enum TabId: String, Hashable, Sendable {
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
        /// This window's own place (N19 S4): every window has one, the model is shared.
        @State private var window: AuraWindowState
        /// The tab and History view, kept with the window when the system closes and restores it.
        @SceneStorage("aura.window.tab") private var storedTab = ""
        @SceneStorage("aura.window.historyView") private var storedHistoryView = ""

        public init(model: AuraAppModel) {
            self.model = model
            _window = State(
                initialValue: AuraWindowState(
                    tab: model.previewTab, historyView: model.previewHistoryView))
        }

        /// The theme setting; System follows the device (N12 decision 3).
        private var colorScheme: ColorScheme? {
            switch model.settings.string("theme") {
            case "light": .light
            case "dark": .dark
            default: nil
            }
        }

        public var body: some View {
            TabView(selection: $window.tab) {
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
            .onChange(of: sizeClass, initial: true) { _, _ in fitTab() }
            .preferredColorScheme(colorScheme)
            .sheet(
                item: Binding(
                    get: { window.editorShowsBeside ? nil : window.editing },
                    set: { window.editing = $0 })
            ) { editor in
                AuraSeizureEditorView(
                    model: editor, onFinished: { Task { await model.refresh() } })
            }
            // The set-up wizard (12.9): on first launch, or again from Settings.
            .fullScreenCover(
                isPresented: Binding(
                    get: { window.setUp != nil }, set: { if !$0 { window.setUp = nil } })
            ) {
                AuraSetUpWizard(model: model, mode: window.setUp ?? .first) {
                    window.setUp = nil
                }
                .auraReadableWidth()
            }
            // The model knows which windows have the wizard open: first launch asks only once.
            .onChange(of: window.setUp != nil, initial: true) { _, open in
                if open {
                    model.setUpWindows.insert(window.id)
                } else {
                    model.setUpWindows.remove(window.id)
                }
            }
            .onDisappear { model.setUpWindows.remove(window.id) }
            // A recording, also one started from the Lock Screen, shows over Home: it closes the
            // wizard (what was saved stays).
            .onChange(of: model.controller?.session != nil, initial: true) { _, recording in
                if recording {
                    window.setUp = nil
                    window.tab = .home
                }
            }
            // What the shared model asks of one window: the first window to see it takes it.
            .onChange(of: model.windowRequests, initial: true) { _, requests in
                guard !requests.isEmpty else { return }
                model.windowRequests = []
                for request in requests { window.take(request, model: model) }
            }
            // Another person: History starts again at page 1, in every window.
            .onChange(of: model.patientId) { _, _ in window.historyPage = 1 }
            // The window's place, kept with it by the system.
            .onAppear(perform: restorePlace)
            .onChange(of: window.tab) { _, tab in
                storedTab = tab.rawValue
                // ⌘4 (More) at regular width, or Medications before the first medicine at
                // compact width: the nearest place that exists.
                fitTab()
            }
            .onChange(of: window.historyView) { _, view in storedHistoryView = view.rawValue }
            .environment(window)
            .focusedSceneValue(window)
            .focusedSceneValue(model)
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
                if url.scheme == "auratrack7" && url.host == "history" { window.tab = .history }
                model.open(url)
                // The restore screen opens in the window the file came to, not in every window.
                if let opened = model.openedBackup {
                    model.openedBackup = nil
                    window.openedBackup = opened
                }
            }
            .sheet(item: $window.openedBackup) { opened in
                NavigationStack { AuraRestoreView(model: model, file: opened.url) }
            }
            .onChange(of: model.isReady) { fitTab() }
            // A place asked for by name (⌘4 is More) becomes the one this width has.
            .onChange(of: window.tab) { fitTab() }
            // The Medications tab goes when the last medicine does (deleted as a mistake).
            .onChange(of: model.medicationsInUse) { _, inUse in
                if !inUse && window.tab == .medications { window.tab = .home }
            }
        }
    }

    extension AuraMainView {
        /// A window the system restores comes back on its tab and History view; a preview's own
        /// place wins.
        private func restorePlace() {
            guard model.usesDevicePreferences else { return }
            if let tab = TabId(rawValue: storedTab), !model.isRecording { window.tab = tab }
            if let view = AuraHistoryView.Mode(rawValue: storedHistoryView) {
                window.historyView = view
            }
            fitTab()
        }

        /// Moving between widths (rotation, Split View, Stage Manager) keeps the place when it
        /// exists at the new width: a page of More becomes More, and More becomes People.
        private func fitTab() {
            let wide = AuraDevice.isPad && sizeClass == .regular
            if wide, window.tab == .more { window.tab = .people }
            if !wide, window.tab.isMorePage { window.tab = .more }
            // Only once loaded: before that, no medicine is known yet (found in N19b).
            if !wide, window.tab == .medications, model.isReady, !model.medicationsInUse {
                window.tab = .more
            }
        }

        /// More's pages at regular width (N19), grouped as in More. Lists with something to open
        /// show it beside them; Help and About are single pages.
        @TabContentBuilder<TabId> fileprivate var morePages: some TabContent<TabId> {
            TabSection("More") {
                Tab("Care Circle", systemImage: "person.2", value: TabId.people) {
                    NavigationStack {
                        if let careCircle = model.careCircle {
                            AuraCareCircleView(model: model, careCircle: careCircle)
                                .auraReadableWidth()
                        }
                    }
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
                        if let careCircle = model.careCircle {
                            link("Care Circle", "person.2", "aura.more.people") {
                                AuraCareCircleView(model: model, careCircle: careCircle)
                            }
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

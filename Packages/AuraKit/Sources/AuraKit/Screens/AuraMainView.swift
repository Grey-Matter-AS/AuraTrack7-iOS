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
            .sheet(item: $model.editing) { editor in
                AuraSeizureEditorView(
                    model: editor, onFinished: { Task { await model.refresh() } })
            }
            // A recording, also one started from the Lock Screen, shows over Home.
            .onChange(of: model.controller?.session != nil, initial: true) { _, recording in
                if recording { model.tab = .home }
            }
            .task { await model.load() }
            // Back in the app: take in anything started from the Lock Screen meanwhile.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await model.load() } }
            }
            // The last-entry widget opens History.
            .onOpenURL { url in
                if url.scheme == "auratrack7" && url.host == "history" { model.tab = .history }
            }
            // The Medications tab goes when the last medicine does (deleted as a mistake).
            .onChange(of: model.medicationsInUse) { _, inUse in
                if !inUse && model.tab == .medications { model.tab = .home }
            }
        }
    }

    /// More: Set-up for now; Settings, Patients and Help come in N12. Before the first medicine
    /// there is no Medications tab, so the way in is here (F-409).
    struct AuraMoreView: View {
        let model: AuraAppModel

        var body: some View {
            NavigationStack {
                List {
                    NavigationLink {
                        AuraSetUpView(model: model)
                    } label: {
                        Label("Set-Up", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("aura.more.setup")
                    if !model.medicationsInUse {
                        NavigationLink {
                            AuraMedicationsView(model: model, ownStack: false)
                        } label: {
                            Label("Medications", systemImage: "pills")
                        }
                        .accessibilityIdentifier("aura.more.medications")
                    }
                }
                .navigationTitle("More")
            }
        }
    }
#endif

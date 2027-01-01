// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import SwiftUI

    /// The menu bar and keyboard shortcuts on iPad, and on iPhone with a keyboard (N19 S4,
    /// X-203). Every item is also a button on screen: the menu bar is often hidden.
    ///
    /// Only Start Timer has a shortcut (⌘⇧S) among the recording's items: Stop and the phases
    /// have none, so a stray key can never end a recording.
    public struct AuraCommands: Commands {
        /// The one model every window shares: the recording is the same in all of them.
        private let appModel: AuraAppModel
        /// The model of the window in front: the app's own, or an audit screen's fake one.
        @FocusedValue(AuraAppModel.self) private var focusedModel: AuraAppModel?
        /// The window in front: its tab, History and sheets.
        @FocusedValue(AuraWindowState.self) private var window: AuraWindowState?
        @Environment(\.openWindow) private var openWindow
        @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows

        public init(model: AuraAppModel) { appModel = model }

        private var model: AuraAppModel { focusedModel ?? appModel }

        public var body: some Commands {
            SidebarCommands()
            CommandGroup(replacing: .newItem) {
                Button("Log a Past Seizure") {
                    if let window { window.logPastSeizure(model: model) }
                }
                .keyboardShortcut("n")
                .disabled(window == nil || model.isRecording)
                Button("Add Between-Seizure Note") {
                    if let window { window.addBetweenNote(model: model) }
                }
                .disabled(window == nil || model.isRecording)
                if supportsMultipleWindows {
                    Divider()
                    Button("New Window") { openWindow(id: AuraCommands.windowId) }
                        .keyboardShortcut("n", modifiers: [.command, .option])
                }
            }
            CommandGroup(before: .sidebar) {
                place("Home", .home, key: "1")
                place("History", .history, key: "2")
                place("Medications", .medications, key: "3")
                place("More", .more, key: "4")
                Divider()
            }
            CommandMenu("History") {
                Button("Filter") { window?.showFilters() }
                    .keyboardShortcut("f")
                    .disabled(window == nil || model.isRecording)
                Button("Previous Seizure") {
                    if let window { window.step(-1, in: model) }
                }
                .keyboardShortcut(.upArrow)
                .disabled(!canStep(-1))
                Button("Next Seizure") {
                    if let window { window.step(1, in: model) }
                }
                .keyboardShortcut(.downArrow)
                .disabled(!canStep(1))
            }
            CommandMenu("Recording") {
                Button("Start Timer") { model.start() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(model.isRecording || model.patientId.isEmpty)
                Divider()
                // No shortcuts below: ending a phase is always a deliberate choice.
                if simple {
                    Button("Stop") {
                        model.controller?.send(.endSeizure(late: false))
                        model.controller?.send(.backToNormal(late: false))
                    }
                    .disabled(!model.isRecording)
                } else {
                    Button("End Aura") { model.controller?.send(.endAura(late: false)) }
                        .disabled(stage != .aura)
                    Button("End Seizure") { model.controller?.send(.endSeizure(late: false)) }
                        .disabled(stage != .aura && stage != .seizure)
                    Button("Back to Usual Self") {
                        model.controller?.send(.backToNormal(late: false))
                    }
                    .disabled(stage != .recovery)
                }
            }
        }

        /// The identifier of the app's window group, for New Window.
        public static let windowId = "main"

        /// The running recording's phase, or `nil` when none runs.
        private var stage: RecordingView.Stage? {
            model.isRecording ? model.controller?.view?.stage : nil
        }

        /// Simple (one Stop) or Advanced, as on the recording screen.
        private var simple: Bool {
            guard let session = model.controller?.session else {
                return model.recordingMode == .simple
            }
            return model.simpleRecording(for: session.patientId)
        }

        private func canStep(_ delta: Int) -> Bool {
            guard let window, !model.isRecording else { return false }
            return window.canStep(delta, in: model)
        }

        /// A place in the window in front (⌘1–⌘4). Not during a recording: it covers the window.
        private func place(
            _ title: LocalizedStringKey, _ tab: AuraMainView.TabId, key: KeyEquivalent
        ) -> some View {
            Button(title) { window?.tab = tab }
                .keyboardShortcut(key)
                .disabled(window == nil || model.isRecording)
        }
    }
#endif

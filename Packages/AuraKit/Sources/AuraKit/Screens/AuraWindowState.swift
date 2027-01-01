// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import Observation
    import SwiftUI

    /// What one window shows (N19 S4, X-202): its tab, History's view, filters, page and chosen
    /// seizure, the open editor, the set-up wizard and Home's sheets. Every window of the app
    /// shares one `AuraAppModel` (the records, the settings and the one recording); each has one
    /// of these, so two windows can show different places. The menu bar reaches the window in
    /// front through it (`focusedSceneValue`).
    @MainActor @Observable
    public final class AuraWindowState {
        /// Tells this window's set-up wizard apart from another window's.
        let id = UUID()

        public var tab: AuraMainView.TabId
        /// What History shows, kept while the window is open (F-401: the filters stay when
        /// coming back).
        public var historyView: AuraHistoryView.Mode
        public var historyFilters = History.Filters()
        public var historyPage = 1
        /// The seizure chosen in History's list, and the column shown at compact width.
        var historySelected: String?
        var historyColumn = NavigationSplitViewColumn.sidebar
        /// A seizure chosen while the editor beside the list has unsaved changes (N19).
        var pendingOpen: String?
        /// Filter (⌘F): History scrolls to its filters when this changes.
        var filterRequests = 0

        /// The set-up wizard while it is open (12.9): on first launch, or again from Settings.
        var setUp: AuraSetUpMode?
        /// The editor open over the window (N8): one at a time, from any tab.
        var editing: AuraEditorModel?
        /// History is on screen with room beside its list (N19): the editor opens there, not in
        /// a sheet. When History goes or the window narrows, an open editor moves to a sheet,
        /// with its changes.
        var editorBesideHistory = false
        /// Whether the open editor shows in History's right-hand column now.
        var editorShowsBeside: Bool { editorBesideHistory && tab == .history && editing != nil }

        /// A backup file opened from Files, Mail or AirDrop, for this window's restore screen.
        var openedBackup: AuraOpenedFile?

        /// Home's sheets, also opened from the menu bar (⌘N and File).
        var showLogPast = false
        var showBetweenNote = false

        public init(
            tab: AuraMainView.TabId = .home, historyView: AuraHistoryView.Mode = .list
        ) {
            self.tab = tab
            self.historyView = historyView
        }

        func openEditor(_ id: String, in model: AuraAppModel) async {
            editing = await model.editor(for: id)
        }

        /// Opens a seizure from History's list. With the editor open beside it on another
        /// seizure, its unsaved changes are asked about first; nothing is lost without a choice.
        func open(_ id: String) {
            if editorShowsBeside, let editor = editing, editor.original.id != id {
                if editor.isDirty {
                    pendingOpen = id
                    return
                }
                editing = nil
            }
            show(id)
        }

        func show(_ id: String) {
            historySelected = id
            historyColumn = .detail
        }

        /// The seizures History's list shows now (its filters applied), newest first.
        func listed(in model: AuraAppModel) -> [History.Entry] {
            History.filter(model.historyEntries, historyFilters, zone: .current)
        }

        /// Previous (`-1`) or Next (`+1`) seizure in History's list, from the menu bar. With none
        /// chosen, the first. The page follows, so the chosen row is on screen.
        func step(_ delta: Int, in model: AuraAppModel) {
            let entries = listed(in: model)
            guard !entries.isEmpty else { return }
            let index: Int
            if let current = historySelected,
                let at = entries.firstIndex(where: { $0.id == current })
            {
                index = min(max(at + delta, 0), entries.count - 1)
            } else {
                index = 0
            }
            let size = max(model.pageSize, 1)
            historyPage = index / size + 1
            tab = .history
            open(entries[index].id)
        }

        /// Whether Previous or Next can move.
        func canStep(_ delta: Int, in model: AuraAppModel) -> Bool {
            let entries = listed(in: model)
            guard let current = historySelected,
                let at = entries.firstIndex(where: { $0.id == current })
            else { return !entries.isEmpty }
            return entries.indices.contains(at + delta)
        }

        /// Filter (⌘F): History's list, scrolled to its filters.
        func showFilters() {
            tab = .history
            historyView = .list
            historyColumn = .sidebar
            filterRequests += 1
        }

        /// Log a Past Seizure (⌘N) and Add Between-Seizure Note, from the menu bar: on Home,
        /// where their buttons are. Never over a recording or the wizard.
        func logPastSeizure(model: AuraAppModel) {
            guard !model.isRecording, setUp == nil else { return }
            tab = .home
            showLogPast = true
        }

        func addBetweenNote(model: AuraAppModel) {
            guard !model.isRecording, setUp == nil else { return }
            tab = .home
            showBetweenNote = true
        }

        /// Takes what the shared model asks of one window (the first-launch wizard, a tab from a
        /// notification, an editor for the audit).
        func take(_ request: AuraWindowRequest, model: AuraAppModel) {
            switch request {
            case .setUp(let mode):
                guard !model.isRecording, setUp == nil else { return }
                setUp = mode
            case .tab(let place):
                tab = place
            case .edit(let id):
                Task { await openEditor(id, in: model) }
            }
        }
    }

    /// Something the shared model asks of one window, taken by the first window that sees it.
    enum AuraWindowRequest: Equatable, Sendable {
        case setUp(AuraSetUpMode)
        case tab(AuraMainView.TabId)
        case edit(String)
    }
#endif

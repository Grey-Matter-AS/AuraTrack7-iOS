// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// History (F-401, F-402, F-315): the list with its filters, the trend chart and the timeline.
    /// On iPad and in wide windows the chosen seizure opens beside the list (X-201).
    public struct AuraHistoryView: View {
        public enum Mode: String, CaseIterable, Sendable {
            case list, trend, timeline, bodyMap
        }

        @Bindable var model: AuraAppModel
        @State private var selected: String?
        @State private var column = NavigationSplitViewColumn.sidebar
        // On iPad, also in portrait, the list stays beside the seizure (X-201).
        @State private var columns = NavigationSplitViewVisibility.all
        @State private var deleting: String?
        /// A seizure chosen while the editor beside the list has unsaved changes (N19).
        @State private var pendingOpen: String?
        @Environment(\.horizontalSizeClass) private var sizeClass

        public var body: some View {
            NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $column) {
                List {
                    Section {
                        // From two people on, whose history this is (F-111).
                        if model.showsPeople {
                            AuraPersonBadge(person: model.patient)
                                .font(.headline)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("aura.history.person")
                        }
                        // Segmented while the four fit; at large text sizes a menu.
                        ViewThatFits(in: .horizontal) {
                            viewPicker.pickerStyle(.segmented).fixedSize()
                            viewPicker.pickerStyle(.menu)
                        }
                        .accessibilityIdentifier("aura.history.view")
                    }
                    if model.seizuresNotShown > 0 {
                        Section {
                            Label(
                                "\(model.seizuresNotShown) seizures from a newer version of the app are not shown here. They are kept and included in backups.",
                                systemImage: "tray.full")
                        }
                    }
                    switch model.historyView {
                    case .list: AuraHistoryList(model: model, open: open, deleting: $deleting)
                    case .trend: AuraTrendChart(model: model)
                    case .timeline: AuraHistoryTimeline(model: model, open: open)
                    case .bodyMap: AuraHistoryBodyMap(model: model)
                    }
                }
                // Not the sidebar style: its vibrant text is too faint to read well.
                .listStyle(.insetGrouped)
                .navigationTitle("History")
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 440)
                .auraDeleteConfirmation(model: model, id: $deleting) { gone in
                    if selected == gone { selected = nil }
                }
            } detail: {
                if model.editorShowsBeside, let editor = model.editing {
                    // iPad (N19): the editor beside the list, not a sheet over it. It has its own
                    // navigation stack, with Cancel and Save.
                    AuraSeizureEditorView(
                        model: editor, onFinished: { Task { await model.refresh() } },
                        close: { model.editing = nil }
                    )
                    .auraReadableWidth()
                    .id(editor.id)
                } else {
                    NavigationStack {
                        if let selected {
                            AuraSeizureDetailView(
                                model: model, seizureId: selected,
                                onEdit: { id in Task { await model.openEditor(id) } },
                                onDeleted: {
                                    self.selected = nil
                                    column = .sidebar
                                }
                            )
                            .id(selected)
                        } else {
                            ContentUnavailableView {
                                Label("Choose a Seizure", systemImage: "list.bullet.rectangle")
                            } description: {
                                // The system's grey is too faint to read well.
                                Text("Its details show here.").foregroundStyle(Color.primary)
                            }
                        }
                    }
                    .auraReadableWidth()
                }
            }
            .navigationSplitViewStyle(.balanced)
            .onChange(of: sizeClass, initial: true) { _, size in
                model.editorBesideHistory = AuraDevice.isPad && size == .regular
            }
            // The seizure being edited is the one chosen in the list.
            .onChange(of: model.editing?.original.id, initial: true) { _, id in
                if model.editorShowsBeside, let id {
                    selected = id
                    column = .detail
                }
            }
            .confirmationDialog(
                "Leave without saving?",
                isPresented: Binding(
                    get: { pendingOpen != nil }, set: { if !$0 { pendingOpen = nil } }),
                titleVisibility: .visible
            ) {
                Button("Leave", role: .destructive) {
                    model.editing = nil
                    if let pendingOpen { show(pendingOpen) }
                }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text("Your changes in this editor will be lost.")
            }
        }

        private var viewPicker: some View {
            Picker("View", selection: $model.historyView) {
                Text("List").tag(Mode.list)
                Text("Trend").tag(Mode.trend)
                Text("Timeline").tag(Mode.timeline)
                Text("Body Map").tag(Mode.bodyMap)
            }
        }

        /// Opens a seizure from the list. With the editor open beside it on another seizure, its
        /// unsaved changes are asked about first; nothing is lost without a choice.
        private func open(_ id: String) {
            if model.editorShowsBeside, let editor = model.editing, editor.original.id != id {
                if editor.isDirty {
                    pendingOpen = id
                    return
                }
                model.editing = nil
            }
            show(id)
        }

        private func show(_ id: String) {
            selected = id
            column = .detail
        }
    }

    /// The list (F-401): filters kept while the app runs, pages, swipe to edit or delete.
    struct AuraHistoryList: View {
        @Bindable var model: AuraAppModel
        let open: (String) -> Void
        @Binding var deleting: String?

        var body: some View {
            let filtered = History.filter(
                model.historyEntries, model.historyFilters, zone: .current)
            let page = History.page(
                count: filtered.count, page: model.historyPage, size: model.pageSize)
            let flags = History.dangerFlags(model.historyEntries, plan: model.plan)
            filters
            Section {
                Text(countText(filtered.count))
                    .accessibilityIdentifier("aura.history.count")
                ForEach(filtered[page.range]) { entry in
                    if let seizure = model.seizures[entry.id] {
                        Button {
                            open(entry.id)
                        } label: {
                            AuraSeizureListRow(
                                model: model, seizure: seizure, flags: flags[entry.id])
                        }
                        .tint(.primary)
                        .accessibilityHint(Text("Opens the seizure."))
                        .accessibilityIdentifier("aura.history.seizure.\(entry.id)")
                        .swipeActions(edge: .trailing) {
                            if seizure.status != "in_progress" {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    deleting = entry.id
                                }
                                Button("Edit", systemImage: "square.and.pencil") {
                                    Task { await model.openEditor(entry.id) }
                                }
                                .tint(.blue)
                            }
                        }
                    }
                }
            }
            if page.pages > 1 {
                Section {
                    HStack {
                        Button("Previous", systemImage: "chevron.left") {
                            model.historyPage = page.page - 1
                        }
                        .labelStyle(.iconOnly)
                        .disabled(page.page <= 1)
                        .accessibilityIdentifier("aura.history.previous")
                        Spacer()
                        Text("Page \(page.page) of \(page.pages)")
                        Spacer()
                        Button("Next", systemImage: "chevron.right") {
                            model.historyPage = page.page + 1
                        }
                        .labelStyle(.iconOnly)
                        .disabled(page.page >= page.pages)
                        .accessibilityIdentifier("aura.history.next")
                    }
                    .buttonStyle(.borderless)
                    .frame(minHeight: AuraMetrics.minimumTarget)
                }
            }
        }

        private func countText(_ count: Int) -> LocalizedStringKey {
            if model.historyEntries.isEmpty { return "No seizures recorded yet." }
            if count == 0 { return "No seizures match these filters." }
            return "\(count) seizures"
        }

        @ViewBuilder private var filters: some View {
            Section {
                // A list of its own: room for many kinds, and a full-height row.
                NavigationLink {
                    AuraKindChooser(model: model, choice: kindBinding)
                } label: {
                    HStack {
                        Text("Seizure Type")
                        Spacer(minLength: 8)
                        Text(verbatim: kindName(model.historyFilters.kind))
                            .multilineTextAlignment(.trailing)
                    }
                }
                .accessibilityIdentifier("aura.history.kind")
                dayFilter("From", \.from, id: "aura.history.from")
                dayFilter("To", \.to, id: "aura.history.to")
                Toggle("Needs Details", isOn: filterBinding(\.needsDetails))
                    .accessibilityIdentifier("aura.history.needsDetails")
                if model.historyFilters.isActive {
                    Button("Clear Filters") {
                        model.historyFilters = History.Filters()
                        model.historyPage = 1
                    }
                    .accessibilityIdentifier("aura.history.clear")
                }
            } header: {
                AuraSectionHeader("Filters")
            }
        }

        private var kindBinding: Binding<History.KindFilter> { filterBinding(\.kind) }

        private func kindName(_ filter: History.KindFilter) -> String {
            switch filter {
            case .all: String(localized: "All Types")
            case .notClassified: String(localized: "Type Not Set")
            case .kind(let key):
                model.kinds.first { $0.key == key }?.name ?? String(localized: "All Types")
            }
        }

        /// Changing a filter goes back to page 1.
        private func filterBinding<Value>(_ path: WritableKeyPath<History.Filters, Value>)
            -> Binding<Value>
        {
            Binding(
                get: { model.historyFilters[keyPath: path] },
                set: {
                    model.historyFilters[keyPath: path] = $0
                    model.historyPage = 1
                })
        }

        /// A From or To limit as a date-and-time picker, shown directly. Empty in the filters means
        /// no limit: the picker then shows the first seizure's start (From) or now (To), and
        /// leaving it there keeps the limit off, so only a real limit makes the filters active.
        @ViewBuilder
        private func dayFilter(
            _ title: LocalizedStringKey, _ path: WritableKeyPath<History.Filters, String>,
            id: String
        ) -> some View {
            let limit = filterBinding(path)
            let isFrom = path == \History.Filters.from
            DatePicker(
                title,
                selection: Binding(
                    get: {
                        Self.date(limit.wrappedValue)
                            ?? auraDate(
                                isFrom ? firstStartMs : Int64(Date.now.timeIntervalSince1970 * 1000)
                            )
                    },
                    set: {
                        let ms = Int64($0.timeIntervalSince1970 * 1000)
                        let open = History.moment(
                            isFrom ? firstStartMs : Int64(Date.now.timeIntervalSince1970 * 1000),
                            zone: .current)
                        let chosen = History.moment(ms, zone: .current)
                        limit.wrappedValue = chosen == open ? "" : chosen
                    })
            )
            .accessibilityIdentifier(id)
        }

        /// The first seizure's start, or now with none.
        private var firstStartMs: Int64 {
            model.historyEntries.map(\.startMs).min()
                ?? Int64(Date.now.timeIntervalSince1970 * 1000)
        }

        /// The picker's date for a stored limit: a moment, or a day at its first minute.
        private static func date(_ text: String) -> Date? {
            guard !text.isEmpty else { return nil }
            let parts = text.split(separator: "T", maxSplits: 1).map(String.init)
            let ms =
                parts.count == 2
                ? LocalDates.instant(day: parts[0], time: parts[1], zone: .current)
                : LocalDates.parseDate(text, zone: .current)
            return ms.map(auraDate)
        }
    }

    /// The kinds to filter by, one row each, the chosen one ticked.
    struct AuraKindChooser: View {
        let model: AuraAppModel
        @Binding var choice: History.KindFilter
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            List {
                row("All Types", .all)
                row("Type Not Set", .notClassified)
                ForEach(model.kinds, id: \.key) { kind in
                    row(LocalizedStringKey(kind.name), .kind(kind.key), verbatim: kind.name)
                }
            }
            .navigationTitle("Seizure Type")
            .navigationBarTitleDisplayMode(.inline)
        }

        private func row(
            _ title: LocalizedStringKey, _ value: History.KindFilter, verbatim: String? = nil
        ) -> some View {
            Button {
                choice = value
                dismiss()
            } label: {
                HStack {
                    if let verbatim { Text(verbatim: verbatim) } else { Text(title) }
                    Spacer()
                    if choice == value {
                        Image(systemName: "checkmark").accessibilityHidden(true)
                    }
                }
            }
            .tint(.primary)
            .accessibilityAddTraits(choice == value ? .isSelected : [])
        }
    }
#endif

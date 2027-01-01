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
        /// The window's own choice, filters and editor (N19 S4).
        @Environment(AuraWindowState.self) private var window
        // On iPad, also in portrait, the list stays beside the seizure (X-201).
        @State private var columns = NavigationSplitViewVisibility.all
        @State private var deleting: String?
        @Environment(\.horizontalSizeClass) private var sizeClass

        public var body: some View {
            @Bindable var window = window
            NavigationSplitView(
                columnVisibility: $columns, preferredCompactColumn: $window.historyColumn
            ) {
                ScrollViewReader { proxy in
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
                        switch window.historyView {
                        case .list:
                            AuraHistoryList(
                                model: model, window: window, open: window.open, deleting: $deleting
                            )
                        case .trend: AuraTrendChart(model: model)
                        case .timeline: AuraHistoryTimeline(model: model, open: window.open)
                        case .bodyMap: AuraHistoryBodyMap(model: model, window: window)
                        }
                    }
                    // Not the sidebar style: its vibrant text is too faint to read well.
                    .listStyle(.insetGrouped)
                    // Filter (⌘F) from the menu bar: the filters come into view.
                    .onChange(of: window.filterRequests) { _, _ in
                        withAnimation { proxy.scrollTo(AuraHistoryList.filtersId, anchor: .top) }
                    }
                }
                .navigationTitle("History")
                .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 440)
                .auraDeleteConfirmation(model: model, id: $deleting) { gone in
                    if window.historySelected == gone { window.historySelected = nil }
                }
            } detail: {
                if window.editorShowsBeside, let editor = window.editing {
                    // iPad (N19): the editor beside the list, not a sheet over it. It has its own
                    // navigation stack, with Cancel and Save.
                    AuraSeizureEditorView(
                        model: editor, onFinished: { Task { await model.refresh() } },
                        close: { window.editing = nil }
                    )
                    .auraReadableWidth()
                    .id(editor.id)
                } else {
                    NavigationStack {
                        if let selected = window.historySelected {
                            AuraSeizureDetailView(
                                model: model, seizureId: selected,
                                onEdit: { id in Task { await window.openEditor(id, in: model) } },
                                onDeleted: {
                                    window.historySelected = nil
                                    window.historyColumn = .sidebar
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
                window.editorBesideHistory = AuraDevice.isPad && size == .regular
            }
            // The seizure being edited is the one chosen in the list.
            .onChange(of: window.editing?.original.id, initial: true) { _, id in
                if window.editorShowsBeside, let id { window.show(id) }
            }
            .confirmationDialog(
                "Leave without saving?",
                isPresented: Binding(
                    get: { window.pendingOpen != nil },
                    set: { if !$0 { window.pendingOpen = nil } }),
                titleVisibility: .visible
            ) {
                Button("Leave", role: .destructive) {
                    window.editing = nil
                    if let pending = window.pendingOpen { window.show(pending) }
                }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text("Your changes in this editor will be lost.")
            }
        }

        private var viewPicker: some View {
            @Bindable var window = window
            return Picker("View", selection: $window.historyView) {
                Text("List").tag(Mode.list)
                Text("Trend").tag(Mode.trend)
                Text("Timeline").tag(Mode.timeline)
                Text("Body Map").tag(Mode.bodyMap)
            }
        }
    }

    /// The list (F-401): filters kept while the app runs, pages, swipe to edit or delete.
    struct AuraHistoryList: View {
        @Bindable var model: AuraAppModel
        @Bindable var window: AuraWindowState
        let open: (String) -> Void
        /// Where Filter (⌘F) scrolls to.
        static let filtersId = "aura.history.filters"
        @Binding var deleting: String?

        var body: some View {
            let filtered = History.filter(
                model.historyEntries, window.historyFilters, zone: .current)
            let page = History.page(
                count: filtered.count, page: window.historyPage, size: model.pageSize)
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
                                    Task { await window.openEditor(entry.id, in: model) }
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
                            window.historyPage = page.page - 1
                        }
                        .labelStyle(.iconOnly)
                        .disabled(page.page <= 1)
                        .accessibilityIdentifier("aura.history.previous")
                        Spacer()
                        Text("Page \(page.page) of \(page.pages)")
                        Spacer()
                        Button("Next", systemImage: "chevron.right") {
                            window.historyPage = page.page + 1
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
                        Text(verbatim: kindName(window.historyFilters.kind))
                            .multilineTextAlignment(.trailing)
                    }
                }
                .accessibilityIdentifier("aura.history.kind")
                dayFilter("From", \.from, id: "aura.history.from")
                dayFilter("To", \.to, id: "aura.history.to")
                Toggle("Needs Details", isOn: filterBinding(\.needsDetails))
                    .accessibilityIdentifier("aura.history.needsDetails")
                if window.historyFilters.isActive {
                    Button("Clear Filters") {
                        window.historyFilters = History.Filters()
                        window.historyPage = 1
                    }
                    .accessibilityIdentifier("aura.history.clear")
                }
            } header: {
                AuraSectionHeader("Filters")
            }
            .id(Self.filtersId)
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
                get: { window.historyFilters[keyPath: path] },
                set: {
                    window.historyFilters[keyPath: path] = $0
                    window.historyPage = 1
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

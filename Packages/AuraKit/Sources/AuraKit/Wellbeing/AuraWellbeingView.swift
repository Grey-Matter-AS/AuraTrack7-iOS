// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// More → Wellbeing (F-551 to F-554, rebuilt in N12d): check in, the check-ins, the overview
    /// and the factors.
    struct AuraWellbeingView: View {
        let model: AuraAppModel
        @State private var checkingIn = false

        var body: some View {
            List {
                Section {
                    Button {
                        checkingIn = true
                    } label: {
                        AuraRowLabel(
                            title: model.todaysCheckIn == nil ? "Check In" : "Check In Again",
                            systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("aura.wellbeing.checkIn")
                    if let today = model.todaysCheckIn {
                        Text("Today: \(AuraLabels.text(today.moodCode))")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Section {
                    AuraSplitLink(id: "checkIns") {
                        AuraCheckInsView(model: model)
                    } label: {
                        AuraRowLabel(title: "Check-Ins", systemImage: "list.bullet")
                    }
                    .accessibilityIdentifier("aura.wellbeing.entries")
                    AuraSplitLink(id: "overview") {
                        AuraWellbeingOverviewView(model: model)
                    } label: {
                        AuraRowLabel(title: "Overview", systemImage: "chart.bar")
                    }
                    .accessibilityIdentifier("aura.wellbeing.overview")
                    AuraSplitLink(id: "factors") {
                        AuraFactorsView(model: model)
                    } label: {
                        AuraRowLabel(title: "Factors", systemImage: "slider.horizontal.3")
                    }
                    .accessibilityIdentifier("aura.wellbeing.factors")
                }
            }
            .navigationTitle("Wellbeing")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $checkingIn) {
                NavigationStack { AuraCheckInForm(model: model, entry: nil) }
            }
        }
    }

    /// The Home card while wellbeing is on (F-106).
    struct AuraWellbeingCard: View {
        let model: AuraAppModel
        @State private var checkingIn = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                if let today = model.todaysCheckIn {
                    Text("Today: \(AuraLabels.text(today.moodCode))")
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("No wellbeing check-in today.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(model.todaysCheckIn == nil ? "Check In" : "Check In Again") {
                    checkingIn = true
                }
                // Filled in the app's calm slate: the card's own action. Slate text on the grey
                // of a bordered button is under 4.5:1 in dark mode; white on slate passes.
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("aura.home.checkIn")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheet(isPresented: $checkingIn) {
                NavigationStack { AuraCheckInForm(model: model, entry: nil) }
            }
        }
    }

    /// Shared pieces of the scale and the feelings, for the check-in and the EEG diary (one
    /// vocabulary for the whole app).
    enum AuraFeelingText {
        /// The scale from Very Pleasant at the top to Very Unpleasant, as Health shows it.
        static func scaleTopDown(_ catalogue: Catalogue?) -> [String] {
            (catalogue?.moods ?? []).reversed()
        }

        static func feelings(_ codes: [String]) -> String {
            codes.map { AuraLabels.text($0) }.formatted(.list(type: .and))
        }
    }

    /// The seven steps, one row each; VoiceOver reads the step's name and whether it is chosen.
    struct AuraScaleSection: View {
        let model: AuraAppModel
        @Binding var selection: String?
        var header: LocalizedStringKey = "How Are You Feeling?"
        var footer: LocalizedStringKey?
        var identifier = "aura.checkIn.scale"

        var body: some View {
            Section {
                ForEach(AuraFeelingText.scaleTopDown(model.catalogue), id: \.self) { code in
                    Button {
                        selection = selection == code ? nil : code
                    } label: {
                        HStack {
                            Text(AuraLabels.text(code))
                            Spacer()
                            if selection == code {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.tint)
                                    .accessibilityHidden(true)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(selection == code ? .isSelected : [])
                    .accessibilityIdentifier("\(identifier).\(code)")
                }
            } header: {
                AuraSectionHeader(header)
            } footer: {
                if let footer { Text(footer).foregroundStyle(Color.primary) }
            }
        }
    }

    /// Feelings: any number of single words.
    struct AuraFeelingsSection: View {
        let model: AuraAppModel
        @Binding var chosen: Set<String>
        var identifier = "aura.checkIn.feeling"

        var body: some View {
            Section {
                ForEach(model.catalogue?.feelings ?? [], id: \.self) { code in
                    Button {
                        if chosen.contains(code) {
                            chosen.remove(code)
                        } else {
                            chosen.insert(code)
                        }
                    } label: {
                        HStack {
                            Text(AuraLabels.text(code))
                            Spacer()
                            Image(
                                systemName: chosen.contains(code)
                                    ? "checkmark.circle.fill" : "circle"
                            )
                            .foregroundStyle(
                                chosen.contains(code)
                                    ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)
                            )
                            .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(chosen.contains(code) ? .isSelected : [])
                    .accessibilityIdentifier("\(identifier).\(code)")
                }
            } header: {
                AuraSectionHeader("Feelings (Optional)")
            } footer: {
                Text("Choose any that apply, or none.").foregroundStyle(Color.primary)
            }
        }
    }

    /// A check-in (N12d): the scale, feelings, the factors in their groups, the time and notes.
    struct AuraCheckInForm: View {
        let model: AuraAppModel
        let entry: WellbeingEntry?
        @Environment(\.dismiss) private var dismiss
        @State private var mood: String?
        @State private var feelings: Set<String> = []
        @State private var answers: [String: Double] = [:]
        @State private var yes: Set<String> = []
        @State private var at = Date()
        @State private var notes = ""
        @State private var fromHealth: Set<String> = []
        @State private var failed = false

        /// The factors asked, grouped in catalogue order.
        private var groups: [(code: String, factors: [WellbeingFactor])] {
            let asked = model.askedFactors
            var order = model.catalogue?.wellbeingFactorGroups ?? []
            for factor in asked where !order.contains(factor.group) { order.append(factor.group) }
            let medication = "factor_group.medication"
            return order.compactMap { group in
                let list = asked.filter { $0.group == group }
                // With scheduled medications the Medication group shows the doses' answer.
                if group == medication && model.hasScheduledMedications { return (group, list) }
                return list.isEmpty ? nil : (group, list)
            }
        }

        private var day: String {
            LocalDates.dateKey(ms: Int64(at.timeIntervalSince1970 * 1000), zone: .current)
        }

        var body: some View {
            Form {
                AuraScaleSection(
                    model: model,
                    selection: Binding(
                        get: { mood },
                        set: {
                            mood = $0
                            fromHealth.remove(WellbeingEntry.healthMood)
                        }),
                    footer: fromHealth.contains(WellbeingEntry.healthMood)
                        ? "From Apple Health. Choose another to change it." : nil)
                AuraFeelingsSection(model: model, chosen: $feelings)
                ForEach(groups, id: \.code) { group in
                    if group.factors.isEmpty {
                        missedFromDoses
                    } else {
                        Section {
                            ForEach(group.factors, id: \.code) { factor in
                                factorRow(factor)
                            }
                        } header: {
                            AuraSectionHeader(verbatim: AuraLabels.text(group.code))
                        }
                    }
                }
                Section {
                    // The app's own Date and Time rows, as in Log Past Seizure: the system's compact
                    // pickers do not grow with the text size (accessibility audit).
                    AuraStartFields(start: $at, identifier: "aura.checkIn.at")
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle(entry == nil ? "Check In" : "Change the Check-In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(mood == nil || answers.values.contains { $0.isNaN })
                        .accessibilityIdentifier("aura.checkIn.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                // Once: onAppear runs again on coming back from a list the form opened, and
                // filling again would undo what was just chosen.
                guard !filled else { return }
                filled = true
                fill()
            }
            .task { await readHealth() }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        /// Missed Medication from the dose records: shown, never asked (rules.md#wellbeing 7).
        private var missedFromDoses: some View {
            Section {
                LabeledContent {
                    Text(model.missedDose(on: day) ? "Yes" : "No").foregroundStyle(.primary)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AuraLabels.text(WellbeingFactor.missedMedication))
                        Text("From your doses").font(.callout)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("aura.checkIn.missedFromDoses")
            } header: {
                AuraSectionHeader(verbatim: AuraLabels.text("factor_group.medication"))
            } footer: {
                Text(
                    "Filled in from doses marked as missed on this day. Change them in Dose History."
                )
                .foregroundStyle(Color.primary)
            }
        }

        @ViewBuilder
        private func factorRow(_ factor: WellbeingFactor) -> some View {
            let label = model.factorLabel(factor)
            switch factor.type {
            case "boolean":
                Toggle(
                    isOn: Binding(
                        get: { yes.contains(factor.code) },
                        set: {
                            if $0 { yes.insert(factor.code) } else { yes.remove(factor.code) }
                            fromHealth.remove(factor.code)
                        })
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: label)
                        if fromHealth.contains(factor.code) {
                            Text("From Apple Health").font(.callout)
                        }
                    }
                }
                .accessibilityIdentifier("aura.checkIn.factor.\(factor.code)")
            case "scale":
                AuraChoiceRow(
                    title: LocalizedStringKey(label),
                    selection: Binding(
                        get: { Int(answers[factor.code] ?? 0) },
                        set: { answers[factor.code] = Double($0) }),
                    options: Self.scale(factor.code)
                )
                .accessibilityIdentifier("aura.checkIn.factor.\(factor.code)")
            default:
                LabeledContent {
                    AuraNumberField(
                        title: LocalizedStringKey(factor.unit),
                        value: Binding(
                            get: { answers[factor.code] }, set: { answers[factor.code] = $0 }))
                } label: {
                    Text(verbatim: factor.unit.isEmpty ? label : "\(label) (\(factor.unit))")
                }
                .accessibilityIdentifier("aura.checkIn.factor.\(factor.code)")
            }
        }

        private static func scale(_ code: String) -> [(Int, String)] {
            if code == "factor.sleep_quality" {
                return [
                    (0, String(localized: "Not Noted")), (1, String(localized: "Poor")),
                    (2, String(localized: "Fair")), (3, String(localized: "Good")),
                ]
            }
            return [
                (0, String(localized: "None")), (1, String(localized: "A Little")),
                (2, String(localized: "Some")), (3, String(localized: "A Lot")),
            ]
        }

        @State private var filled = false

        private func fill() {
            guard let entry else { return }
            mood = entry.moodCode
            feelings = Set(entry.feelings)
            at = Date(timeIntervalSince1970: Double(entry.recordedAtMs) / 1000)
            notes = entry.notes
            fromHealth = Set(entry.fromHealth)
            for (code, value) in entry.factors {
                switch value {
                case .yes: yes.insert(code)
                case .number(let n): answers[code] = n
                }
            }
        }

        /// A new check-in of the person whose Health is on this iPhone: today's State of Mind and
        /// period, filled in where nothing was chosen yet (rules.md#wellbeing 8).
        private func readHealth() async {
            guard entry == nil, model.readsHealthForThisPerson, let catalogue = model.catalogue
            else { return }
            let today = await AuraHealthReader.today()
            if mood == nil, let valence = today.valence,
                let code = Wellbeing.scaleCode(valence: valence, catalogue: catalogue)
            {
                mood = code
                fromHealth.insert(WellbeingEntry.healthMood)
            }
            if model.tracksMenstrualCycle, today.periodToday,
                !yes.contains(WellbeingFactor.periodToday)
            {
                yes.insert(WellbeingFactor.periodToday)
                fromHealth.insert(WellbeingFactor.periodToday)
            }
        }

        private func save() async {
            guard let mood else { return }
            var factors: [String: FactorValue] = [:]
            for code in yes { factors[code] = .yes }
            for (code, value) in answers { factors[code] = .number(value) }
            // Answers to factors no longer asked stay on an edited check-in.
            let asked = Set(model.askedFactors.map(\.code))
            for (code, value) in entry?.factors ?? [:] where !asked.contains(code) {
                factors[code] = value
            }
            var saved =
                entry
                ?? WellbeingEntry(
                    patientId: model.patientId, recordedAtMs: 0, dayKey: "", moodCode: mood)
            saved.moodCode = mood
            saved.feelings = Array(feelings)
            saved.recordedAtMs = Int64(at.timeIntervalSince1970 * 1000)
            saved.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.factors = factors
            // What came from Health and was kept: only answers still given.
            saved.fromHealth = fromHealth.filter {
                $0 == WellbeingEntry.healthMood || factors[$0] != nil
            }.sorted()
            if await model.saveCheckIn(saved, keeping: Set(factors.keys).subtracting(asked)) {
                AccessibilityNotification.Announcement(String(localized: "Saved")).post()
                dismiss()
            } else {
                failed = true
            }
        }
    }

    /// The check-ins, newest first, From and To (F-552).
    struct AuraCheckInsView: View {
        let model: AuraAppModel
        @State private var from =
            Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        @State private var to = Date()
        @State private var editing: WellbeingEntry?
        @State private var deleting: WellbeingEntry?

        private var shown: [WellbeingEntry] {
            let start = LocalDates.dateKey(
                ms: Int64(from.timeIntervalSince1970 * 1000), zone: .current)
            let end = LocalDates.dateKey(ms: Int64(to.timeIntervalSince1970 * 1000), zone: .current)
            return model.wellbeingEntries.filter { $0.dayKey >= start && $0.dayKey <= end }
        }

        var body: some View {
            List {
                Section {
                    DatePicker("From", selection: $from, displayedComponents: .date)
                    DatePicker("To", selection: $to, displayedComponents: .date)
                }
                Section {
                    if shown.isEmpty {
                        Text("No check-ins yet.")
                    }
                    ForEach(shown) { entry in
                        Button {
                            editing = entry
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(AuraLabels.text(entry.moodCode)).font(.headline)
                                if !entry.feelings.isEmpty {
                                    Text(verbatim: AuraFeelingText.feelings(entry.feelings))
                                }
                                Text(AuraHomeView.when(entry.recordedAtMs)).font(.callout)
                                if !entry.notes.isEmpty {
                                    Text(verbatim: entry.notes).font(.callout)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .swipeActions {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                deleting = entry
                            }
                        }
                    }
                }
            }
            .navigationTitle("Check-Ins")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { entry in
                NavigationStack { AuraCheckInForm(model: model, entry: entry) }
            }
            .alert(
                "Delete this check-in?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                presenting: deleting
            ) { entry in
                Button("Delete", role: .destructive) {
                    Task { _ = await model.deleteCheckIn(entry.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("It will be removed from this device. This cannot be undone.")
            }
        }
    }

    /// The overview (F-553): days covered, the scale's spread, feelings by count, and each factor
    /// on seizure days and on other days. What came together, never what caused what.
    struct AuraWellbeingOverviewView: View {
        let model: AuraAppModel

        var body: some View {
            let entries = model.wellbeingEntries
            let days = Set(entries.map(\.dayKey)).count
            List {
                Section {
                    Text("Days with a check-in: \(days)")
                }
                if let catalogue = model.catalogue, !entries.isEmpty {
                    Section {
                        ForEach(
                            Wellbeing.scaleCounts(entries, catalogue: catalogue).reversed(),
                            id: \.code
                        ) { item in
                            LabeledContent(AuraLabels.text(item.code)) {
                                Text("\(item.count)").foregroundStyle(.primary)
                            }
                        }
                    } header: {
                        AuraSectionHeader("How They Felt")
                    }
                } else {
                    Section { Text("No check-ins yet.") }
                }
                let feelings = Wellbeing.feelingCounts(entries)
                if !feelings.isEmpty {
                    Section {
                        ForEach(feelings, id: \.code) { item in
                            LabeledContent(AuraLabels.text(item.code)) {
                                Text("\(item.count)").foregroundStyle(.primary)
                            }
                        }
                    } header: {
                        AuraSectionHeader("Feelings")
                    }
                }
                Section {
                    ForEach(
                        Wellbeing.factorStats(
                            defs: model.overviewFactors, entries: entries,
                            seizureStartsMs: model.seizureStartsMs, zone: .current,
                            missedDays: model.missedDoseDays),
                        id: \.code
                    ) { stat in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: label(stat.code)).font(.headline)
                            Text(
                                "Days with a seizure (\(stat.seizureDays.days)): \(describe(stat.seizureDays))"
                            )
                            Text(
                                "Other days (\(stat.otherDays.days)): \(describe(stat.otherDays))"
                            )
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    AuraSectionHeader("Alongside Seizures")
                } footer: {
                    Text(
                        "This shows what happened on the same days. It does not show what caused what."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Overview")
            .navigationBarTitleDisplayMode(.inline)
        }

        private func label(_ code: String) -> String {
            model.overviewFactors.first { $0.code == code }.map(model.factorLabel)
                ?? AuraLabels.text(code)
        }

        private func describe(_ group: Wellbeing.Group) -> String {
            if let average = group.average {
                return String(
                    localized:
                        "\(average.formatted(.number.precision(.fractionLength(0...1)))) on average"
                )
            }
            return String(localized: "present on \(group.present)")
        }
    }

    /// The factors asked (F-554, N12d D3): each catalogue factor on or off in its group, the
    /// menstrual cycle switch, the extras, and the person's own.
    struct AuraFactorsView: View {
        let model: AuraAppModel
        @State private var adding = false
        @State private var confirmReset = false

        private var chosen: Set<String> { Set(model.wellbeingFactors.map(\.code)) }

        var body: some View {
            List {
                ForEach(model.catalogue?.wellbeingFactorGroups ?? [], id: \.self) { group in
                    section(group)
                }
                Section {
                    Button {
                        adding = true
                    } label: {
                        AuraRowLabel(title: "Add a Factor", systemImage: "plus.circle")
                    }
                    .accessibilityIdentifier("aura.factors.add")
                    if !model.settings.wellbeingFactors.isEmpty {
                        Button {
                            confirmReset = true
                        } label: {
                            AuraRowLabel(
                                title: "Back to the Usual Factors",
                                systemImage: "arrow.uturn.backward")
                        }
                    }
                }
            }
            .navigationTitle("Factors")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $adding) {
                NavigationStack { AuraAddFactorView(model: model) }
            }
            .confirmationDialog(
                "Back to the usual factors?", isPresented: $confirmReset,
                titleVisibility: .visible
            ) {
                Button("Use the Usual Factors") { Task { _ = await model.setOwnFactors([]) } }
                Button("Cancel", role: .cancel) {}
            }
        }

        @ViewBuilder
        private func section(_ group: String) -> some View {
            let catalogueFactors = (model.catalogue?.wellbeingFactors ?? []).filter {
                $0.group == group
            }
            Section {
                if group == WellbeingFactor.menstrualGroup {
                    Toggle(
                        "Track Menstrual Cycle",
                        isOn: Binding(
                            get: { model.tracksMenstrualCycle },
                            set: { model.set("trackMenstrualCycle", .bool($0)) })
                    )
                    .accessibilityIdentifier("aura.factors.menstrual")
                } else {
                    ForEach(catalogueFactors, id: \.code) { factor in
                        Toggle(
                            isOn: Binding(
                                get: { chosen.contains(factor.code) },
                                set: { on in Task { await set(factor, on: on) } })
                        ) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: model.factorLabel(factor))
                                if factor.code == WellbeingFactor.missedMedication,
                                    model.hasScheduledMedications
                                {
                                    Text("Filled in from your doses.").font(.callout)
                                }
                            }
                        }
                        .accessibilityIdentifier("aura.factors.\(factor.code)")
                    }
                    if group == WellbeingFactor.ownGroup {
                        ForEach(model.wellbeingFactors.filter { $0.label != nil }, id: \.code) {
                            factor in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: model.factorLabel(factor))
                                Text(Self.kind(factor)).font(.callout)
                            }
                            .accessibilityElement(children: .combine)
                            .swipeActions {
                                Button("Remove", systemImage: "minus.circle", role: .destructive) {
                                    Task {
                                        _ = await model.setOwnFactors(
                                            model.wellbeingFactors.filter {
                                                $0.code != factor.code
                                            })
                                    }
                                }
                            }
                        }
                    }
                }
            } header: {
                AuraSectionHeader(verbatim: AuraLabels.text(group))
            } footer: {
                switch group {
                case WellbeingFactor.menstrualGroup:
                    Text(
                        "Adds questions about periods and premenstrual symptoms to each check-in, for this person only."
                    )
                    .foregroundStyle(Color.primary)
                case WellbeingFactor.ownGroup:
                    Text("These are off until you turn them on. You can also add your own.")
                        .foregroundStyle(Color.primary)
                default:
                    EmptyView()
                }
            }
        }

        /// Turns a catalogue factor on or off; the list is kept in catalogue order, own ones last.
        private func set(_ factor: WellbeingFactor, on: Bool) async {
            var codes = chosen
            if on { codes.insert(factor.code) } else { codes.remove(factor.code) }
            let catalogueList = (model.catalogue?.wellbeingFactors ?? []).filter {
                codes.contains($0.code)
            }
            let own = model.wellbeingFactors.filter { $0.label != nil }
            let usual = model.catalogue.map(Wellbeing.usualFactors) ?? []
            let list = catalogueList + own
            _ = await model.setOwnFactors(list == usual ? [] : list)
        }

        static func kind(_ factor: WellbeingFactor) -> String {
            switch factor.type {
            case "boolean": String(localized: "Yes or no")
            case "scale": String(localized: "A little to a lot")
            default:
                factor.unit.isEmpty
                    ? String(localized: "A number")
                    : String(localized: "A number, in \(factor.unit)")
            }
        }
    }

    /// Adds the Care Circle's own factor.
    struct AuraAddFactorView: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var name = ""
        @State private var type = "boolean"
        @State private var unit = ""
        @State private var failed = false

        var body: some View {
            Form {
                TextField("Name", text: $name)
                    .accessibilityIdentifier("aura.factor.name")
                AuraChoiceRow(
                    title: "Kind of Answer", selection: $type,
                    options: [
                        ("boolean", String(localized: "Yes or no")),
                        ("scale", String(localized: "A little to a lot")),
                        ("number", String(localized: "A number")),
                    ])
                if type == "number" {
                    TextField("Unit (such as h)", text: $unit)
                }
            }
            .navigationTitle("Add a Factor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await add() } }
                        .disabled(!(1...60).contains(trimmed.count) || unit.count > 20)
                        .accessibilityIdentifier("aura.factor.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

        private func add() async {
            guard let code = await model.addOwnFactorCode(trimmed) else {
                failed = true
                return
            }
            var list = model.wellbeingFactors.filter { $0.code != code }
            list.append(
                WellbeingFactor(
                    code: code, type: type, unit: type == "number" ? unit : "", label: trimmed))
            if await model.setOwnFactors(list) {
                dismiss()
            } else {
                failed = true
            }
        }
    }
#endif

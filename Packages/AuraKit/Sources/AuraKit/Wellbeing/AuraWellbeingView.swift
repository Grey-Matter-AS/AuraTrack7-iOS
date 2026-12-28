// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// More → Wellbeing (F-551 to F-554): check in, the check-ins, the overview and the factors.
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
                        Text("Wellbeing today: \(AuraLabels.text(today.moodCode))")
                    }
                }
                Section {
                    NavigationLink {
                        AuraCheckInsView(model: model)
                    } label: {
                        AuraRowLabel(title: "Check-Ins", systemImage: "list.bullet")
                    }
                    .accessibilityIdentifier("aura.wellbeing.entries")
                    NavigationLink {
                        AuraWellbeingOverviewView(model: model)
                    } label: {
                        AuraRowLabel(title: "Overview", systemImage: "chart.bar")
                    }
                    .accessibilityIdentifier("aura.wellbeing.overview")
                    NavigationLink {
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
                    Text("Wellbeing today: \(AuraLabels.text(today.moodCode))")
                } else {
                    Text("No wellbeing check-in today.")
                }
                Button(model.todaysCheckIn == nil ? "Check In" : "Check In Again") {
                    checkingIn = true
                }
                .buttonStyle(.bordered)
                .foregroundStyle(.primary)
                .controlSize(.large)
                .accessibilityIdentifier("aura.home.checkIn")
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            .sheet(isPresented: $checkingIn) {
                NavigationStack { AuraCheckInForm(model: model, entry: nil) }
            }
        }
    }

    /// A check-in: mood, how strong, the factors, the time and notes.
    struct AuraCheckInForm: View {
        let model: AuraAppModel
        let entry: WellbeingEntry?
        @Environment(\.dismiss) private var dismiss
        @State private var mood = "mood.calm"
        @State private var intensity = 1
        @State private var answers: [String: Double] = [:]
        @State private var yes: Set<String> = []
        @State private var at = Date()
        @State private var notes = ""
        @State private var failed = false

        var body: some View {
            Form {
                Section {
                    AuraChoiceRow(
                        title: "Mood", selection: $mood,
                        options: (model.catalogue?.moods ?? []).map { ($0, AuraLabels.text($0)) }
                    )
                    .accessibilityIdentifier("aura.checkIn.mood")
                    AuraChoiceRow(
                        title: "How Strong", selection: $intensity,
                        options: [
                            (1, String(localized: "Mild")), (2, String(localized: "Moderate")),
                            (3, String(localized: "Strong")),
                        ]
                    )
                    .accessibilityIdentifier("aura.checkIn.intensity")
                }
                Section {
                    ForEach(model.wellbeingFactors, id: \.code) { factor in
                        factorRow(factor)
                    }
                } header: {
                    AuraSectionHeader("Factors")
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
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(answers.values.contains { $0.isNaN })
                        .accessibilityIdentifier("aura.checkIn.save")
                }
            }
            .onAppear(perform: fill)
            .alert("It could not be saved. Nothing was changed.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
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
                        set: { if $0 { yes.insert(factor.code) } else { yes.remove(factor.code) } })
                ) { Text(verbatim: label) }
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

        private func fill() {
            guard let entry else { return }
            mood = entry.moodCode
            intensity = entry.intensity
            at = Date(timeIntervalSince1970: Double(entry.recordedAtMs) / 1000)
            notes = entry.notes
            for (code, value) in entry.factors {
                switch value {
                case .yes: yes.insert(code)
                case .number(let n): answers[code] = n
                }
            }
        }

        private func save() async {
            var factors: [String: FactorValue] = [:]
            for code in yes { factors[code] = .yes }
            for (code, value) in answers { factors[code] = .number(value) }
            // Answers to factors no longer asked stay on an edited check-in (D-18).
            let asked = Set(model.wellbeingFactors.map(\.code))
            for (code, value) in entry?.factors ?? [:] where !asked.contains(code) {
                factors[code] = value
            }
            var saved =
                entry
                ?? WellbeingEntry(
                    patientId: model.patientId, recordedAtMs: 0, dayKey: "", moodCode: mood,
                    intensity: intensity)
            saved.moodCode = mood
            saved.intensity = intensity
            saved.recordedAtMs = Int64(at.timeIntervalSince1970 * 1000)
            saved.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.factors = factors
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
                                Text(
                                    "\(AuraLabels.text(entry.moodCode)), \(Self.strength(entry.intensity))"
                                )
                                .font(.headline)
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
                Text("It is removed from this device and cannot be brought back.")
            }
        }

        static func strength(_ intensity: Int) -> String {
            switch intensity {
            case 3: String(localized: "strong")
            case 2: String(localized: "moderate")
            default: String(localized: "mild")
            }
        }
    }

    /// The overview (F-553): days covered, moods by count, and each factor on seizure days and on
    /// other days. What came together, never what caused what.
    struct AuraWellbeingOverviewView: View {
        let model: AuraAppModel

        var body: some View {
            let entries = model.wellbeingEntries
            let days = Set(entries.map(\.dayKey)).count
            List {
                Section {
                    Text("Days with a check-in: \(days)")
                }
                Section {
                    let counts = Wellbeing.moodCounts(entries)
                    if counts.isEmpty { Text("No check-ins yet.") }
                    ForEach(counts, id: \.code) { item in
                        LabeledContent(AuraLabels.text(item.code)) {
                            Text("\(item.count)").foregroundStyle(.primary)
                        }
                    }
                } header: {
                    AuraSectionHeader("Moods")
                }
                Section {
                    ForEach(
                        Wellbeing.factorStats(
                            defs: model.wellbeingFactors, entries: entries,
                            seizureStartsMs: model.seizureStartsMs, zone: .current),
                        id: \.code
                    ) { stat in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: label(stat.code)).font(.headline)
                            Text(
                                "Days with a seizure (\(stat.seizureDays.days)): \(describe(stat.seizureDays, stat))"
                            )
                            Text(
                                "Other days (\(stat.otherDays.days)): \(describe(stat.otherDays, stat))"
                            )
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    AuraSectionHeader("Alongside Seizures")
                } footer: {
                    Text(
                        "This shows what came on the same days. It does not show what caused what."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Overview")
            .navigationBarTitleDisplayMode(.inline)
        }

        private func label(_ code: String) -> String {
            model.wellbeingFactors.first { $0.code == code }.map(model.factorLabel)
                ?? AuraLabels.text(code)
        }

        private func describe(_ group: Wellbeing.Group, _ stat: Wellbeing.FactorStat) -> String {
            if let average = group.average {
                return String(
                    localized:
                        "\(average.formatted(.number.precision(.fractionLength(0...1)))) on average"
                )
            }
            return String(localized: "present on \(group.present)")
        }
    }

    /// The factors asked (F-554): remove, add your own, back to the usual ten.
    struct AuraFactorsView: View {
        let model: AuraAppModel
        @State private var adding = false
        @State private var confirmReset = false

        var body: some View {
            List {
                Section {
                    ForEach(model.wellbeingFactors, id: \.code) { factor in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: model.factorLabel(factor))
                            Text(Self.kind(factor)).font(.callout)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .onDelete { offsets in
                        var list = model.wellbeingFactors
                        list.remove(atOffsets: offsets)
                        Task { _ = await model.setOwnFactors(list) }
                    }
                } footer: {
                    Text(
                        "The factors asked at each check-in. Take away the ones you do not need, or add your own."
                    )
                    .foregroundStyle(Color.primary)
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
                                title: "Back to the Usual Ten", systemImage: "arrow.uturn.backward")
                        }
                    }
                }
            }
            .navigationTitle("Factors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }
            .sheet(isPresented: $adding) {
                NavigationStack { AuraAddFactorView(model: model) }
            }
            .confirmationDialog(
                "Back to the usual ten?", isPresented: $confirmReset, titleVisibility: .visible
            ) {
                Button("Use the Usual Ten") { Task { _ = await model.setOwnFactors([]) } }
                Button("Cancel", role: .cancel) {}
            }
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

    /// Adds the household's own factor.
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
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await add() } }
                        .disabled(!(1...60).contains(trimmed.count) || unit.count > 20)
                        .accessibilityIdentifier("aura.factor.save")
                }
            }
            .alert("It could not be saved. Nothing was changed.", isPresented: $failed) {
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

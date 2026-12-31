// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// The whole seizure top to bottom (F-302 to F-308, F-312): a section per phase with its times
    /// and details, the symptom cards with delay cards between them, and the saved sets.
    struct AuraTimelineTab: View {
        @Bindable var model: AuraEditorModel
        @Binding var adding: AuraPhase?
        @Binding var areaFor: DraftItem?
        @Binding var customGapFor: DraftItem?
        @State private var namingSet = false
        @State private var markingSpread = false
        @State private var spreadNote: String?

        private var startDate: Date {
            Date(timeIntervalSince1970: Double(model.draft.startMs) / 1000)
        }
        @State private var setName = ""

        var body: some View {
            if !model.sets.isEmpty {
                Section {
                    Menu("Fill the Timeline From a Saved Set") {
                        ForEach(model.sets) { set in
                            Button {
                                model.fill(from: set)
                            } label: {
                                Text(verbatim: set.name.isEmpty ? setTitle(set) : set.name)
                            }
                        }
                    }
                    .frame(minHeight: AuraMetrics.minimumTarget)
                    .accessibilityIdentifier("aura.editor.fillFromSet")
                }
            }
            ForEach(model.visiblePhases, id: \.self) { phase in
                if let shown = AuraPhase(rawValue: phase.rawValue) {
                    Section {
                        details(shown)
                        symptoms(shown)
                        Button {
                            adding = shown
                        } label: {
                            Label("Add Symptom", systemImage: "plus")
                                .foregroundStyle(.primary)
                                .frame(minHeight: AuraMetrics.minimumTarget)
                        }
                        .accessibilityIdentifier("aura.editor.add.\(shown.rawValue)")
                        .tint(.primary)
                    } header: {
                        AuraPhaseBadge(shown).textCase(nil)
                    }
                }
            }
            spreadSection
            let otherPhases = Set(model.draft.items.map(\.phase))
                .subtracting(SymptomPhase.allCases.map(\.rawValue)).sorted()
            ForEach(otherPhases, id: \.self) { phase in
                Section {
                    Text(
                        "These symptoms belong to a phase this version of the app does not know. They are kept."
                    )
                    ForEach(model.items(in: phase)) { item in
                        Text(AuraLabels.text(item.code, custom: model.ownSymptoms))
                    }
                } header: {
                    Text(verbatim: phase)
                }
            }
            if !model.draft.items.isEmpty {
                Section {
                    Button {
                        setName = ""
                        namingSet = true
                    } label: {
                        Label("Save These Symptoms as a Set", systemImage: "square.and.arrow.down")
                            .foregroundStyle(.primary)
                    }
                    .accessibilityIdentifier("aura.editor.saveSet")
                    .tint(.primary)
                }
                .alert("Name This Set", isPresented: $namingSet) {
                    TextField("Name (Optional)", text: $setName)
                    Button("Save") { Task { _ = await model.saveAsSet(name: setName) } }
                    Button("Cancel", role: .cancel) {}
                }
            }
        }

        // MARK: Where it started and how it spread (N8c.4)

        @ViewBuilder private var spreadSection: some View {
            let spread = model.draft.spread
            Section {
                ForEach(Array(spread.steps.enumerated()), id: \.offset) { index, step in
                    spreadRow(index: index, step: step)
                }
                if spread.toWholeBody {
                    Text("Then the Whole Body")
                        .accessibilityIdentifier("aura.editor.spread.wholeBody")
                }
                Button {
                    markingSpread = true
                } label: {
                    Label(
                        spread.isEmpty ? "Mark Where It Started" : "Change the Path",
                        systemImage: "figure.stand"
                    )
                    .foregroundStyle(.primary)
                    .frame(minHeight: AuraMetrics.minimumTarget)
                }
                .tint(.primary)
                .accessibilityIdentifier("aura.editor.spread.mark")
                if !spread.isEmpty, let name = model.chosenProfileName {
                    Button {
                        Task {
                            spreadNote =
                                await model.saveUsualSpread()
                                ? String(localized: "Saved as the usual path for \(name).")
                                : nil
                        }
                    } label: {
                        Text("Save as Usual Path for \(name)")
                            .foregroundStyle(.primary)
                            .frame(minHeight: AuraMetrics.minimumTarget)
                    }
                    .tint(.primary)
                    .accessibilityIdentifier("aura.editor.spread.saveUsual")
                }
                if let spreadNote { Text(spreadNote).font(.footnote) }
            } header: {
                Text("Where It Started and How It Spread")
            } footer: {
                Text("Optional. Each step can be linked to the symptom seen there.")
            }
            .sheet(isPresented: $markingSpread) {
                AuraSpreadPicker(
                    catalogue: model.catalogue, figure: model.figure, spread: spread,
                    onDone: { model.draft.spread = $0 })
            }
        }

        /// One step: its place, and a menu linking it to one of the seizure's symptoms.
        private func spreadRow(index: Int, step: SpreadStep) -> some View {
            let linked = step.signId.flatMap { id in model.draft.items.first { $0.id == id } }
            return HStack {
                Text(verbatim: "\(index + 1). \(step.place.label({ AuraLabels.text($0) }))")
                Spacer(minLength: 8)
                Menu {
                    Button("No Symptom") {
                        model.draft.spread = BodyMap.linking(
                            step: index, to: nil, in: model.draft.spread)
                    }
                    ForEach(SeizureEditing.inSeizureOrder(model.draft.items)) { item in
                        Button(AuraLabels.text(item.code, custom: model.ownSymptoms)) {
                            model.draft.spread = BodyMap.linking(
                                step: index, to: item.id, in: model.draft.spread)
                        }
                    }
                } label: {
                    Text(
                        linked.map { AuraLabels.text($0.code, custom: model.ownSymptoms) }
                            ?? String(localized: "Link a Symptom")
                    )
                    .lineLimit(2)
                    .frame(minHeight: AuraMetrics.minimumTarget)
                }
                .accessibilityIdentifier("aura.editor.spread.link.\(index)")
            }
        }

        private func setTitle(_ set: SymptomSet) -> String {
            set.items.prefix(3).map { AuraLabels.text($0.code, custom: model.ownSymptoms) }
                .joined(separator: ", ")
        }

        // MARK: Times and details of each phase

        @ViewBuilder private func details(_ phase: AuraPhase) -> some View {
            switch phase {
            case .prodrome:
                AuraDurationField(
                    title: "How Long Before the Start", seconds: prodromeSeconds,
                    maxSeconds: SeizureEditing.maxProdromeSec,
                    identifier: "aura.editor.prodrome")
                NavigationLink {
                    AuraTriggersView(model: model)
                } label: {
                    Text("Triggers")
                }
                .badge(model.draft.triggers.count)
                .accessibilityIdentifier("aura.editor.triggers")
            case .aura:
                AuraStartFields(
                    start: Binding(
                        get: { startDate },
                        set: {
                            model.setStart(Int64($0.timeIntervalSince1970.rounded(.down)) * 1000)
                        }),
                    source: model.draft.source(.start), identifier: "aura.editor.start")
                AuraDurationField(
                    title: "Aura", seconds: length(model.auraSec, model.setAura),
                    source: model.draft.auraEndMs == nil ? nil : model.draft.source(.auraEnd),
                    identifier: "aura.editor.auraLength")
            case .seizure:
                if model.draft.stoppedByTimer && model.draft.seizureEndMs == nil {
                    Text(
                        "The timer stopped automatically at 12 minutes. If you know when the seizure ended, enter its length."
                    )
                }
                AuraDurationField(
                    title: "Seizure After the Aura",
                    seconds: length(model.afterAuraSec, model.setAfterAura),
                    source: model.draft.seizureEndMs == nil ? nil : model.draft.source(.seizureEnd),
                    identifier: "aura.editor.seizureLength")
                AuraValueRow(
                    title: "Total From the Start",
                    value: DurationDigits.text(seconds: model.seizureSec ?? 0),
                    identifier: "aura.editor.seizureTotal")
            case .recovery:
                Toggle("Not Back to Usual Self Yet", isOn: $model.draft.notBackYet)
                    .accessibilityIdentifier("aura.editor.notBack")
                if !model.draft.notBackYet {
                    AuraDurationField(
                        title: "Recovery",
                        seconds: length(model.recoverySec, model.setRecovery),
                        source: model.draft.recoveryEndMs == nil
                            ? nil : model.draft.source(.recoveryEnd),
                        identifier: "aura.editor.recoveryLength")
                    if model.draft.seizureEndMs == nil {
                        Text(
                            "Recovery is counted from the end of the seizure, so enter that first."
                        )
                    }
                }
                NavigationLink {
                    AuraFindingsView(model: model)
                } label: {
                    Text("How the Person Was Afterwards")
                }
                .badge(model.draft.findings.count + model.draft.customFindings.count)
                .accessibilityIdentifier("aura.editor.findings")
            }
        }

        private var prodromeSeconds: Binding<Int> {
            Binding(
                get: { SeizureEditing.prodromeSeconds(model.draft) },
                set: { model.draft.prodromeSec = $0 > 0 ? Double($0) : nil })
        }

        private func length(_ seconds: Int?, _ set: @escaping @MainActor (Int) -> Void)
            -> Binding<Int>
        {
            Binding(get: { seconds ?? 0 }, set: { new in MainActor.assumeIsolated { set(new) } })
        }

        // MARK: Symptom cards

        @ViewBuilder private func symptoms(_ phase: AuraPhase) -> some View {
            let items = model.items(in: phase.rawValue)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if phase != .prodrome && item.id != model.firstSignId {
                    gapCard(item)
                }
                card(item, canUp: index > 0, canDown: index < items.count - 1)
            }
        }

        private func gapCard(_ item: DraftItem) -> some View {
            Menu {
                ForEach(SymptomGap.allCases.filter { $0 != .custom }, id: \.self) { gap in
                    Button(String(localized: Self.gapTitle(gap))) {
                        model.setGap(item.id, gap: gap)
                    }
                }
                Button("Other Time…") { customGapFor = item }
            } label: {
                HStack {
                    Image(systemName: "arrow.down").accessibilityHidden(true)
                    Text(gapText(item))
                    Spacer()
                }
                .frame(minHeight: AuraMetrics.minimumTarget)
                .foregroundStyle(.primary)
            }
            .accessibilityLabel(Text("Time Before This Symptom: \(gapText(item))"))
            .accessibilityIdentifier("aura.editor.gap.\(item.id)")
            .tint(.primary)
        }

        private func gapText(_ item: DraftItem) -> String {
            if let saved = item.saved, let text = AuraTimelineData.gapText(saved) { return text }
            if item.gap == .custom, let ms = item.customMs {
                return "~" + DurationDigits.text(seconds: Int(ms / 1000))
            }
            return String(localized: Self.gapTitle(item.gap))
        }

        static func gapTitle(_ gap: SymptomGap) -> String.LocalizationValue {
            switch gap {
            case .unknown: "Time Unknown"
            case .same: "Same Time"
            case .few: "A Few Seconds Later"
            case .s10: "About 10 Seconds Later"
            case .s30: "About 30 Seconds Later"
            case .m1: "About a Minute Later"
            case .custom: "Other Time"
            }
        }

        private func card(_ item: DraftItem, canUp: Bool, canDown: Bool) -> some View {
            let name = AuraLabels.text(item.code, custom: model.ownSymptoms)
            let first = item.id == model.firstSignId
            return HStack(alignment: .center, spacing: 8) {
                let place =
                    AuraLabels.places(item.places, direction: item.direction)
                    ?? (model.asksForPlace(item.code)
                        ? String(localized: "Where on the Body: Not Chosen") : nil)
                VStack(alignment: .leading, spacing: 2) {
                    Text(first ? "★ \(name)" : name).fixedSize(horizontal: false, vertical: true)
                    if let place { Text(place).font(.footnote) }
                    if first { Text("First Sign").font(.footnote) }
                }
                // One element for VoiceOver, read in a fixed order.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    Text(
                        [first ? String(localized: "First sign: \(name)") : name, place]
                            .compactMap { $0 }.joined(separator: ", ")))
                Spacer(minLength: 4)
                Button {
                    model.shift(item.id, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .disabled(!canUp)
                .accessibilityLabel(Text("Move Up"))
                Button {
                    model.shift(item.id, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .disabled(!canDown)
                .accessibilityLabel(Text("Move Down"))
                Menu {
                    if model.asksForPlace(item.code) {
                        Button("Place on the Body") { areaFor = item }
                    }
                    Menu("Move to Phase") {
                        ForEach(AuraPhase.allCases.filter { $0.rawValue != item.phase }) { phase in
                            Button {
                                model.move(item.id, to: phase)
                            } label: {
                                Text(phase.title)
                            }
                        }
                    }
                    Button("Remove", role: .destructive) { model.remove(item.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(
                            minWidth: AuraMetrics.minimumTarget,
                            minHeight: AuraMetrics.minimumTarget)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .accessibilityLabel(Text("More for \(name)"))
                .accessibilityIdentifier("aura.editor.more.\(item.id)")
            }
            .buttonStyle(.borderless)
            .controlSize(.large)
            .frame(minHeight: AuraMetrics.minimumTarget)
        }
    }

    /// Triggers (F-308), chosen from the catalogue.
    struct AuraTriggersView: View {
        @Bindable var model: AuraEditorModel

        var body: some View {
            List(model.catalogue.triggers, id: \.code) { trigger in
                let chosen = model.draft.triggers.contains(trigger.code)
                Button {
                    if chosen {
                        model.draft.triggers.removeAll { $0 == trigger.code }
                    } else {
                        model.draft.triggers.append(trigger.code)
                    }
                } label: {
                    HStack {
                        Text(AuraLabels.text(trigger.code)).foregroundStyle(.primary)
                        Spacer()
                        if chosen { Image(systemName: "checkmark").accessibilityHidden(true) }
                    }
                    .frame(minHeight: AuraMetrics.minimumTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
            .navigationTitle("Triggers")
        }
    }

    /// After-seizure findings (F-307) by group, and the person's own words.
    struct AuraFindingsView: View {
        @Bindable var model: AuraEditorModel
        @State private var ownText = ""

        var body: some View {
            List {
                ForEach(model.catalogue.findingGroups, id: \.code) { group in
                    Section(AuraLabels.text(group.code)) {
                        ForEach(
                            model.catalogue.findings.filter { $0.group == group.code }, id: \.code
                        ) {
                            finding in
                            row(finding.code)
                        }
                    }
                }
                Section("Something Else (in Your Own Words)") {
                    ForEach(Array(model.draft.customFindings.enumerated()), id: \.offset) {
                        index, text in
                        HStack {
                            Text(verbatim: text)
                            Spacer()
                            Button("Remove", role: .destructive) {
                                model.draft.customFindings.remove(at: index)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    TextField("In Your Own Words", text: $ownText)
                    Button("Add") {
                        let text = ownText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { return }
                        model.draft.customFindings.append(
                            String(text.prefix(FindingEntry.maxLabel)))
                        ownText = ""
                    }
                    .disabled(ownText.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("How the Person Was Afterwards")
        }

        private func row(_ code: String) -> some View {
            let chosen = model.draft.findings.contains(code)
            return Button {
                if chosen {
                    model.draft.findings.removeAll { $0 == code }
                } else {
                    model.draft.findings.append(code)
                }
            } label: {
                HStack {
                    Text(AuraLabels.text(code)).foregroundStyle(.primary)
                    Spacer()
                    if chosen { Image(systemName: "checkmark").accessibilityHidden(true) }
                }
                .frame(minHeight: AuraMetrics.minimumTarget)
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(chosen ? .isSelected : [])
            .accessibilityIdentifier("aura.finding.\(code)")
        }
    }
#endif

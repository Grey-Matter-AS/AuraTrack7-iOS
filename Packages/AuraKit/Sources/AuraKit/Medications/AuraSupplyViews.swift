// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// The medication's supply (N11b): days left, pieces left, running low, and the ways to set it
    /// up, add boxes, count again and fix an entry (docs/spec/rules.md#medication-supply).
    struct AuraSupplySection: View {
        let model: AuraAppModel
        let medication: Medication
        /// The form to open. The sheet is on the screen's list, not on this section: a sheet on a
        /// Section in a List goes to each row and does not open reliably.
        @Binding var form: AuraSupplyForm.Mode?

        var body: some View {
            Section {
                if let state = model.supplyState(medication) {
                    summary(state)
                    Button {
                        form = .box
                    } label: {
                        AuraRowLabel(title: "Add Boxes", systemImage: "plus.square.on.square")
                    }
                    .accessibilityIdentifier("aura.supply.addBox")
                    Button {
                        form = .count
                    } label: {
                        AuraRowLabel(title: "Count Again", systemImage: "number")
                    }
                    .accessibilityIdentifier("aura.supply.count")
                    NavigationLink {
                        AuraSupplyHistoryView(model: model, medication: medication)
                    } label: {
                        AuraRowLabel(title: "Supply History", systemImage: "list.bullet")
                    }
                    .accessibilityIdentifier("aura.supply.history")
                } else {
                    Button {
                        form = .start
                    } label: {
                        AuraRowLabel(title: "Set Up the Supply", systemImage: "shippingbox")
                    }
                    .accessibilityIdentifier("aura.supply.start")
                }
            } header: {
                AuraSectionHeader("Supply")
            } footer: {
                Text(
                    "Goes down with each dose marked as taken. Doses assumed taken are not counted. Count again whenever the number looks wrong."
                )
                .foregroundStyle(Color.primary)
            }
        }

        @ViewBuilder
        private func summary(_ state: SupplyRules.State) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                if state.needsCount {
                    Label("None Left by the Count", systemImage: "exclamationmark.circle")
                        .font(.headline)
                    Text("More doses were marked taken than were counted. Count again.")
                } else {
                    if let days = state.daysLeft {
                        Text(days == 1 ? "About 1 day left" : "About \(days) days left")
                            .font(.headline)
                    }
                    if let pieces = state.pieces, let piece = state.piece {
                        Text(
                            "About \(AuraSupplyText.pieces((pieces * 4).rounded(.down) / 4, piece: piece)) left"
                        )
                    }
                    if model.isLow(medication) {
                        AuraStatusPill("Running Low", tone: .indeterminate)
                    }
                }
                if let perDose = perDose(state) {
                    Text("One dose is \(perDose).")
                }
                if state.notCounted > 0 {
                    Text(
                        state.notCounted == 1
                            ? "1 entry could not be counted. It is kept in the supply history."
                            : "\(state.notCounted) entries could not be counted. They are kept in the supply history."
                    )
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("aura.supply.summary")
        }

        /// "½ tablet" for the medication's dose, while one strength is in use.
        private func perDose(_ state: SupplyRules.State) -> String? {
            guard let dose = medication.regimen.dose, let piece = state.piece,
                let pieces = SupplyRules.piecesPerDose(
                    dose: dose, unit: medication.regimen.unit, strength: state.strength,
                    strengthUnit: state.strengthUnit ?? "")
            else { return nil }
            return AuraSupplyText.pieces(pieces, piece: piece)
        }
    }

    /// Setting up the supply, adding boxes, counting again, or fixing an entry.
    struct AuraSupplyForm: View {
        enum Mode: Identifiable {
            case start, box, count
            case edit(MedicationSupply)

            var id: String {
                switch self {
                case .start: "start"
                case .box: "box"
                case .count: "count"
                case .edit(let entry): "edit." + entry.id
                }
            }
        }

        static let strengthUnits = ["mg", "g", "mcg", "IU", "ml"]

        let model: AuraAppModel
        let medication: Medication
        let mode: Mode
        @Environment(\.dismiss) private var dismiss
        @State private var piece = "tablet"
        @State private var strength: Double?
        @State private var strengthUnit = "mg"
        @State private var perBox: Double?
        @State private var unopened = 1
        @State private var opened = false
        @State private var leftInOpened: Double?
        @State private var countNow: Double?
        @State private var scanning = false
        @State private var scanned = false
        @State private var problem: String?
        @State private var loaded = false

        var body: some View {
            Form {
                contentsSection
                amountSection
                if canScan {
                    Section {
                        Button {
                            scanning = true
                        } label: {
                            AuraRowLabel(title: "Scan the Box", systemImage: "camera.viewfinder")
                        }
                        .accessibilityIdentifier("aura.supply.scan")
                    } footer: {
                        Text(
                            scanned
                                ? "Filled in from the box. Check every number before saving."
                                : "The camera reads the strength and the count on this device. You check them before saving."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
                if let problem { Section { Text(verbatim: problem).bold() } }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .accessibilityIdentifier("aura.supply.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .sheet(isPresented: $scanning) {
                NavigationStack { AuraBoxScanView(onRead: fill) }
            }
            .onAppear(perform: load)
        }

        private var title: LocalizedStringKey {
            switch mode {
            case .start: "Set Up the Supply"
            case .box: "Add Boxes"
            case .count: "Count Again"
            case .edit: "Change Entry"
            }
        }

        private var canScan: Bool {
            switch mode {
            case .start, .box: true
            default: false
            }
        }

        /// A liquid dosed in ml is counted in ml and needs no strength.
        private var needsStrength: Bool { !(piece == "ml" && medication.regimen.unit == "ml") }

        private var contentsSection: some View {
            Section {
                // Choice rows and number rows as in the medication form: full-height rows that
                // stack at the largest text sizes.
                AuraChoiceRow(
                    title: "Counted In", selection: $piece,
                    options: AuraSupplyText.pieces.map { ($0, AuraSupplyText.pieceName($0)) }
                )
                .accessibilityIdentifier("aura.supply.piece")
                if needsStrength {
                    numberRow(
                        piece == "ml" ? "Strength per ml" : "Strength of One", value: $strength,
                        id: "aura.supply.strength")
                    AuraChoiceRow(
                        title: "Strength Unit", selection: $strengthUnit,
                        // A unit kept from an entry is listed even if this list lacks it.
                        options: (Self.strengthUnits
                            + (Self.strengthUnits.contains(strengthUnit) ? [] : [strengthUnit]))
                            .map { ($0, $0) }
                    )
                    .accessibilityIdentifier("aura.supply.strengthUnit")
                }
            } header: {
                AuraSectionHeader("What Is in the Box")
            } footer: {
                if let perDose {
                    Text("One dose of \(doseText) is \(perDose).").foregroundStyle(Color.primary)
                } else {
                    Text("As printed on the box, for example 250 mg.").foregroundStyle(
                        Color.primary)
                }
            }
        }

        @ViewBuilder private var amountSection: some View {
            switch mode {
            case .start, .box:
                Section {
                    numberRow(fullBoxTitle, value: $perBox, id: "aura.supply.perBox")
                    Stepper("Unopened Boxes: \(unopened)", value: $unopened, in: 0...50)
                        .accessibilityIdentifier("aura.supply.unopened")
                    Toggle("And an Opened Box", isOn: $opened)
                        .accessibilityIdentifier("aura.supply.opened")
                    if opened {
                        numberRow("Left in It", value: $leftInOpened, id: "aura.supply.left")
                    }
                } header: {
                    AuraSectionHeader("How Many")
                } footer: {
                    if let total = total, total > 0 {
                        Text("Adds \(AuraSupplyText.pieces(total, piece: piece)).")
                            .foregroundStyle(Color.primary)
                    } else {
                        Text("For a box already started, turn on And an Opened Box.")
                            .foregroundStyle(Color.primary)
                    }
                }
            case .count, .edit:
                Section {
                    numberRow(
                        isCount ? "How Many Are There Now" : "How Many", value: $countNow,
                        id: "aura.supply.countNow")
                } footer: {
                    if isCount {
                        Text(
                            "The supply starts again from this number. Doses marked taken from now on count down."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
        }

        private var isCount: Bool {
            switch mode {
            case .count: true
            case .edit(let entry): entry.kind == "count"
            default: false
            }
        }

        private var fullBoxTitle: LocalizedStringKey {
            piece == "ml" ? "ml in a Full Bottle" : "In a Full Box"
        }

        private func numberRow(_ title: LocalizedStringKey, value: Binding<Double?>, id: String)
            -> some View
        {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                AuraNumberField(title: "0", value: value)
                    .frame(minWidth: 60)
                    .accessibilityIdentifier(id)
            }
        }

        private var doseText: String {
            AuraMedText.number(medication.regimen.dose ?? 0) + " " + medication.regimen.unit
        }

        private var perDose: String? {
            guard needsStrength, let dose = medication.regimen.dose,
                let pieces = SupplyRules.piecesPerDose(
                    dose: dose, unit: medication.regimen.unit, strength: strength,
                    strengthUnit: strengthUnit)
            else { return nil }
            return AuraSupplyText.pieces(pieces, piece: piece)
        }

        private var total: Double? {
            let boxes = Double(unopened) * (perBox ?? 0)
            return boxes + (opened ? (leftInOpened ?? 0) : 0)
        }

        // MARK: Steps

        private func load() {
            guard !loaded else { return }
            loaded = true
            if case .edit(let entry) = mode {
                piece = entry.piece
                strength = entry.strength
                strengthUnit = entry.strengthUnit.isEmpty ? "mg" : entry.strengthUnit
                countNow = entry.count
                return
            }
            if let last = model.lastSupplyShape(medication) {
                piece = last.piece
                strength = last.strength
                strengthUnit = last.strengthUnit.isEmpty ? "mg" : last.strengthUnit
                if case .box = mode, last.kind == "box" { perBox = last.count }
            } else {
                if medication.regimen.form == "form.capsule" { piece = "capsule" }
                if medication.regimen.form == "form.liquid" { piece = "ml" }
                if Self.strengthUnits.contains(medication.regimen.unit) {
                    strengthUnit = medication.regimen.unit
                }
            }
        }

        private func fill(_ result: BoxScan.Result) {
            if let value = result.strength { strength = value }
            if let unit = result.strengthUnit { strengthUnit = unit }
            if result.perMl || result.piece == "ml" {
                piece = "ml"
            } else if let p = result.piece {
                piece = p
            }
            if let count = result.count { perBox = count }
            scanned = true
        }

        private func entry(kind: String, count: Double) -> MedicationSupply {
            MedicationSupply(
                medicationId: medication.id, kind: kind, atMs: model.currentMs, count: count,
                strength: needsStrength ? strength : nil,
                strengthUnit: needsStrength ? strengthUnit : "", piece: piece)
        }

        private func save() async {
            problem = nil
            // Written so that a number that could not be read (NaN) is refused too.
            if needsStrength && !((strength ?? 0) > 0) {
                problem = String(localized: "Enter the strength printed on the box.")
                return
            }
            var entries: [MedicationSupply] = []
            switch mode {
            case .start, .box:
                if unopened > 0 {
                    guard let perBox, perBox > 0 else {
                        problem = String(localized: "Enter how many are in a full box.")
                        return
                    }
                    entries += Array(repeating: entry(kind: "box", count: perBox), count: unopened)
                }
                if opened {
                    guard let left = leftInOpened, left >= 0 else {
                        problem = String(localized: "Enter how many are left in the opened box.")
                        return
                    }
                    entries.append(entry(kind: "box", count: left))
                }
                guard !entries.isEmpty else {
                    problem = String(localized: "Add at least one box.")
                    return
                }
            case .count:
                guard let countNow, countNow >= 0 else {
                    problem = String(localized: "Enter how many there are now.")
                    return
                }
                entries.append(entry(kind: "count", count: countNow))
            case .edit(var original):
                guard let countNow, countNow >= 0 else {
                    problem = String(localized: "Enter how many.")
                    return
                }
                original.count = countNow
                original.piece = piece
                original.strength = needsStrength ? strength : nil
                original.strengthUnit = needsStrength ? strengthUnit : ""
                if await model.editSupply(original) {
                    dismiss()
                } else {
                    problem = String(localized: "The entry could not be saved.")
                }
                return
            }
            if await model.addSupply(entries) {
                dismiss()
            } else {
                problem = String(localized: "The supply could not be saved.")
            }
        }
    }

    /// Every supply entry, newest first; tap to change one, swipe to delete one made by mistake.
    struct AuraSupplyHistoryView: View {
        let model: AuraAppModel
        let medication: Medication
        @State private var editing: AuraSupplyForm.Mode?
        @State private var deleting: MedicationSupply?

        var body: some View {
            List {
                ForEach(model.supplyEntries(of: medication.id).reversed()) { entry in
                    Button {
                        editing = .edit(entry)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kindTitle(entry)).font(.headline)
                            Text(verbatim: details(entry))
                            Text(
                                Date(timeIntervalSince1970: Double(entry.atMs) / 1000),
                                format: .dateTime.day().month().year().hour().minute())
                        }
                        .foregroundStyle(Color.primary)
                        .accessibilityElement(children: .combine)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { deleting = entry }
                    }
                }
            }
            .navigationTitle("Supply History")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { mode in
                NavigationStack {
                    AuraSupplyForm(model: model, medication: medication, mode: mode)
                }
            }
            .confirmationDialog(
                "Delete This Entry?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete Entry", role: .destructive) {
                    if let id = deleting?.id { Task { _ = await model.deleteSupply(id) } }
                }
            } message: {
                Text("Only for an entry made by mistake. The supply is then recalculated.")
            }
        }

        private func kindTitle(_ entry: MedicationSupply) -> LocalizedStringKey {
            switch entry.kind {
            case "box": "Box Added"
            case "count": "Counted"
            default: "Entry This Version Cannot Count"
            }
        }

        private func details(_ entry: MedicationSupply) -> String {
            let amount = AuraSupplyText.pieces(entry.count, piece: entry.piece)
            guard let strength = entry.strength else { return amount }
            return amount + " · " + AuraMedText.number(strength) + " " + entry.strengthUnit
        }
    }
#endif

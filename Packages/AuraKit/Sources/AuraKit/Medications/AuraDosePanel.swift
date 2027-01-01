// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// Words and lists the medicine screens share.
    enum AuraMedText {
        /// The common anti-seizure and rescue medicines by their international names (not
        /// translated), as suggestions; anything else can be typed.
        static let ingredients = [
            "Acetazolamide", "Brivaracetam", "Cannabidiol", "Carbamazepine", "Cenobamate",
            "Clobazam", "Clonazepam", "Diazepam", "Eslicarbazepine", "Ethosuximide",
            "Fenfluramine", "Gabapentin", "Lacosamide", "Lamotrigine", "Levetiracetam",
            "Lorazepam", "Midazolam", "Oxcarbazepine", "Perampanel", "Phenobarbital", "Phenytoin",
            "Pregabalin", "Primidone", "Rufinamide", "Stiripentol", "Tiagabine", "Topiramate",
            "Valproate", "Vigabatrin", "Zonisamide",
        ]
        static let units = ["mg", "mcg", "g", "ml", "IU"]
        /// Catalogue codes; the label comes from the shared labels.
        static let forms = [
            "form.tablet", "form.capsule", "form.liquid", "form.granules", "form.buccal",
            "form.nasal", "form.rectal", "form.injection", "form.patch", "form.other",
        ]
        static let frequencies = ["OD", "BD", "TDS", "QDS", "PRN"]

        static func frequencyName(_ code: String) -> String {
            switch code {
            case "OD": String(localized: "Once a Day")
            case "BD": String(localized: "Twice a Day")
            case "TDS": String(localized: "Three Times a Day")
            case "QDS": String(localized: "Four Times a Day")
            case "PRN": String(localized: "When Needed")
            default: code
            }
        }

        static func number(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(0...3)))
        }

        /// "500 mg", or "" without a dose.
        static func dose(_ dose: Double?, _ unit: String) -> String {
            guard let dose else { return "" }
            return "\(number(dose)) \(unit)".trimmingCharacters(in: .whitespaces)
        }

        /// "500 mg · Twice a Day 08:00, 20:00", or with a dose of its own per time
        /// "Twice a Day · 08:00 500 mg, 20:00 750 mg".
        static func summary(_ regimen: Regimen) -> String {
            guard regimen.frequency != "PRN" else {
                return [dose(regimen.dose, regimen.unit), frequencyName("PRN")]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            }
            let times = regimen.scheduledTimes.sorted()
            let doses = times.map {
                dose(
                    RegimenRules.slotDose(regimen, time: $0),
                    RegimenRules.slotUnit(regimen, time: $0))
            }
            if Set(doses).count > 1 {
                let each = zip(times, doses).map {
                    "\($0) \($1)".trimmingCharacters(in: .whitespaces)
                }
                return "\(frequencyName(regimen.frequency)) · \(each.joined(separator: ", "))"
            }
            let when = "\(frequencyName(regimen.frequency)) \(times.joined(separator: ", "))"
            return [doses.first ?? "", when].filter { !$0.isEmpty }.joined(separator: " · ")
        }

        static func state(_ state: String) -> String {
            switch state {
            case DoseRow.upcoming: String(localized: "Due Later")
            case DoseRow.due: String(localized: "Due")
            case "taken": String(localized: "Taken")
            case "early": String(localized: "Taken Early")
            case "late": String(localized: "Taken Late")
            case "missed": String(localized: "Missed")
            case "assumed": String(localized: "Assumed Taken")
            default: state
            }
        }

        /// The pill's colour for a dose's state: missed is red, taken green, early, late, assumed
        /// and not yet marked orange, to come blue.
        static func tone(_ state: String) -> AuraStatusPill.Tone {
            switch state {
            case "missed": .error
            case "taken": .ok
            case "early", "late", "assumed", DoseRow.due: .indeterminate
            default: .neutral
            }
        }

        static func changeType(_ type: String) -> String {
            switch type {
            case "started": String(localized: "Started")
            case "changed": String(localized: "Changed")
            case "stopped": String(localized: "Stopped")
            case "correction": String(localized: "Correction")
            default: type
            }
        }

        /// Short weekday names, Monday first (0 = Sunday as stored).
        static func weekdays(full: Bool = false) -> [(day: Int, name: String)] {
            let names =
                full
                ? Calendar.current.standaloneWeekdaySymbols : Calendar.current.shortWeekdaySymbols
            return [1, 2, 3, 4, 5, 6, 0].map { ($0, names[$0]) }
        }

        /// "Every Day", "Weekdays", "Weekends", or the days' short names.
        static func daysSummary(_ days: Set<Int>) -> String {
            switch days {
            case Set(0...6): String(localized: "Every Day")
            case Set(1...5): String(localized: "Weekdays")
            case [0, 6]: String(localized: "Weekends")
            case []: String(localized: "No Days")
            default: weekdays().filter { days.contains($0.day) }.map(\.name).joined(separator: ", ")
            }
        }
    }

    /// Today's scheduled doses (F-104): tick the ones taken, then Save. A dose never marked becomes
    /// missed, or assumed, by itself after 90 minutes.
    struct AuraDosePanel: View {
        let model: AuraAppModel
        @State private var picked: Set<String> = []
        /// Doses chosen that are more than 12 hours from their time: asked about before saving.
        @State private var far: [DoseRow] = []

        var body: some View {
            let rows = model.todayRows()
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(rows) { row in
                        let ticked = Self.wasTaken(row) || picked.contains(row.id)
                        Button {
                            guard !Self.wasTaken(row) else { return }
                            if picked.contains(row.id) {
                                picked.remove(row.id)
                            } else {
                                picked.insert(row.id)
                            }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Image(systemName: icon(row, ticked: ticked))
                                    .foregroundStyle(ticked ? Color.accentColor : Color.primary)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: line(row)).foregroundStyle(Color.primary)
                                    AuraDoseStatus(
                                        state: row.state, label: AuraMedText.state(row.state),
                                        detail: takenAt(row))
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: AuraMetrics.minimumTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityAddTraits(ticked ? .isSelected : [])
                        .accessibilityHint(
                            Self.wasTaken(row) ? Text("") : Text("Ticks it as taken.")
                        )
                        .accessibilityIdentifier("aura.dose.\(row.medicationId).\(row.time)")
                    }
                    if !picked.isEmpty {
                        Button("Save Doses Taken") {
                            let chosen = rows.filter { picked.contains($0.id) }
                            let now = model.currentMs
                            far = chosen.filter { DoseRules.isFar(slotMs: $0.slotMs, nowMs: now) }
                            if far.isEmpty { save(chosen) }
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("aura.dose.save")
                        .padding(.top, 8)
                    }
                }
                .confirmationDialog(
                    far.count == 1
                        ? "Mark This Dose as Taken Now?" : "Mark These Doses as Taken Now?",
                    isPresented: Binding(get: { !far.isEmpty }, set: { if !$0 { far = [] } }),
                    titleVisibility: .visible
                ) {
                    Button("Mark as Taken") {
                        save(rows.filter { picked.contains($0.id) })
                        far = []
                    }
                    .accessibilityIdentifier("aura.dose.farConfirm")
                    Button("Cancel", role: .cancel) { far = [] }
                } message: {
                    Text(verbatim: farMessage)
                }
            }
        }

        private func save(_ chosen: [DoseRow]) {
            Task {
                if await model.markTaken(chosen) { picked = [] }
            }
        }

        /// Names each far dose and says it is saved for its own day at the time it is now.
        private var farMessage: String {
            let now = auraDate(model.currentMs).formatted(date: .omitted, time: .shortened)
            let doses = far.map(line).joined(separator: "\n")
            return String(
                localized:
                    "\(doses)\n\nThis dose is due more than 12 hours from now. It is saved for its own time today, marked as taken at \(now)."
            )
        }

        /// Taken, late or assumed: nothing to mark. A missed dose can still be marked, late.
        static func wasTaken(_ row: DoseRow) -> Bool {
            ["taken", "early", "late", "assumed"].contains(row.log?.status ?? "")
        }

        private func icon(_ row: DoseRow, ticked: Bool) -> String {
            if picked.contains(row.id)
                || ["taken", "early", "late"].contains(row.log?.status ?? "")
            {
                return "checkmark.circle.fill"
            }
            if row.log?.status == "assumed" { return "checkmark.circle" }
            if row.log?.status == "missed" { return "xmark.circle" }
            return ticked ? "checkmark.circle.fill" : "circle"
        }

        private func line(_ row: DoseRow) -> String {
            [row.time, row.name, AuraMedText.dose(row.dose, row.unit)].filter { !$0.isEmpty }
                .joined(separator: " · ")
        }

        /// When a taken dose was taken, beside its pill.
        private func takenAt(_ row: DoseRow) -> String? {
            guard let log = row.log, ["taken", "early", "late"].contains(log.status) else {
                return nil
            }
            let at = Date(timeIntervalSince1970: Double(log.takenAtMs) / 1000)
            return at.formatted(date: .omitted, time: .shortened)
        }
    }

    /// A dose's state in its pill, and what goes with it (the time taken, "Edited").
    struct AuraDoseStatus: View {
        let state: String
        let label: String
        var detail: String?

        var body: some View {
            HStack(spacing: 8) {
                AuraStatusPill(verbatim: label, tone: AuraMedText.tone(state))
                if let detail {
                    Text(verbatim: detail).font(.callout).foregroundStyle(Color.primary)
                }
            }
        }
    }
#endif

#if os(iOS)
    import SwiftUI

    /// A dose or amount typed in the user's own number format. It writes the value on every
    /// keystroke: `TextField(value:format:)` writes only when editing ends, so a Save tapped
    /// straight after typing would lose the number. An empty field is no dose (`nil`); text it
    /// cannot read is NaN, which no form accepts, so it is never saved as no dose.
    struct AuraNumberField: View {
        let title: LocalizedStringKey
        @Binding var value: Double?
        @State private var text = ""
        /// The last value this field sent itself. Only a different value, set from outside (the
        /// form loading a medicine), rewrites the text: comparing with the text instead lost
        /// digits typed quickly ("80" became "8", found in N19b), as the change for "8" arrived
        /// after the "0" was already in.
        @State private var sent: Double?

        var body: some View {
            TextField(title, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .onAppear { show(value) }
                .onChange(of: value) { _, new in
                    if !Self.same(new, sent) && !(new?.isNaN ?? false) { show(new) }
                }
                .onChange(of: text) {
                    let next = parsed
                    sent = next
                    value = next
                }
        }

        /// Equal, with NaN (a number that could not be read) equal to itself.
        private static func same(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): true
            case (let x?, let y?): x == y || (x.isNaN && y.isNaN)
            default: false
            }
        }

        private var parsed: Double? { Self.parse(text, locale: .current) }

        /// The number typed, read strictly in the person's own format: digits with at most one
        /// decimal mark of their region ("2,5" in Norway, "2.5" in the UK). Nil for an empty field;
        /// NaN, which no form accepts, for anything else. The system's own reading is lenient: in
        /// Norway it read ".5" as 5 and "2.5" as 2, and "2,5mg" as 2.5, a dose silently changed.
        /// Thousands separators, signs and exponents are refused rather than guessed.
        nonisolated static func parse(_ text: String, locale: Locale) -> Double? {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            let mark = locale.decimalSeparator ?? "."
            let parts = trimmed.components(separatedBy: mark)
            let digits = { (part: String) in
                part.allSatisfy { $0.isASCII && $0.isNumber }
            }
            guard parts.count <= 2, parts.allSatisfy(digits),
                !(parts.count == 2 && parts[1].isEmpty),
                !(parts.first?.isEmpty == true && parts.count == 1)
            else { return .nan }
            let whole = parts[0].isEmpty ? "0" : parts[0]
            return Double(parts.count == 2 ? "\(whole).\(parts[1])" : whole) ?? .nan
        }

        private func show(_ value: Double?) {
            sent = value
            text = value.map(AuraMedText.number) ?? ""
        }
    }
#endif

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
            case DoseRow.upcoming: String(localized: "To Come")
            case DoseRow.due: String(localized: "Due")
            case "taken": String(localized: "Taken")
            case "late": String(localized: "Taken Late")
            case "missed": String(localized: "Missed")
            case "assumed": String(localized: "Assumed Taken")
            default: state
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
        static func weekdays() -> [(day: Int, name: String)] {
            let names = Calendar.current.shortWeekdaySymbols
            return [1, 2, 3, 4, 5, 6, 0].map { ($0, names[$0]) }
        }
    }

    /// Today's scheduled doses (F-104): tick the ones taken, then Save. A dose never marked becomes
    /// missed, or assumed, by itself after 90 minutes.
    struct AuraDosePanel: View {
        let model: AuraAppModel
        @State private var picked: Set<String> = []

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
                                    Text(verbatim: status(row)).font(.callout)
                                        .foregroundStyle(Color.primary)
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
                            Task {
                                if await model.markTaken(chosen) { picked = [] }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("aura.dose.save")
                        .padding(.top, 8)
                    }
                }
            }
        }

        /// Taken, late or assumed: nothing to mark. A missed dose can still be marked, late.
        static func wasTaken(_ row: DoseRow) -> Bool {
            ["taken", "late", "assumed"].contains(row.log?.status ?? "")
        }

        private func icon(_ row: DoseRow, ticked: Bool) -> String {
            if picked.contains(row.id) || ["taken", "late"].contains(row.log?.status ?? "") {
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

        private func status(_ row: DoseRow) -> String {
            let state = AuraMedText.state(row.state)
            guard let log = row.log, log.status == "taken" || log.status == "late" else {
                return state
            }
            let at = Date(timeIntervalSince1970: Double(log.takenAtMs) / 1000)
            return "\(state) · \(at.formatted(date: .omitted, time: .shortened))"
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

        var body: some View {
            TextField(title, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .onAppear { show(value) }
                // A value set from outside (the form loading a medicine) is shown.
                .onChange(of: value) {
                    if parsed != value && !(value?.isNaN ?? false) { show(value) }
                }
                .onChange(of: text) { value = parsed }
        }

        private var parsed: Double? {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            return (try? Double(trimmed, format: .number)) ?? .nan
        }

        private func show(_ value: Double?) {
            text = value.map(AuraMedText.number) ?? ""
        }
    }
#endif

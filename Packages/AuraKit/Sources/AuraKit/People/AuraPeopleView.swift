// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// A person's colour, from the stored hex code.
    extension PatientColor {
        var color: Color {
            let digits = hex.dropFirst()
            let value = UInt32(digits, radix: 16) ?? 0
            return Color(
                red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255,
                blue: Double(value & 0xff) / 255)
        }

        /// The colour's name (screen strings stay English for now, N12 decision 8).
        var name: String {
            switch code {
            case "blue": String(localized: "Blue")
            case "teal": String(localized: "Teal")
            case "green": String(localized: "Green")
            case "amber": String(localized: "Amber")
            case "red": String(localized: "Red")
            case "pink": String(localized: "Pink")
            case "purple": String(localized: "Purple")
            default: String(localized: "Slate")
            }
        }
    }

    /// A person's name as shown; one without a name yet is "Unnamed Person".
    func auraDisplayName(_ person: Patient?) -> String {
        guard let person, !person.name.trimmingCharacters(in: .whitespaces).isEmpty else {
            return String(localized: "The Person")
        }
        return person.name
    }

    /// The person's colour dot and name, shown from two people on (F-111).
    /// The person as the one who records: their name, or "The Person" before they have one.
    func auraRecorderName(_ person: Patient?) -> String {
        let name = person?.name.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? String(localized: "The Person") : name
    }

    struct AuraPersonBadge: View {
        let person: Patient?

        var body: some View {
            HStack(spacing: 8) {
                Image(systemName: "circle.fill")
                    .foregroundStyle(PatientColor.of(hex: person?.color ?? "").color)
                    .accessibilityHidden(true)
                Text(verbatim: auraDisplayName(person))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "Recording for": a menu of the people on Home, from two people on. Not during a recording.
    struct AuraPersonSwitcher: View {
        let model: AuraAppModel

        var body: some View {
            Menu {
                ForEach(model.patients) { person in
                    Button {
                        Task { await model.switchPatient(to: person.id) }
                    } label: {
                        if person.id == model.patientId {
                            Label(auraDisplayName(person), systemImage: "checkmark")
                        } else {
                            Text(verbatim: auraDisplayName(person))
                        }
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recording For").font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    AuraPersonBadge(person: model.patient).font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .foregroundStyle(.primary)
            .disabled(model.isRecording)
            .accessibilityLabel(Text("Recording for \(auraDisplayName(model.patient))"))
            .accessibilityHint(Text("Chooses another person."))
            .accessibilityIdentifier("aura.home.person")
        }
    }

    /// More → People (F-601): everyone recorded here, with their colour. Add, change, record for,
    /// remove (from two people on, never during a recording, after a question).
    /// Adds or changes a person: name, date of birth, emergency contact and phone, colour.
    struct AuraPersonForm: View {
        let model: AuraAppModel
        let person: Patient?
        @Environment(\.dismiss) private var dismiss
        @State private var name = ""
        @State private var hasBirthDate = false
        @State private var birthDate = Date()
        @State private var color = PatientColor.all[0].hex
        @State private var bodyFigure = Patient.figures[0]
        @State private var askRemove = false
        @State private var removeCounts: (total: Int, seizures: Int) = (0, 0)
        @State private var failed = false

        /// Care in the Care Circle (D-33, N16c): who decides, the linked caregivers.
        @ViewBuilder private var sharingSection: some View {
            if let person, let careCircle = model.careCircle, careCircle.sharesInCareCircle {
                AuraCareSection(model: model, careCircle: careCircle, person: person)
            }
        }

        var body: some View {
            Form {
                sharingSection
                Section {
                    TextField("Name", text: $name, axis: .vertical)
                        .textContentType(.name)
                        .accessibilityIdentifier("aura.person.name")
                    Toggle("Date of Birth", isOn: $hasBirthDate.animation())
                        .accessibilityIdentifier("aura.person.hasBirthDate")
                    if hasBirthDate {
                        DatePicker(
                            "Date", selection: $birthDate, in: ...Date(),
                            displayedComponents: .date)
                    }
                }
                Section {
                    AuraChoiceRow(
                        title: "Colour", selection: $color,
                        options: PatientColor.all.map { ($0.hex, $0.name) }
                    )
                    .accessibilityIdentifier("aura.person.color")
                }
                AuraFigureChoice(selection: $bodyFigure)
                if let person, model.patients.count >= 2, !model.isRecording {
                    Section {
                        if person.id != model.patientId {
                            Button {
                                Task {
                                    await model.switchPatient(to: person.id)
                                    dismiss()
                                }
                            } label: {
                                AuraRowLabel(
                                    title: "Record for This Person",
                                    systemImage: "person.crop.circle.badge.checkmark")
                            }
                        }
                        Button {
                            Task {
                                removeCounts = await model.recordsOwned(by: person.id)
                                askRemove = true
                            }
                        } label: {
                            AuraRowLabel(
                                title: "Remove This Person", systemImage: "trash", iconTint: .red)
                        }
                        .accessibilityIdentifier("aura.person.remove")
                    }
                }
            }
            .navigationTitle(person == nil ? "Add a Person" : "Edit Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(Self.oneLine(name).isEmpty)
                        .accessibilityIdentifier("aura.person.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear(perform: fill)
            .alert("Remove \(auraDisplayName(person))?", isPresented: $askRemove) {
                Button("Remove for Good", role: .destructive) {
                    Task {
                        if let person, await model.removeOrAsk(id: person.id) {
                            dismiss()
                        } else {
                            failed = true
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "\(removeCounts.seizures) seizures and \(removeCounts.total - removeCounts.seizures) other records of this person will be deleted from this device and will not be in the next backup. This cannot be undone."
                )
            }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        private func fill() {
            guard let person else { return }
            name = person.name
            color = PatientColor.of(hex: person.color).hex
            bodyFigure = person.bodyFigure
            if let day = person.dateOfBirth, let date = Self.dayFormatter.date(from: day) {
                hasBirthDate = true
                birthDate = date
            }
        }

        private static var dayFormatter: DateFormatter {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter
        }

        /// The fields wrap so long text is never clipped; a line break typed in one becomes a space.
        static func oneLine(_ text: String) -> String {
            text.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
        }

        private func save() async {
            var changed = person ?? Patient(name: "")
            changed.name = Self.oneLine(name)
            // An unknown colour the record held stays unless another was picked.
            if person == nil || PatientColor.of(hex: person?.color ?? "").hex != color {
                changed.color = color
            }
            changed.dateOfBirth = hasBirthDate ? Self.dayFormatter.string(from: birthDate) : nil
            changed.bodyFigure = bodyFigure
            let savedId: String? =
                person == nil
                ? await model.addPatient(changed)
                : (await model.updatePatient(changed) ? changed.id : nil)
            if savedId != nil {
                AccessibilityNotification.Announcement(String(localized: "Saved")).post()
                dismiss()
            } else {
                failed = true
            }
        }
    }
#endif

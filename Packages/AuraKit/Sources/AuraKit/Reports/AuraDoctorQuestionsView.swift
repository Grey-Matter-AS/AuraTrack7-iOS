// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AppIntents
    import AuraModel
    import SwiftUI

    /// Questions for the doctor (D-26): written down when they come up, printed at the top of the
    /// neurological report, ticked off after the visit.
    struct AuraDoctorQuestionsView: View {
        @Bindable var model: AuraAppModel
        @State private var draft = ""
        @FocusState private var writing: Bool

        var body: some View {
            List {
                Section {
                    TextField("A question for the next visit", text: $draft, axis: .vertical)
                        .focused($writing)
                        .accessibilityIdentifier("aura.questions.text")
                    // Never greyed out (too faint to read): with nothing written, it goes to the
                    // text field instead.
                    Button("Add Question") {
                        let text = draft
                        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            writing = true
                            return
                        }
                        Task {
                            if await model.addDoctorQuestion(text) { draft = "" }
                        }
                    }
                    .accessibilityIdentifier("aura.questions.add")
                } footer: {
                    Text("You can also say “Add a question for the doctor in AuraTrack7” to Siri.")
                        .foregroundStyle(Color.primary)
                }
                section(open: true)
                section(open: false)
            }
            .navigationTitle("Questions for the Doctor")
            .navigationBarTitleDisplayMode(.inline)
        }

        @ViewBuilder private func section(open: Bool) -> some View {
            let questions = model.doctorQuestions.filter { $0.isOpen == open }
            if !questions.isEmpty {
                Section {
                    ForEach(questions) { question in
                        Button {
                            Task { await model.setDoctorQuestion(question.id, answered: open) }
                        } label: {
                            // A stack, not a Label: the question takes as many lines as it needs.
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Image(systemName: open ? "circle" : "checkmark.circle.fill")
                                    .foregroundStyle(Color.primary)
                                    .accessibilityHidden(true)
                                Text(verbatim: question.text).foregroundStyle(Color.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(
                                maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget,
                                alignment: .leading
                            )
                            .contentShape(Rectangle())
                        }
                        // Plain: the question is the person's own text, drawn as text, not in the
                        // tint (the audit found the tinted row too faint).
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(open ? [] : .isSelected)
                        .accessibilityHint(
                            open ? "Ticks the question off" : "Opens the question again")
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { questions[$0].id }
                        Task { for id in ids { await model.deleteDoctorQuestion(id) } }
                    }
                } header: {
                    AuraSectionHeader(open ? "Open" : "Answered")
                }
            }
        }
    }

    /// One question, from a seizure's detail: it begins with the seizure's date, to be finished.
    struct AuraQuestionForm: View {
        let model: AuraAppModel
        let start: Date
        @Environment(\.dismiss) private var dismiss
        @State private var text = ""

        var body: some View {
            Form {
                TextField("Question", text: $text, axis: .vertical)
                    .lineLimit(3...8)
                    .accessibilityIdentifier("aura.questionForm.text")
            }
            .navigationTitle("Question for the Doctor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let question = text
                        Task { if await model.addDoctorQuestion(question) { dismiss() } }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("aura.questionForm.add")
                    .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                if text.isEmpty {
                    let when = start.formatted(date: .abbreviated, time: .shortened)
                    text = String(localized: "About the seizure on \(when): ")
                }
            }
        }
    }

    /// "Add a question for the doctor in AuraTrack7" (D-26). The app opens and its own model writes
    /// the question, so there is never a second store.
    public struct AddDoctorQuestionIntent: AppIntent {
        public static let title: LocalizedStringResource = "Add a Question for the Doctor"
        public static let supportedModes: IntentModes = .foreground(.immediate)
        /// A question can hold medical details: the phone must be unlocked.
        public static var authenticationPolicy: IntentAuthenticationPolicy {
            .requiresAuthentication
        }

        @Parameter(title: "Question")
        public var question: String

        public init() {}

        @MainActor public func perform() async throws -> some IntentResult & ProvidesDialog {
            // The app's model is made when its window opens; wait a moment for it.
            for _ in 0..<50 where AuraAppModel.current == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let model = AuraAppModel.current, await model.addDoctorQuestion(question) else {
                return .result(dialog: "The question could not be saved. Try again.")
            }
            return .result(dialog: "Saved for the next visit.")
        }
    }
#endif

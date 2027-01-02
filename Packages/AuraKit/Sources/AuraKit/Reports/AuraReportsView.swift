// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraReports
    import AuraRules
    import AuraSync
    import PDFKit
    import SwiftUI

    /// More → Reports (N14, F-701 to F-707): which report, the period, the language; a preview of
    /// the PDF to share, and the CSV export. Files are made in the app's own temporary folder,
    /// protected while the phone is locked, and removed when the page closes.
    struct AuraReportsView: View {
        @Bindable var model: AuraAppModel
        @Environment(\.auraBodyFigures) private var figures
        @State private var kind: AuraReportKind = .neurologist
        @State private var span: Span = .days90
        @State private var from =
            Calendar.current.date(byAdding: .day, value: -27, to: .now) ?? .now
        @State private var to = Date.now
        @State private var month = LocalDates.monthKey(
            ms: Int64(Date.now.timeIntervalSince1970 * 1000), zone: .current)
        @State private var sessionId: String?
        @State private var language = AuraReportText.appLanguage
        @State private var made: Made?
        @State private var making = false
        @State private var problem: String?

        /// Exports are made by those who decide, or by caregivers the patient allowed
        /// (care-circle.md rule 10). Outside a Care Circle, always.
        private var mayExport: Bool {
            guard let careCircle = model.careCircle, careCircle.sharesInCareCircle,
                let sharing = careCircle.sharing
            else { return true }
            return sharing.mayExport(careCircle.deviceId, model.patientId)
        }

        /// An export made on a device that is not the patient's own goes in the care log, for the
        /// patient to see (rule 8).
        private func noteExport() async {
            guard let careCircle = model.careCircle, careCircle.sharesInCareCircle,
                !careCircle.myPeople.contains(model.patientId)
            else { return }
            await careCircle.careCircle?.logCare("export", patient: model.patientId)
        }

        enum Span: String, CaseIterable, Identifiable {
            case days28, days90, days180, days365, own
            var id: String { rawValue }
            var days: Int? {
                switch self {
                case .days28: 28
                case .days90: 90
                case .days180: 180
                case .days365: 365
                case .own: nil
                }
            }
            var title: LocalizedStringKey {
                switch self {
                case .days28: "Last 28 Days"
                case .days90: "Last 3 Months"
                case .days180: "Last 6 Months"
                case .days365: "Last 12 Months"
                case .own: "Choose Dates"
                }
            }
        }

        /// A file made on this page, for the preview and the share sheet.
        struct Made: Identifiable {
            let url: URL
            let isPDF: Bool
            var id: URL { url }
        }

        var body: some View {
            Form {
                Section {
                    LabeledContent("Person") {
                        Text(verbatim: auraDisplayName(model.patient)).foregroundStyle(
                            Color.primary)
                    }
                    Picker("Report", selection: $kind) {
                        ForEach(AuraReportKind.allCases) { Text(title(of: $0)).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("aura.reports.kind")
                }
                Section {
                    switch kind {
                    case .neurologist, .eventLog: periodControls
                    case .monthlyDiary:
                        Picker("Month", selection: $month) {
                            ForEach(months, id: \.self) { Text(verbatim: monthName($0)).tag($0) }
                        }
                        .pickerStyle(.navigationLink)
                    case .eegDiary:
                        if model.eegSessions.isEmpty {
                            Text("No EEG sessions yet.").foregroundStyle(Color.primary)
                        } else {
                            Picker("Session", selection: $sessionId) {
                                ForEach(model.eegSessions) { session in
                                    Text(verbatim: sessionName(session)).tag(Optional(session.id))
                                }
                            }
                            .pickerStyle(.navigationLink)
                        }
                    }
                } header: {
                    AuraSectionHeader("Covers")
                }
                Section {
                    Picker("Language", selection: $language) {
                        ForEach(AuraLabels.languages, id: \.self) {
                            Text(verbatim: AuraReportText.name(of: $0)).tag($0)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("aura.reports.language")
                } footer: {
                    Text(
                        "Texts not yet translated into the chosen language are in English. The report says which language it was made in."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Button("Make the Report") { Task { await makePDF() } }
                        .disabled(
                            making || !mayExport || (kind == .eegDiary && sessionId == nil)
                        )
                        .accessibilityIdentifier("aura.reports.make")
                    Button("Export as CSV") { Task { await makeCSV() } }
                        .disabled(making || !mayExport)
                        .accessibilityIdentifier("aura.reports.csv")
                    if !mayExport {
                        // A caregiver's device exports a person only with Export (D-32, rule 23).
                        Text("Only those who decide for this person can export their records.")
                            .foregroundStyle(Color.primary)
                            .accessibilityIdentifier("aura.reports.noExport")
                    }
                    if making { ProgressView() }
                    if let problem {
                        Text(verbatim: problem).foregroundStyle(Color.primary)
                            .accessibilityIdentifier("aura.reports.problem")
                    }
                } footer: {
                    Text(
                        "A report holds medical details. Share it only with people you choose. The CSV file covers the same period. A backup holds everything."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    NavigationLink {
                        AuraDoctorQuestionsView(model: model)
                    } label: {
                        LabeledContent("Questions for the Doctor") {
                            Text(verbatim: "\(model.doctorQuestions.filter(\.isOpen).count)")
                                .foregroundStyle(Color.primary)
                        }
                    }
                    .accessibilityIdentifier("aura.reports.questions")
                } footer: {
                    Text("Open questions are printed at the top of the neurological report.")
                        .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Reports")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { sessionId = sessionId ?? model.eegSessions.first?.id }
            .onDisappear { Self.clearFolder() }
            .sheet(item: $made) { made in
                NavigationStack { AuraReportPreview(made: made) }
            }
        }

        // MARK: Choices

        @ViewBuilder private var periodControls: some View {
            Picker("Period", selection: $span) {
                ForEach(Span.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("aura.reports.period")
            if span == .own {
                DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                DatePicker("To", selection: $to, in: from...Date.now, displayedComponents: .date)
            }
        }

        private func title(of kind: AuraReportKind) -> LocalizedStringKey {
            switch kind {
            case .neurologist: "Neurological Report"
            case .eventLog: "Event Log"
            case .monthlyDiary: "Monthly Diary"
            case .eegDiary: "EEG Diary"
            }
        }

        /// This month and the 23 before it.
        private var months: [String] {
            let now = Date.now
            return (0..<24).compactMap {
                Calendar.current.date(byAdding: .month, value: -$0, to: now).map {
                    LocalDates.monthKey(ms: Int64($0.timeIntervalSince1970 * 1000), zone: .current)
                }
            }
        }

        private func monthName(_ key: String) -> String {
            guard let ms = LocalDates.parseDate("\(key)-01", zone: .current) else { return key }
            return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                .dateTime.month(.wide).year())
        }

        private func sessionName(_ session: EegSession) -> String {
            let start = Date(timeIntervalSince1970: Double(session.startMs) / 1000).formatted(
                date: .abbreviated, time: .shortened)
            return session.title.isEmpty ? start : "\(session.title), \(start)"
        }

        /// The local days the report covers.
        private var period: ReportPeriod? {
            let zone = TimeZone.current
            let today = LocalDates.dateKey(
                ms: Int64(Date.now.timeIntervalSince1970 * 1000), zone: zone)
            switch kind {
            case .monthlyDiary:
                guard
                    let first = LocalDates.parseDate("\(month)-01", zone: zone),
                    let next = Calendar.current.date(
                        byAdding: .month, value: 1,
                        to: Date(timeIntervalSince1970: Double(first) / 1000)),
                    let last = LocalDates.addingDays(
                        -1,
                        to: LocalDates.dateKey(
                            ms: Int64(next.timeIntervalSince1970 * 1000), zone: zone),
                        zone: zone)
                else { return nil }
                return ReportPeriod(from: "\(month)-01", to: last, zone: zone)
            case .eegDiary:
                let session = model.eegSessions.first { $0.id == sessionId }
                let start = session.map { LocalDates.dateKey(ms: $0.startMs, zone: zone) } ?? today
                return ReportPeriod(from: start, to: max(start, today), zone: zone)
            case .neurologist, .eventLog:
                if let days = span.days {
                    guard let start = LocalDates.addingDays(-(days - 1), to: today, zone: zone)
                    else { return nil }
                    return ReportPeriod(from: start, to: today, zone: zone)
                }
                let fromKey = LocalDates.dateKey(
                    ms: Int64(from.timeIntervalSince1970 * 1000), zone: zone)
                let toKey = LocalDates.dateKey(
                    ms: Int64(to.timeIntervalSince1970 * 1000), zone: zone)
                return ReportPeriod(from: fromKey, to: toKey, zone: zone)
            }
        }

        // MARK: Making the files

        private func makePDF() async {
            problem = nil
            guard await model.recordsFromNewerVersion() == 0 else {
                problem = AuraAppModel.newerVersionReportProblem
                return
            }
            guard let period, var source = await model.reportSource(period: period) else {
                problem = String(localized: "The report could not be made. Nothing was changed.")
                return
            }
            // The body page (N8c.6) is drawn from the person's figure, when the app carries it.
            source.bodyOutline = AuraBodyOutline.load(source.patient.shownFigure, from: figures)
            making = true
            defer { making = false }
            // Let the progress indicator show before the pages are drawn.
            try? await Task.sleep(for: .milliseconds(50))
            let content = AuraReportContent(
                source: source, kind: kind, text: AuraReportText(language: language), month: month,
                sessionId: sessionId)
            let data = AuraReportRenderer.pdf(content)
            await noteExport()
            save(data, name: "auratrack-\(kind.fileName)-\(todayKey).pdf", isPDF: true)
        }

        private func makeCSV() async {
            problem = nil
            guard await model.recordsFromNewerVersion() == 0 else {
                problem = AuraAppModel.newerVersionReportProblem
                return
            }
            // The CSV covers the same days as the chosen report.
            guard let period, let text = await model.csvExport(period: period, language: language)
            else {
                problem = String(localized: "The export could not be made. Nothing was changed.")
                return
            }
            await noteExport()
            save(Data(text.utf8), name: "auratrack-export-\(todayKey).csv", isPDF: false)
        }

        private var todayKey: String {
            LocalDates.dateKey(ms: Int64(Date.now.timeIntervalSince1970 * 1000), zone: .current)
        }

        private func save(_ data: Data, name: String, isPDF: Bool) {
            guard !data.isEmpty else {
                problem = String(localized: "The report could not be made. Nothing was changed.")
                return
            }
            do {
                Self.clearFolder()
                let folder = Self.folder
                try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: true)
                let url = folder.appendingPathComponent(name)
                try data.write(to: url, options: [.atomic, .completeFileProtection])
                made = Made(url: url, isPDF: isPDF)
            } catch {
                problem = String(localized: "The report could not be made. Nothing was changed.")
            }
        }

        private static var folder: URL {
            FileManager.default.temporaryDirectory.appendingPathComponent(
                "Reports", isDirectory: true)
        }

        /// Made files go when the page closes: a report is not kept on the phone.
        static func clearFolder() {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// The made file: the PDF to look through, or the CSV's name; Share in the toolbar.
    struct AuraReportPreview: View {
        let made: AuraReportsView.Made
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            Group {
                if made.isPDF {
                    AuraPDFView(url: made.url)
                        .ignoresSafeArea(edges: .bottom)
                        .accessibilityIdentifier("aura.reports.preview")
                        // On iPad, the file itself above the pages: drag it to Files, Mail or
                        // another app (X-205). The pages keep their own scrolling.
                        .safeAreaInset(edge: .top) {
                            if AuraDevice.isPad { fileRow }
                        }
                } else {
                    ContentUnavailableView {
                        Label(made.url.lastPathComponent, systemImage: "tablecells")
                    } description: {
                        if AuraDevice.isPad {
                            Text(
                                "Share the file, or drag it to Files or another app, to open it in Numbers or a spreadsheet."
                            )
                        } else {
                            Text("Share the file to open it in Numbers or a spreadsheet.")
                        }
                    }
                    .draggable(AuraMadeFile(url: made.url, isPDF: false))
                    .accessibilityIdentifier("aura.reports.preview")
                }
            }
            .navigationTitle(made.url.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("aura.reports.done")
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: made.url) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("aura.reports.share")
                }
            }
        }

        /// The made PDF as a file to drag (iPad): its name, and how to move it.
        private var fileRow: some View {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: made.url.lastPathComponent).font(.headline)
                    Text("Drag to Files, Mail or another app.").font(.footnote)
                }
            } icon: {
                Image(systemName: "doc.richtext").font(.title2)
            }
            .frame(maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
            .contentShape(Rectangle())
            .draggable(AuraMadeFile(url: made.url, isPDF: true))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("aura.reports.file")
        }
    }

    /// PDFKit's own view, for the preview.
    struct AuraPDFView: UIViewRepresentable {
        let url: URL

        func makeUIView(context: Context) -> PDFView {
            let view = PDFView()
            view.autoScales = true
            view.displayMode = .singlePageContinuous
            view.backgroundColor = .secondarySystemBackground
            view.document = PDFDocument(url: url)
            return view
        }

        func updateUIView(_ view: PDFView, context: Context) {
            if view.document?.documentURL != url { view.document = PDFDocument(url: url) }
        }
    }
#endif

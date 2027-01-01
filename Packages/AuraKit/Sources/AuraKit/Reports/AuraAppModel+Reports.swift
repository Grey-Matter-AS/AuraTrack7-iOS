// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraReports
    import AuraRules
    import AuraStore
    import Foundation

    /// The reports the app makes (N14, docs/spec/reports.md).
    public enum AuraReportKind: String, CaseIterable, Identifiable, Sendable {
        case neurologist, eventLog, monthlyDiary, eegDiary

        public var id: String { rawValue }

        /// The file name part (`auratrack-<report>-<local date>.pdf`).
        var fileName: String {
            switch self {
            case .neurologist: "neurologist"
            case .eventLog: "event-log"
            case .monthlyDiary: "monthly-diary"
            case .eegDiary: "eeg-diary"
            }
        }

        /// The report's title text key.
        var titleKey: String {
            switch self {
            case .neurologist: "rep.titleNeuro"
            case .eventLog: "rep.titleEventLog"
            case .monthlyDiary: "rep.diaryTitle"
            case .eegDiary: "rep.titleEeg"
            }
        }
    }

    /// Everything a report reads, taken from the store in one go so the pages are drawn from one
    /// moment's records.
    struct AuraReportSource {
        var patient: Patient
        var input: ReportInput
        var zone: TimeZone
        var nowMs: Int64
        var doctor: String
        var institution: String
        var notes: String
        var includeDateOfBirth: Bool
        var cancelled: Int
        var stillRecording: Int
        var interictal: [InterictalEvent]
        var eegSessions: [EegSession]
        var eegActivities: [EegActivity]
        var customCodes: [CustomCode]
        var version: String
        /// The person's figure drawn flat, for R-1's body page (N8c.6); nil leaves the page out.
        var bodyOutline: AuraBodyOutline?
    }

    extension AuraAppModel {
        // MARK: Questions for the doctor (D-26)

        /// Adds a question for the next visit. Empty text is refused.
        @discardableResult
        public func addDoctorQuestion(_ text: String) async -> Bool {
            guard let store = recordStore, !patientId.isEmpty else { return false }
            do {
                _ = try await store.addDoctorQuestion(text, patientId: patientId, nowMs: currentMs)
            } catch {
                return false
            }
            doctorQuestions = await store.doctorQuestions(patientId: patientId)
            return true
        }

        /// Ticks a question off after the visit, or opens it again.
        func setDoctorQuestion(_ id: String, answered: Bool) async {
            guard let store = recordStore else { return }
            try? await store.setDoctorQuestion(id, answered: answered, nowMs: currentMs)
            doctorQuestions = await store.doctorQuestions(patientId: patientId)
        }

        /// Deletes a question (a tombstone, so it also goes from the other devices).
        func deleteDoctorQuestion(_ id: String) async {
            guard let store = recordStore else { return }
            try? await store.delete(type: DoctorQuestion.type, id: id)
            doctorQuestions = await store.doctorQuestions(patientId: patientId)
        }

        // MARK: Reports

        /// Records this version of the app cannot fully read: of a type it does not know, or
        /// seizures, medication entries and trips in a shape it does not know (D-18). While there
        /// is any, no report, PDF or CSV is made (D-34): a report that leaves something out
        /// without knowing it is worse than none.
        func recordsFromNewerVersion() async -> Int {
            guard let store = recordStore else { return 0 }
            let unknownTypes = await store.counts().unknownTypes
            let seizures = max(
                0,
                await store.records(ofType: SeizureRecord.type).count
                    - (await store.seizures()).count)
            let medication = await store.medicineRecordsNotShown()
            let trips = await store.unreadableTrips(patientId: patientId)
            return unknownTypes + seizures + medication + trips
        }

        /// Why no report can be made while this device holds records from a newer version.
        static let newerVersionReportProblem = String(
            localized:
                "Some records were made by a newer version of AuraTrack7. Update the app to make a report, so nothing is left out."
        )

        /// The records a report of this person over `period` reads. Nil when the store is not
        /// open, or when it holds records from a newer version (D-34).
        func reportSource(period: ReportPeriod) async -> AuraReportSource? {
            guard let store = recordStore, let patient else { return nil }
            guard await recordsFromNewerVersion() == 0 else { return nil }
            let id = patientId
            let seizures = await store.seizures(patientId: id)
            // Seizure records of this person this version cannot read (D-18): stated, never hidden.
            let unreadable = await store.records(ofType: SeizureRecord.type).filter { record in
                record.fields["patientId"]?.value == .string(id)
                    && SeizureRecord(id: record.id, fields: record.fields.mapValues(\.value)) == nil
            }.count
            let inPeriod = seizures.filter { period.contains(ms: $0.start.atMs) }
            let input = ReportInput(
                period: period, seizures: seizures, plan: EmergencyPlan(planBox.value),
                medications: await store.medications(patientId: id),
                medicationChanges: await store.medicationChanges(patientId: id),
                doseLogs: await store.doseLogs(patientId: id),
                wellbeing: await store.wellbeingEntries(patientId: id),
                questions: await store.doctorQuestions(patientId: id),
                unreadableSeizures: unreadable)
            let custom =
                await store.customCodes(kind: "symptom")
                + (await store.customCodes(kind: "finding"))
            return AuraReportSource(
                patient: patient, input: input, zone: period.zone, nowMs: currentMs,
                doctor: settings.string("neurologistName"),
                institution: settings.string("neurologistInstitution"),
                notes: settings.string("reportNotes"),
                includeDateOfBirth: settings.bool("reportIncludeDateOfBirth"),
                cancelled: inPeriod.filter(\.cancelled).count,
                stillRecording: inPeriod.filter { !$0.cancelled && $0.status == "in_progress" }
                    .count,
                interictal: await store.interictalEvents(patientId: id),
                eegSessions: await store.eegSessions(patientId: id),
                eegActivities: await store.eegActivities(patientId: id),
                customCodes: custom, version: AuraVersion.current)
        }

        /// The CSV export of this person over `period` (R-5, docs/spec/csv.md#export).
        func csvExport(period: ReportPeriod, language: String) async -> String? {
            guard let store = recordStore else { return nil }
            guard await recordsFromNewerVersion() == 0 else { return nil }
            let id = patientId
            var data = CSVExportData()
            data.seizures = await store.seizures(patientId: id).sorted {
                $0.start.atMs < $1.start.atMs
            }
            data.between = await store.interictalEvents(patientId: id)
            data.medications = await store.medications(patientId: id)
            data.doseLogs = await store.doseLogs(patientId: id)
            data.changes = await store.medicationChanges(patientId: id)
            data.wellbeing = await store.wellbeingEntries(patientId: id)
            data.eegSessions = await store.eegSessions(patientId: id)
            data.eegActivities = await store.eegActivities(patientId: id)
            let custom =
                await store.customCodes(kind: "symptom")
                + (await store.customCodes(kind: "finding"))
            let text = AuraReportText(language: language)
            return CSVWriter.text(data.limited(to: period), zone: period.zone) {
                text.label($0, custom: custom)
            }
        }
    }
#endif

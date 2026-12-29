// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraReports
import AuraRules
import CoreGraphics
import Foundation
import PDFKit
import Testing

@testable import AuraKit

/// N14 on the app model: questions for the doctor, the PDF reports in every language, the page
/// layout and the CSV export. Fake data only.
@MainActor
struct AuraReportTests {
    private func model(seeded: Bool = false) async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: seeded)
        for _ in 0..<500 where app.patientId.isEmpty || app.revision == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    private func lastDays(_ days: Int) -> ReportPeriod? {
        let today = LocalDates.dateKey(
            ms: Int64(Date.now.timeIntervalSince1970 * 1000), zone: .current)
        guard let from = LocalDates.addingDays(-(days - 1), to: today, zone: .current) else {
            return nil
        }
        return ReportPeriod(from: from, to: today, zone: .current)
    }

    @Test func questionsAreAddedTickedOffAndDeleted() async throws {
        let app = try await model()
        #expect(await app.addDoctorQuestion("Fake question one?"))
        #expect(await !app.addDoctorQuestion("   "))
        #expect(app.doctorQuestions.count == 1)
        let id = try #require(app.doctorQuestions.first?.id)
        await app.setDoctorQuestion(id, answered: true)
        #expect(app.doctorQuestions.first?.isOpen == false)
        await app.setDoctorQuestion(id, answered: false)
        #expect(app.doctorQuestions.first?.isOpen == true)
        await app.deleteDoctorQuestion(id)
        #expect(app.doctorQuestions.isEmpty)
    }

    @Test func everyReportIsAPDFInEveryLanguage() async throws {
        let app = try await model(seeded: true)
        await app.addDoctorQuestion("Fake question for the report?")
        let period = try #require(lastDays(90))
        let source = try #require(await app.reportSource(period: period))
        #expect(source.input.questions.count == 1)
        for language in AuraLabels.languages {
            for kind in AuraReportKind.allCases {
                let content = AuraReportContent(
                    source: source, kind: kind, text: AuraReportText(language: language),
                    month: String(period.to.prefix(7)), sessionId: source.eegSessions.first?.id)
                let data = AuraReportRenderer.pdf(content)
                let document = try #require(PDFDocument(data: data), "\(kind) \(language)")
                #expect(document.pageCount >= 1, "\(kind) \(language)")
                let page = try #require(document.page(at: 0))
                let size = page.bounds(for: .mediaBox).size
                #expect(size == AuraReportRenderer.pageSize, "\(kind) \(language)")
            }
        }
    }

    @Test func theNeurologistReportStatesTheRulesAndTheQuestions() async throws {
        let app = try await model(seeded: true)
        await app.addDoctorQuestion("Fake question for the report?")
        let period = try #require(lastDays(90))
        let source = try #require(await app.reportSource(period: period))
        let content = AuraReportContent(
            source: source, kind: .neurologist, text: AuraReportText(language: "en"))
        let text = try #require(PDFDocument(data: AuraReportRenderer.pdf(content))?.string)
        #expect(text.contains("Fake question for the report?"))
        #expect(text.contains("Prolonged means 5 minutes or more"))
        #expect(text.contains("Language: English"))
        #expect(text.contains("This is a diary, not a diagnosis."))
        #expect(text.contains("For the neurologist and the surgical team"))
    }

    @Test func pagesNeverSplitAHeadingFromItsBlock() {
        // Heading (20) + block (60) do not fit after 50 of 100: the heading moves on.
        let pages = AuraReportRenderer.paginate(
            heights: [50, 20, 60, 10], keepWithNext: [false, true, false, false], available: 100)
        #expect(pages == [0..<1, 1..<4])
        // A block taller than a page gets a page of its own; nothing is lost.
        let tall = AuraReportRenderer.paginate(
            heights: [10, 300, 10], keepWithNext: [false, false, false], available: 100)
        #expect(tall.flatMap { Array($0) } == [0, 1, 2])
    }

    @Test func textsFallBackToEnglishAndFillTheirPlaces() {
        let german = AuraReportText(language: "de")
        #expect(german("rep.page", ["page": "1", "pages": "2"]) == "Seite 1 von 2")
        // A native text the shared package does not have yet is English, never a key.
        #expect(german("rep.n.clinicalTitle") == "For the neurologist and the surgical team")
        #expect(AuraReportText(language: "xx").language == "en")
    }

    @Test func theCSVExportCoversThePeriod() async throws {
        let app = try await model(seeded: true)
        let period = try #require(lastDays(90))
        let text = try #require(await app.csvExport(period: period, language: "en"))
        #expect(text.hasPrefix("\u{FEFF}"))
        #expect(text.contains("SEIZURES\r\n"))
    }
}

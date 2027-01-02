// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

@testable import AuraReports

/// CSV files as spreadsheets in the 9 languages save them (the 2027-01-01 test round): a value
/// the import cannot read is listed as a problem with its line, never dropped or guessed.
struct CSVEdgeTests {
    private func plan(_ text: String) -> CSVImportPlan {
        CSVImport.plan(
            text: text, order: .ymd, zone: TimeZone(identifier: "Europe/Oslo")!,
            careCircleId: "fake-circle", patientId: "p1",
            existing: CSVExisting(
                keys: [], seizureMinutes: [], betweenMinutes: [],
                wellbeingMinutes: []))
    }

    @Test func aCommaDecimalInAFactorIsAProblemNotANumber() {
        // A Norwegian spreadsheet: semicolons between cells, a comma in the number.
        let text = """
            WELLBEING_ENTRIES
            id;recordedAt;day;moodCode;factorCodes
            ;2026-04-03 14:05;;mood.neutral;sleep_hours=7,5
            """
        let result = plan(text)
        #expect(result.records.isEmpty)
        #expect(result.blocks.first?.rejected == 1)
        #expect(
            result.problems.contains {
                $0.line == 3 && $0.reason.contains("7,5") && $0.reason.contains("not a number")
            })
    }

    @Test func aByteOrderMarkAndWindowsLineEndingsReadTheSameAsPlainText() {
        let plain = """
            WELLBEING_ENTRIES
            id,recordedAt,day,moodCode,factorCodes
            ,2026-04-03 14:05,,mood.neutral,
            """
        let windows = "\u{FEFF}" + plain.replacingOccurrences(of: "\n", with: "\r\n")
        #expect(plan(windows).records.count == plan(plain).records.count)
        #expect(plan(windows).problems == plan(plain).problems)
    }

    @Test func theDelimiterIsFoundForSemicolonCommaAndTab() {
        #expect(CSVReader.delimiter("a;b;c\n1;2;3") == ";")
        #expect(CSVReader.delimiter("a,b,c\n1,2,3") == ",")
        #expect(CSVReader.delimiter("a\tb\tc\n1\t2\t3") == "\t")
        // A comma inside a quoted cell does not count.
        #expect(CSVReader.delimiter("a;\"b,c,d,e\"\n1;\"2,3,4,5\"") == ";")
    }

    @Test func aTimeThatDidNotExistOnTheDayOfTheClockChangeIsAProblem() {
        // 2026-03-29 02:30 did not exist in Oslo.
        let text = """
            WELLBEING_ENTRIES
            id,recordedAt,day,moodCode,factorCodes
            ,2026-03-29 02:30,,mood.neutral,
            """
        let result = plan(text)
        #expect(result.records.isEmpty)
        #expect(result.problems.contains { $0.line == 3 })
    }

    @Test func everyRowIsCountedAsReadyOrRejected() {
        let text = """
            WELLBEING_ENTRIES
            id,recordedAt,day,moodCode,factorCodes
            ,2026-04-03 14:05,,mood.neutral,
            ,not a date,,mood.neutral,
            ,2026-04-04 09:00,,,
            """
        let result = plan(text)
        let block = result.blocks.first
        #expect(block?.found == 3)
        #expect((block?.ready ?? 0) + (block?.rejected ?? 0) + (block?.alreadyThere ?? 0) == 3)
    }

    // MARK: The data version (D-34)

    private let row = """
        WELLBEING_ENTRIES
        id,recordedAt,day,moodCode,factorCodes
        ,2026-04-03 14:05,,mood.neutral,
        """

    @Test func aFileFromANewerVersionIsRefusedBeforeAnythingIsRead() {
        let result = plan("AURATRACK\ndataVersion\n3\n\n" + row)
        #expect(result.newerVersion)
        #expect(result.records.isEmpty && result.blocks.isEmpty)
    }

    @Test(arguments: ["1", "", "two", "2.0", "-2"])
    func anUnreadableVersionIsAProblemAndNothingIsImported(version: String) {
        let result = plan("AURATRACK\ndataVersion\n\(version)\n\n" + row)
        #expect(!result.newerVersion)
        #expect(result.records.isEmpty)
        #expect(result.problems.contains { $0.section == "AURATRACK" })
    }

    @Test func thisVersionAndAHandMadeFileWithoutTheBlockAreRead() {
        #expect(plan("AURATRACK\ndataVersion\n2\n\n" + row).records.count == 1)
        #expect(plan(row).records.count == 1)
        #expect(plan("AURATRACK\ndataVersion\n2\n\n" + row).unknownSections.isEmpty)
    }

    @Test func theExportCarriesItsDataVersion() {
        let text = CSVWriter.text(CSVExportData(), zone: TimeZone(identifier: "Europe/Oslo")!)
        #expect(text.hasPrefix("\u{FEFF}AURATRACK\r\ndataVersion\r\n2\r\n\r\nSEIZURES"))
        #expect(plan(text).problems.isEmpty && !plan(text).newerVersion)
    }
}

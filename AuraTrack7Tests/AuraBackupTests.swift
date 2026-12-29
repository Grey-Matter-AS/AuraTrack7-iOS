// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraReports
import AuraRules
import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// N15 on the app model: a backup made on one iPhone restores on another with the same counts,
/// the CSV export imports again without duplicates, and Clear All Data leaves nothing. Fake
/// data only.
@MainActor
struct AuraBackupTests {
    private func model(seeded: Bool) async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: seeded)
        for _ in 0..<500 where app.patientId.isEmpty || app.revision == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        // The fake records can land just after the first load: wait for them too.
        for _ in 0..<500 where seeded && app.historyEntries.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    private let passphrase = "fake passphrase 123"

    @Test func aBackupRestoresOnASecondIPhoneWithTheSameCounts() async throws {
        let first = try await model(seeded: true)
        await first.addDoctorQuestion("Fake question?")
        let url = try await first.makeBackup(passphrase: passphrase)
        let contents = try AuraAppModel.openBackup(at: url, passphrase: passphrase)
        let second = try await model(seeded: false)
        let summary = try await second.restore(contents)
        let source = try #require(await first.storeCounts())
        let target = try #require(await second.storeCounts())
        // Everything in the file is now on the second iPhone (it had its own person before).
        for (type, count) in source.records {
            #expect((target.records[type] ?? 0) >= count, "\(type)")
            #expect(summary.lines.first { $0.type == type }?.inFile == count, "\(type)")
        }
        #expect(summary.report.unknownTypeRecords == 0)
        #expect(second.patients.count >= first.patients.count)
    }

    @Test func aWrongPassphraseChangesNothing() async throws {
        let first = try await model(seeded: true)
        let url = try await first.makeBackup(passphrase: passphrase)
        #expect(throws: BackupError.wrongPassphraseOrDamaged) {
            try AuraAppModel.openBackup(at: url, passphrase: "another fake passphrase")
        }
    }

    @Test func theCSVExportImportsOnceAndNeverTwice() async throws {
        let first = try await model(seeded: true)
        let today = LocalDates.dateKey(
            ms: Int64(Date.now.timeIntervalSince1970 * 1000), zone: .current)
        let from = try #require(LocalDates.addingDays(-365, to: today, zone: .current))
        let period = try #require(ReportPeriod(from: from, to: today, zone: .current))
        let text = try #require(await first.csvExport(period: period, language: "en"))
        let exported = first.historyEntries.count
        #expect(exported > 0)

        let second = try await model(seeded: false)
        let plan = try #require(await second.planImport(text: text, order: .ymd))
        #expect(plan.blocks.allSatisfy { $0.unaccounted == 0 })
        let seizures = plan.records.filter { $0.type == SeizureRecord.type }.count
        #expect(seizures > 0)
        #expect(await second.commitImport(plan))
        // The same file again: everything is already there.
        let again = try #require(await second.planImport(text: text, order: .ymd))
        #expect(again.records.isEmpty)
    }

    @Test func clearAllDataLeavesNothingButAFreshPerson() async throws {
        let app = try await model(seeded: true)
        await app.addDoctorQuestion("Fake question?")
        #expect(await app.clearAllData())
        let counts = try #require(await app.storeCounts())
        #expect(counts.records[SeizureRecord.type] == nil)
        #expect(counts.records[DoctorQuestion.type] == nil)
        #expect(counts.tombstones == 0)
        #expect(app.doctorQuestions.isEmpty)
        #expect(app.historyEntries.isEmpty)
        // The app goes on working: a new, empty person is made, as on first launch.
        #expect(!app.patientId.isEmpty)
    }

    @Test func aBackupFileOpenedFromFilesOpensTheRestoreScreen() async throws {
        let app = try await model(seeded: false)
        app.open(URL(fileURLWithPath: "/tmp/AuraTrack7-2026-12-28.atbak"))
        #expect(app.openedBackup?.url.lastPathComponent == "AuraTrack7-2026-12-28.atbak")
        app.openedBackup = nil
        app.open(try #require(URL(string: "auratrack7://history")))
        #expect(app.openedBackup == nil)
    }
}

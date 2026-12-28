// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// Medicines on the app model (N11): marking doses, changing, stopping, rescue medicine around a
/// seizure. On the preview store with fake medicines only.
@MainActor
struct AuraMedicationModelTests {
    private func model() async throws -> (AuraAppModel, String) {
        let app = AuraAppModel.preview(seeded: false)
        for _ in 0..<300 where app.patientId.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        let keppra = try #require(await app.seedMedicinePreview())
        return (app, keppra)
    }

    private func yesterday(_ app: AuraAppModel) throws -> [DoseRow] {
        let day = try #require(LocalDates.addingDays(-1, to: app.todayKey, zone: .current))
        return DoseDay.rows(
            day: day, medications: app.medications, changes: app.medicationChanges,
            logs: app.doseLogs, nowMs: app.currentMs, zone: .current)
    }

    @Test func theSeededMedicinesAreThere() async throws {
        let (app, _) = try await model()
        #expect(app.medications.map(\.name).sorted() == ["Buccolam", "Keppra", "Lamictal"])
        #expect(app.medicationsInUse)
        #expect(app.medications.first { $0.name == "Lamictal" }?.active == false)
        // Previews never hand reminders to the system.
        #expect(app.remindersEnabled == false)
    }

    @Test func aPastDayIsNotFilledInWithoutAssumeDosesTaken() async throws {
        // Only today's doses become missed by themselves; earlier days stay Not Marked.
        let (app, _) = try await model()
        let rows = try yesterday(app).filter { $0.name == "Keppra" }
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.log == nil })
    }

    @Test func aMissedDoseMarkedTakenChangesItsLogNotASecondOne() async throws {
        let (app, _) = try await model()
        let first = try #require(try yesterday(app).first { $0.name == "Keppra" })
        #expect(await app.setDose(first, status: "missed", takenAtMs: first.slotMs, note: ""))
        let row = try #require(try yesterday(app).first { $0.id == first.id })
        let logId = try #require(row.log?.id)
        #expect(row.log?.status == "missed")
        let before = app.doseLogs.count
        #expect(await app.markTaken([row]))
        #expect(app.doseLogs.count == before)
        let log = try #require(app.doseLogs.first { $0.id == logId })
        #expect(log.status == "late")
        #expect(app.editedDoses.contains(logId))
    }

    @Test func aDoseNotYetLoggedGetsOneLog() async throws {
        let (app, _) = try await model()
        let row = try #require(app.todayRows().first { $0.log == nil })
        let before = app.doseLogs.count
        #expect(await app.markTaken([row]))
        #expect(app.doseLogs.count == before + 1)
        #expect(app.todayRows().first { $0.id == row.id }?.log != nil)
    }

    @Test func stoppingAMedicineTakesItOffToday() async throws {
        let (app, keppra) = try await model()
        let medication = try #require(app.medication(keppra))
        #expect(
            await app.applyChange(
                before: medication, next: .init(regimen: medication.regimen), type: "stopped",
                effectiveAtMs: app.currentMs, note: "") == nil)
        #expect(app.medication(keppra)?.active == false)
        #expect(app.todayRows().allSatisfy { $0.medicationId != keppra })
        // Its history stays.
        #expect(app.changes(of: keppra).first?.type == "stopped")
    }

    @Test func aChangeInTheFutureIsRefused() async throws {
        let (app, keppra) = try await model()
        let medication = try #require(app.medication(keppra))
        var regimen = medication.regimen
        regimen.slotDoses["08:00"] = 600
        let problem = await app.applyChange(
            before: medication, next: .init(regimen: regimen), type: "changed",
            effectiveAtMs: app.currentMs + 86_400_000, note: "")
        #expect(problem == AuraAppModel.text(.future))
        #expect(app.medication(keppra)?.regimen.slotDoses["08:00"] == 500)
    }

    @Test func aDifferentMedicineStopsTheOldAndStartsANewOne() async throws {
        let (app, keppra) = try await model()
        let medication = try #require(app.medication(keppra))
        var regimen = medication.regimen
        regimen.name = "Fakeone"
        #expect(await app.replaceWithNew(before: medication, next: .init(regimen: regimen)) == nil)
        #expect(app.medication(keppra)?.active == false)
        #expect(app.medications.contains { $0.name == "Fakeone" && $0.active })
    }

    @Test func rescueMedicineAroundASeizureIsShown() async throws {
        let (app, _) = try await model()
        let buccolam = try #require(app.medications.first { $0.name == "Buccolam" })
        let start = app.currentMs - 3_600_000
        let seizure = try #require(
            SeizureRecord(
                id: "fake-seizure",
                fields: [
                    "phases": .object([
                        "start": PhaseMark(atMs: start, source: "timed").json,
                        "seizureEnd": PhaseMark(atMs: start + 120_000, source: "timed").json,
                    ])
                ]))
        #expect(await app.logExtra(buccolam, amount: 10, atMs: start + 300_000, note: ""))
        #expect(await app.logExtra(buccolam, amount: 5, atMs: start - 3_600_000, note: ""))
        let given = app.rescueGiven(for: seizure)
        #expect(given.count == 1)
        #expect(given.first?.afterStartSec == 300)
        #expect(given.first?.dose == 10)
    }
}

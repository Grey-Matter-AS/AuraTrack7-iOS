// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// People, settings, wellbeing and the EEG diary on the app model (N12). On the preview store with
/// fake people only.
@MainActor
struct AuraPeopleModelTests {
    private func model(seeded: Bool = false) async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: false)
        // The first load done (it reads the settings last), so it cannot overwrite what a test
        // writes.
        for _ in 0..<500 where app.patientId.isEmpty || app.revision == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        if seeded { _ = await app.seedPeoplePreview() }
        return app
    }

    @Test func theFirstPersonIsMadeAndPreviewsLeaveTheDeviceAlone() async throws {
        let app = try await model()
        #expect(app.patients.count == 1)
        #expect(!app.showsPeople)
        #expect(app.usesDevicePreferences == false)
        #expect(app.settings.string("theme") == "system")
        #expect(app.recordedBy == .carer)
        #expect(app.quickNoteLabels == ["Fell", "Cried Out", "Eyes Open", "Stiffened"])
    }

    @Test func switchingPeopleReloadsTheirRecords() async throws {
        let app = try await model(seeded: true)
        #expect(app.showsPeople)
        let sam = app.patientId
        #expect(!app.wellbeingEntries.isEmpty)
        let kim = try #require(app.patients.first { $0.id != sam })
        await app.switchPatient(to: kim.id)
        #expect(app.patientId == kim.id)
        #expect(app.wellbeingEntries.isEmpty)
        #expect(app.historyEntries.isEmpty)
        // Wellbeing was switched on for Sam only: a person's setting.
        #expect(app.wellbeingOn == false)
        await app.switchPatient(to: sam)
        #expect(app.wellbeingOn)
    }

    /// Each person has their own caregiver: set from the other person's page, it is theirs alone.
    @Test func aCaregiverBelongsToOnePerson() async throws {
        let app = try await model(seeded: true)
        let sam = app.patientId
        let kim = try #require(app.patients.first { $0.id != sam })
        #expect(await app.setSetting("carerName", .string("Robin Example"), for: kim.id))
        #expect(await app.settings(of: kim.id).string("carerName") == "Robin Example")
        #expect(app.settings.string("carerName") != "Robin Example")
        #expect(await app.settings(of: sam).string("carerName") != "Robin Example")
    }

    @Test func thePlanFollowsTheSettingsAndResets() async throws {
        let app = try await model()
        #expect(await app.setSetting("emergencyAlertMinutes", .int(3)))
        #expect(app.plan.alertMinutes == 3)
        #expect(app.controller?.plan.alertMinutes == 3)
        await app.resetPlan()
        #expect(app.plan.alertMinutes == 5)
        #expect(app.controller?.plan.alertMinutes == 5)
    }

    @Test func aBadValueIsRefused() async throws {
        let app = try await model()
        #expect(await app.setSetting("historyPageSize", .int(1000)) == false)
        #expect(app.pageSize == 20)
    }

    @Test func ownQuickNotesAndWhoRecords() async throws {
        let app = try await model()
        await app.setSetting("quickNoteLabels", .array([.string("Fell"), .string("Bit tongue")]))
        await app.setSetting("recordedBy", .string("self"))
        #expect(app.quickNoteLabels == ["Fell", "Bit tongue"])
        #expect(app.recordedBy == .person)
    }

    @Test func removingAPersonDeletesTheirRecords() async throws {
        let app = try await model(seeded: true)
        let sam = app.patientId
        let owned = await app.recordsOwned(by: sam)
        #expect(owned.seizures == 1)
        #expect(await app.removePatient(id: sam))
        #expect(app.patients.count == 1)
        #expect(app.patientId != sam)
        #expect(app.historyEntries.isEmpty)
        // The last person stays.
        #expect(await app.removePatient(id: app.patientId) == false)
    }

    @Test func theSeizureDuringTheSessionIsInTheDiary() async throws {
        let app = try await model(seeded: true)
        let session = try #require(app.activeEegSession)
        let items = app.eegItems(of: session.id)
        let reference = try #require(items.first { $0.kind == EegActivity.seizureReference })
        #expect(reference.durationSec == 75)
        // Reading ran until the seizure, then resting began and still runs.
        let reading = try #require(items.first { $0.activityCode == "activity.reading" })
        #expect(reading.endMs == reference.startMs)
        #expect(app.runningEegActivity(in: session.id)?.activityCode == "activity.resting")
        #expect(await app.endEegSession(session.id))
        #expect(app.activeEegSession == nil)
        #expect(
            app.eegItems(of: session.id).allSatisfy {
                $0.kind != EegActivity.activity || $0.endMs != nil
            })
    }

    @Test func aCheckInIsCleaned() async throws {
        let app = try await model(seeded: true)
        let before = app.wellbeingEntries.count
        let entry = WellbeingEntry(
            patientId: app.patientId, recordedAtMs: app.currentMs, dayKey: "",
            moodCode: "mood.calm", intensity: 1,
            factors: ["factor.stress": .number(0), "factor.sleep_hours": .number(6), "nope": .yes])
        #expect(await app.saveCheckIn(entry))
        #expect(app.wellbeingEntries.count == before + 1)
        let saved = try #require(app.wellbeingEntries.first)
        #expect(saved.factors == ["factor.sleep_hours": .number(6)])
        #expect(saved.dayKey == app.todayKey)
    }

    @Test func theBackupReminderIsNotDueRightAfterABackup() async throws {
        let app = try await model()
        await app.backupSaved()
        #expect(app.backupReminder.due == false)
        #expect(app.backupReminder.days == 0)
        await app.setSetting("backupReminderEnabled", .bool(false))
        #expect(app.backupReminder.due == false)
    }

    @Test func aBackupFileIsMade() async throws {
        let app = try await model(seeded: true)
        let url = try await app.makeBackup(passphrase: "fake passphrase")
        #expect(url.pathExtension == "atbak")
        let data = try Data(contentsOf: url)
        #expect(data.count > 100)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func theDoseCheckFlagsATypingSlip() {
        let before = Regimen(
            name: "Keppra", activeIngredient: "Levetiracetam", form: "form.tablet", dose: 600,
            unit: "mg", frequency: "BD", scheduledTimes: ["08:00", "20:00"],
            scheduledDays: [0, 1, 2, 3, 4, 5, 6])
        var next = before
        next.dose = 6000
        let flags = DoseCheck.check(before: before, next: next)
        #expect(!flags.isEmpty)
        #expect(flags.allSatisfy { $0.reason == .bigChange })
    }
}

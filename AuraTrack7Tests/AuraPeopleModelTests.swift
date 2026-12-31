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

    /// Just installed: no empty person is written; the app records for the reserved first person.
    private func firstLaunch() async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: false, firstLaunch: true)
        for _ in 0..<500 where app.patientId.isEmpty || app.revision == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    @Test func aFirstLaunchWritesNoEmptyPerson() async throws {
        let app = try await firstLaunch()
        #expect(app.patients.isEmpty)
        #expect(app.patientId == app.reservedPersonId)
        #expect(!app.holdsNoOne)
        // The wizard's person takes the reserved id.
        let id = await app.addPatient(Patient(name: "Sam Example"))
        #expect(id == app.reservedPersonId)
        #expect(app.patients.map(\.id) == [app.reservedPersonId])
    }

    @Test func aSeizureTimedBeforeSetUpGetsItsPerson() async throws {
        let app = try await firstLaunch()
        let store = try #require(app.recordStore)
        _ = try await store.create(
            type: SeizureRecordMapper.recordType,
            values: SeizureRecordMapper.manualFields(
                patientId: app.patientId, timeZone: "UTC", startMs: app.currentMs,
                phases: SeizurePhases(startMs: app.currentMs)))
        await app.householdChanged()
        #expect(app.patients.map(\.id) == [app.reservedPersonId])
        #expect(await store.recordsOwned(by: app.patientId).seizures == 1)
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

    /// Each person has their own emergency plan; the one shown and used is the chosen person's.
    @Test func eachPersonHasTheirOwnPlan() async throws {
        let app = try await model(seeded: true)
        let sam = app.patientId
        let kim = try #require(app.patients.first { $0.id != sam })
        #expect(await app.setSetting("emergencyAlertMinutes", .int(2)))
        #expect(app.plan.alertMinutes == 2)
        await app.switchPatient(to: kim.id)
        #expect(app.plan.alertMinutes == 5)
        #expect(app.controller?.plan.alertMinutes == 5)
        await app.switchPatient(to: sam)
        #expect(app.controller?.plan.alertMinutes == 2)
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
        #expect(app.quickNoteLabels == ["Fell", "Bit tongue"])
        // A caregiver's device: Advanced, recorded by a caregiver (care-circle.md rules 21, 22).
        #expect(!app.simpleRecording(for: app.patientId))
        await app.setSetting("selfPatient", .string(app.patientId))
        #expect(app.recordedBy == .person)
        #expect(app.simpleRecording(for: app.patientId))
        // The device's own choice wins over Automatic; what is stored stays `self`.
        await app.setSetting("recordingMode", .string("advanced"))
        #expect(!app.simpleRecording(for: app.patientId))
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
        // Screen Use ran until the seizure; Went to Bed, a moment, has no end.
        let screen = try #require(items.first { $0.activityCode == "activity.screen_use" })
        #expect(screen.endMs == reference.startMs)
        let bed = try #require(items.first { $0.activityCode == "activity.went_to_bed" })
        #expect(bed.endMs == nil && app.isEegMoment(bed))
        #expect(items.contains { $0.kind == EegActivity.event && $0.eventButton == true })
        #expect(
            app.openEegEntries(in: session.id).map(\.activityCode) == ["activity.sitting_resting"])
        #expect(await app.endEegSession(session.id))
        #expect(app.activeEegSession == nil)
        #expect(app.openEegEntries(in: session.id).isEmpty)
        #expect(app.eegItems(of: session.id).first { $0.id == bed.id }?.endMs == nil)
    }

    @Test func aForgottenEntryIsAddedInItsPlaceAndEndsOnlyWhenTold() async throws {
        let app = try await model(seeded: true)
        let session = try #require(app.activeEegSession)
        let open = app.openEegEntries(in: session.id)
        // Brushing Teeth, forgotten, added at its own earlier time with 5 minutes.
        let earlier = session.startMs + 3 * 60_000
        #expect(
            await app.addEegEntry(
                EegDiary.withLength(
                    EegActivity(
                        patientId: app.patientId, sessionId: session.id,
                        activityCode: "activity.brushing_teeth", startMs: earlier),
                    seconds: 300)))
        #expect(app.openEegEntries(in: session.id) == open)
        let items = app.eegItems(of: session.id).sorted { $0.startMs < $1.startMs }
        let teeth = try #require(items.first { $0.activityCode == "activity.brushing_teeth" })
        #expect(teeth.durationSec == 300 && teeth.endMs == earlier + 300_000)
        // Walking now, told to end what was going.
        #expect(
            await app.addEegEntry(
                EegActivity(
                    patientId: app.patientId, sessionId: session.id,
                    activityCode: "activity.walking", startMs: app.currentMs),
                ending: open))
        #expect(
            app.openEegEntries(in: session.id).map(\.activityCode) == ["activity.walking"])
    }

    @Test func aCheckInIsCleaned() async throws {
        let app = try await model(seeded: true)
        let before = app.wellbeingEntries.count
        let entry = WellbeingEntry(
            patientId: app.patientId, recordedAtMs: app.currentMs, dayKey: "",
            moodCode: "mood.scale.unpleasant",
            feelings: ["feeling.low", "feeling.anxious", "feeling.low", "nope"],
            factors: [
                "factor.stress": .number(0), "factor.sleep_hours": .number(4),
                "factor.alcohol": .yes, "nope": .yes,
            ])
        #expect(await app.saveCheckIn(entry))
        #expect(app.wellbeingEntries.count == before + 1)
        let saved = try #require(app.wellbeingEntries.first)
        #expect(saved.factors == ["factor.sleep_hours": .number(4), "factor.alcohol": .yes])
        #expect(saved.feelings == ["feeling.anxious", "feeling.low"])
        #expect(saved.dayKey == app.todayKey)
    }

    @Test func theMenstrualCycleIsAskedOnlyOfThePersonWhoTracksIt() async throws {
        let app = try await model(seeded: true)
        // The audit seed turns it on for Sam.
        #expect(app.askedFactors.contains { $0.code == WellbeingFactor.periodToday })
        let kim = try #require(app.patients.first { $0.id != app.patientId })
        await app.switchPatient(to: kim.id)
        #expect(!app.tracksMenstrualCycle)
        #expect(!app.askedFactors.contains { $0.group == WellbeingFactor.menstrualGroup })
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

// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import AuraSync
    import SwiftUI

    extension AuraAppModel {
        /// Two people, wellbeing and the EEG diary on, three check-ins, a running EEG session with
        /// an activity and a seizure during it. All fake, for previews and the audit. Returns the
        /// session's id.
        @discardableResult
        func seedPeoplePreview(showWhatsNew: Bool = false) async -> String? {
            guard let store = recordStore, var sam = patient else { return nil }
            let minute: Int64 = 60_000
            let now = currentMs
            sam.name = "Sam Example"
            sam.emergencyContact = "Alex Example"
            sam.emergencyPhone = "555 0100"
            _ = await updatePatient(sam)
            _ = await addPatient(
                Patient(name: "Kim Example", color: PatientColor.all[1].hex))
            await setSetting("wellbeingEnabled", .bool(true))
            await setSetting("eegEnabled", .bool(true))
            if !showWhatsNew { await setSetting("whatsNewSeen", .string(AuraVersion.current)) }
            await setSetting("trackMenstrualCycle", .bool(true))
            for (daysAgo, mood, feelings, stress) in [
                (0, "mood.scale.slightly_pleasant", ["feeling.calm"], 1.0),
                (1, "mood.scale.unpleasant", ["feeling.anxious", "feeling.low"], 3),
                (2, "mood.scale.pleasant", ["feeling.happy"], 2),
            ] {
                let at = now - Int64(daysAgo) * 1440 * minute - 60 * minute
                _ = try? await store.saveWellbeing(
                    WellbeingEntry(
                        patientId: patientId, recordedAtMs: at,
                        dayKey: LocalDates.dateKey(ms: at, zone: .current), moodCode: mood,
                        feelings: feelings,
                        factors: [
                            "factor.stress": .number(stress), "factor.sleep_hours": .number(7.5),
                        ], notes: daysAgo == 1 ? "Fake note for the audit." : ""))
            }
            let sessionId = try? await store.startEegSession(
                EegSession(
                    patientId: patientId, startMs: now - 120 * minute, durationPreset: "24h",
                    title: "Ward EEG"))
            if let sessionId {
                _ = try? await store.addEegEntry(
                    EegActivity(
                        patientId: patientId, sessionId: sessionId,
                        activityCode: "activity.went_to_bed", startMs: now - 115 * minute))
                _ = try? await store.addEegEntry(
                    EegActivity(
                        patientId: patientId, sessionId: sessionId,
                        activityCode: "activity.eating_drinking", startMs: now - 100 * minute,
                        endMs: now - 80 * minute))
                _ = try? await store.addEegEntry(
                    EegActivity(
                        patientId: patientId, sessionId: sessionId,
                        activityCode: "activity.screen_use", startMs: now - 90 * minute))
                _ = try? await store.addEegEntry(
                    EegActivity(
                        patientId: patientId, sessionId: sessionId, kind: EegActivity.event,
                        startMs: now - 45 * minute, eventButton: true))
                let start = now - 30 * minute
                _ = try? await store.create(
                    type: SeizureRecordMapper.recordType,
                    values: SeizureRecordMapper.manualFields(
                        patientId: patientId, timeZone: "UTC", startMs: start,
                        phases: SeizurePhases(startMs: start, seizureEndMs: start + 75_000)))
                // As when a recording ends: the sweep ties the seizure and ends Screen Use.
                _ = try? await store.sweepEegLinks(
                    nowMs: now - 25 * minute, momentCodes: eegMomentCodes)
                _ = try? await store.addEegEntry(
                    EegActivity(
                        patientId: patientId, sessionId: sessionId,
                        activityCode: "activity.sitting_resting", startMs: now - 20 * minute))
            }
            await refresh()
            return sessionId
        }

        /// Keppra with today's 08:00 dose marked missed (the check-in fills in Missed Medication
        /// from it), or, for the EEG session, an evening dose taken during the session. Fake.
        func seedDosesPreview(eegSession: Bool) async {
            guard let store = recordStore, let keppra = await seedMedicinePreview() else { return }
            let now = currentMs
            let log =
                eegSession
                ? DoseLog(
                    patientId: patientId, medicationId: keppra, scheduledTime: "20:00",
                    scheduledDay: todayKey, takenAtMs: now - 60 * 60_000, status: "taken",
                    doseSnapshot: 750, unitSnapshot: "mg")
                : DoseLog(
                    patientId: patientId, medicationId: keppra, scheduledTime: "08:00",
                    scheduledDay: todayKey, takenAtMs: now, status: "missed",
                    doseSnapshot: 500, unitSnapshot: "mg")
            _ = try? await store.logDoses([log])
            await refresh()
        }

        /// Two fake questions for the doctor, one of them ticked off.
        func seedQuestionsPreview() async {
            await addDoctorQuestion("Is it all right to drive again after a year without seizures?")
            await addDoctorQuestion("Could the evening dose be moved earlier?")
            if let first = doctorQuestions.first(where: { $0.text.hasPrefix("Could") }) {
                await setDoctorQuestion(first.id, answered: true)
            }
        }

        /// Every part of the emergency plan written, three contacts and the review date. Fake.
        func seedPlanPreview() async {
            await setSetting(
                "planFirstAid",
                .string(
                    "Stay with Sam and time the seizure. Move hard things away and put something "
                        + "soft under the head. Once the jerking stops, turn Sam on the side."))
            await setSetting(
                "planRescueInstructions",
                .string("Buccolam 10 mg into the cheek after 5 minutes, once only."))
            await setSetting(
                "planCallWhen",
                .string("The seizure goes on for 5 minutes, or Sam is hurt or does not wake."))
            await setSetting("planReviewedOn", .string(todayKey))
            await setSetting(
                "planContacts",
                .array([
                    EmergencyPlanContent.Contact(name: "Alex Example", phone: "555 0100").json,
                    EmergencyPlanContent.Contact(name: "Robin Example", phone: "555 0101").json,
                    EmergencyPlanContent.Contact(name: "Dr Example", phone: "555 0102").json,
                ]))
            await refresh()
        }
    }

    /// The N12 screens on fake people, for the audit.
    struct AuraPeopleAuditScreen: View {
        let screen: AuraScreen
        @State private var model = AuraAppModel.preview(seeded: false)
        @State private var sessionId: String?
        @State private var backupFile: URL?
        @State private var ready = false

        var body: some View {
            Group {
                if !ready {
                    ProgressView()
                } else if screen == .homeCards || screen == .homeTrip {
                    AuraMainView(model: model)
                } else if screen == .setUp {
                    AuraSetUpWizard(model: model, mode: .first) {}
                } else {
                    NavigationStack { content }
                }
            }
            .task {
                for _ in 0..<300 where model.patientId.isEmpty {
                    try? await Task.sleep(for: .milliseconds(10))
                }
                sessionId = await model.seedPeoplePreview(showWhatsNew: screen == .homeCards)
                if screen == .emergencyPlan || screen == .travelCard {
                    await model.seedPlanPreview()
                }
                if screen == .trips || screen == .tripForm || screen == .homeTrip {
                    await model.seedTripsPreview()
                }
                if screen == .checkIn || screen == .eegSession {
                    await model.seedDosesPreview(eegSession: screen == .eegSession)
                }
                if screen == .reports || screen == .doctorQuestions {
                    await model.seedQuestionsPreview()
                }
                if screen == .householdMember || screen == .carePerson {
                    _ = await model.household?.create(
                        name: "Test iPhone", choices: HouseholdChoices())
                }
                // A member that has said who uses it (Sam, on their own device).
                if screen == .householdMember {
                    _ = await model.household?.useThisDevice(for: model.patientId)
                }
                if screen == .restore {
                    backupFile = try? await model.makeBackup(passphrase: "fake passphrase 123")
                }
                ready = true
            }
        }

        @ViewBuilder private var content: some View {
            switch screen {
            case .people: AuraPeopleView(model: model)
            case .personForm: AuraPersonForm(model: model, person: model.patient)
            case .settings: AuraSettingsView(model: model)
            case .wellbeing: AuraWellbeingView(model: model)
            case .checkIn: AuraCheckInForm(model: model, entry: nil)
            case .wellbeingOverview: AuraWellbeingOverviewView(model: model)
            case .eegDiary: AuraEegDiaryView(model: model)
            case .eegSession: AuraEegSessionView(model: model, sessionId: sessionId ?? "")
            case .help: AuraHelpView()
            case .about: AuraAboutView()
            case .permissions: AuraPermissionsView(model: model)
            case .emergencyPlan: AuraPlanSettings(model: model)
            case .travelCard: AuraTravelCardView(model: model, choosesForYou: false)
            case .reports: AuraReportsView(model: model)
            case .doctorQuestions: AuraDoctorQuestionsView(model: model)
            case .restore: AuraRestoreView(model: model, file: backupFile)
            case .importCSV: AuraImportView(model: model)
            case .autoBackup: AuraAutoBackupView(model: model)
            case .clearAll: AuraClearAllView(model: model)
            case .trips: AuraTripsView(model: model)
            case .tripForm: AuraTripForm(model: model, trip: model.trips.first)
            case .carePerson: AuraPersonForm(model: model, person: model.patient)
            case .household, .householdMember:
                if let household = model.household {
                    AuraHouseholdView(model: model, household: household)
                }
            default: EmptyView()
            }
        }
    }

    #Preview("People and modules on Home") {
        AuraPeopleAuditScreen(screen: .homeCards)
    }

    #Preview("Set-up wizard") {
        AuraPeopleAuditScreen(screen: .setUp)
    }

    #Preview("Settings") {
        AuraPeopleAuditScreen(screen: .settings)
    }
#endif

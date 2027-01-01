// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import Testing

@testable import AuraRules

/// Edge cases the vectors did not reach (the 2027-01-01 test round): window boundaries, clocks
/// that jump, taps twice, the event limit, and supply arithmetic that must never divide by zero.
struct EdgeCaseTests {
    private let plan = EmergencyPlan()
    private let t0: Int64 = 1_800_000_000_000

    private func start(_ at: Int64, id: String = "start") -> RecordingEvent {
        RecordingEvent(
            id: id, atMs: at,
            kind: .start(seizureId: "s", patientId: "p", recordedBy: .carer, timeZone: "UTC"))
    }

    // MARK: The alert, counted from Start (D-19, rules.md)

    @Test(arguments: [
        (0, AlertState.recording), (239, .recording), (240, .warning), (299, .warning),
        (300, .alert), (719, .alert), (720, .autoStop), (100_000, .autoStop),
    ])
    func theAlertStateAtEachBoundary(elapsed: Int, expected: AlertState) {
        #expect(plan.state(elapsedSec: elapsed) == expected)
    }

    @Test func theAlertSettingsAreClampedNeverUnsafe() {
        let low = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: 0))
        #expect(low.alertMinutes == 1 && low.warnSec == 0)
        let high = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: 99))
        // Never later than the 12-minute stop.
        #expect(high.alertSec < EmergencyPlan.autoStopSec)
        let negative = EmergencyPlan(EmergencySettings(clusterMinCount: -5))
        #expect(negative.clusterMinCount == 2)
    }

    @Test func anAuraCountsTowardsTheAlert() throws {
        var session = try #require(RecordingEngine.reduce(nil, start(t0)))
        session = try #require(
            RecordingEngine.reduce(
                session, RecordingEvent(id: "a", atMs: t0 + 200_000, kind: .endAura(late: false))))
        let view = RecordingEngine.derive(session, nowMs: t0 + 300_000, plan: plan)
        #expect(view.stage == .seizure && view.alert == .alert)
    }

    // MARK: Clusters: 3 in one 8-minute window, both ends inclusive

    @Test func threeStartsExactlyEightMinutesApartAreACluster() {
        let w = plan.clusterWindowMs
        #expect(Cluster.counts(startsMs: [t0, t0 + w / 2, t0 + w], plan: plan) == [3, 3, 3])
    }

    @Test func oneMillisecondPastTheWindowIsNotACluster() {
        let w = plan.clusterWindowMs
        let counts = Cluster.counts(startsMs: [t0, t0 + w / 2, t0 + w + 1], plan: plan)
        #expect(Cluster.inCluster(counts: counts, plan: plan) == [false, false, false])
    }

    @Test func theWarningAtStartIgnoresStartsInTheFuture() {
        // A synced seizure whose clock was ahead must not make a cluster warning now.
        let (count, warn) = Cluster.warningAtStart(
            nowMs: t0, previousStartsMs: [t0 - 60_000, t0 + 60_000], plan: plan)
        #expect(count == 2 && !warn)
    }

    @Test func theWarningAtStartCountsTheWindowEdge() {
        let (count, warn) = Cluster.warningAtStart(
            nowMs: t0, previousStartsMs: [t0 - plan.clusterWindowMs, t0 - 1], plan: plan)
        #expect(count == 3 && warn)
    }

    @Test func sameStartTimesAreEachCounted() {
        #expect(Cluster.counts(startsMs: [t0, t0, t0], plan: plan) == [3, 3, 3])
    }

    // MARK: The recording engine

    @Test func aTapStampedBeforeStartNeverEndsBeforeStart() throws {
        // The phone's clock jumped back between Start and the tap.
        var session = try #require(RecordingEngine.reduce(nil, start(t0)))
        session = try #require(
            RecordingEngine.reduce(
                session, RecordingEvent(id: "e", atMs: t0 - 30_000, kind: .endSeizure(late: false))
            ))
        #expect(session.seizureEndMs == t0)
    }

    @Test func aTapOutOfOrderNeverGoesBackInTime() throws {
        var session = try #require(RecordingEngine.reduce(nil, start(t0)))
        session = try #require(
            RecordingEngine.reduce(
                session, RecordingEvent(id: "a", atMs: t0 + 60_000, kind: .endAura(late: false))))
        session = try #require(
            RecordingEngine.reduce(
                session, RecordingEvent(id: "e", atMs: t0 + 10_000, kind: .endSeizure(late: false))
            ))
        #expect(try #require(session.seizureEndMs) >= session.auraEndMs ?? 0)
    }

    @Test func theSameEventTwiceChangesNothing() throws {
        let end = RecordingEvent(id: "e", atMs: t0 + 30_000, kind: .endSeizure(late: false))
        let once = RecordingEngine.replay([start(t0), end])
        let twice = RecordingEngine.replay([start(t0), end, end])
        #expect(once == twice)
    }

    @Test func aSecondStartIsIgnored() throws {
        let session = RecordingEngine.replay([start(t0), start(t0 + 5_000, id: "start2")])
        #expect(session?.startMs == t0)
    }

    @Test func nothingHappensAfterTheRecordingHasEnded() throws {
        let events = [
            start(t0), RecordingEvent(id: "b", atMs: t0 + 60_000, kind: .backToNormal(late: false)),
            RecordingEvent(id: "c", atMs: t0 + 70_000, kind: .cancel),
            RecordingEvent(id: "n", atMs: t0 + 80_000, kind: .quickNote(label: "x")),
        ]
        let session = try #require(RecordingEngine.replay(events))
        #expect(session.status == .finished && session.quickNotes.isEmpty)
    }

    @Test func theEventLimitKeepsTheRecordingSafe() throws {
        var events = [start(t0)]
        for i in 0..<(RecordingEngine.maxEvents + 50) {
            events.append(
                RecordingEvent(id: "n\(i)", atMs: t0 + Int64(i), kind: .quickNote(label: "n")))
        }
        events.append(
            RecordingEvent(id: "end", atMs: t0 + 90_000, kind: .endSeizure(late: false)))
        let session = try #require(RecordingEngine.replay(events))
        #expect(session.quickNotes.count <= RecordingEngine.maxNotes)
        #expect(session.appliedIds.count <= RecordingEngine.maxEvents)
    }

    @Test func settleEndsExactlyAtTwelveMinutesAndNotBefore() throws {
        let session = try #require(RecordingEngine.reduce(nil, start(t0)))
        let limit = t0 + Int64(EmergencyPlan.autoStopSec) * 1000
        #expect(RecordingEngine.settle(session, nowMs: limit - 1, eventId: "x").status == .running)
        let settled = RecordingEngine.settle(session, nowMs: limit, eventId: "x")
        #expect(settled.status == .finished && settled.autoStopped && settled.endedAtMs == limit)
        // Found a day later: still ends at Start + 12 minutes, not at the moment it was found.
        let late = RecordingEngine.settle(session, nowMs: limit + 86_400_000, eventId: "y")
        #expect(late.endedAtMs == limit)
    }

    @Test func settleLeavesARecordingInRecoveryAlone() throws {
        var session = try #require(RecordingEngine.reduce(nil, start(t0)))
        session = try #require(
            RecordingEngine.reduce(
                session, RecordingEvent(id: "e", atMs: t0 + 60_000, kind: .endSeizure(late: false)))
        )
        let later = RecordingEngine.settle(session, nowMs: t0 + 3_600_000, eventId: "x")
        #expect(later == session)
        #expect(
            RecordingEngine.derive(later, nowMs: t0 + 3_600_000, plan: plan).alert == .recording)
    }

    @Test func theTimerNeverShowsANegativeTime() throws {
        let session = try #require(RecordingEngine.reduce(nil, start(t0)))
        let view = RecordingEngine.derive(session, nowMs: t0 - 90_000, plan: plan)
        #expect(view.elapsedSec == 0 && view.stageSec == 0)
    }

    // MARK: The scheduled alerts

    @Test func alertsAlreadyPastAreNotScheduled() {
        // A recording found after 6 minutes: only the 12-minute stop is still ahead.
        let alerts = AlertSchedule.make(startMs: t0, plan: plan, nowMs: t0 + 360_000)
        #expect(alerts.map(\.kind) == [.autoStop])
        #expect(AlertSchedule.make(startMs: t0, plan: plan, nowMs: t0 + 720_000).isEmpty)
    }

    @Test func aOneMinuteAlertHasNoWarningBeforeIt() {
        let plan = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: 1))
        let alerts = AlertSchedule.make(startMs: t0, plan: plan, nowMs: t0)
        #expect(alerts.map(\.kind) == [.alert, .autoStop])
    }

    // MARK: Supply arithmetic

    private func regimen(
        frequency: String = "BD", times: [String] = ["08:00", "20:00"], dose: Double? = 500,
        unit: String = "mg", days: [Int] = [], slotUnits: [String: String] = [:]
    ) -> Regimen {
        Regimen(
            name: "Fake", dose: dose, unit: unit, slotUnits: slotUnits, frequency: frequency,
            scheduledTimes: times, scheduledDays: days)
    }

    @Test func whenNeededHasNoDailyUseAndNoDaysLeft() {
        #expect(SupplyRules.dailyUse(regimen(frequency: "PRN", times: [])) == nil)
        #expect(SupplyRules.daysLeft(amount: 1000, regimen: regimen(frequency: "PRN")) == nil)
    }

    @Test func noDoseOrNoTimesNeverDividesByZero() {
        #expect(SupplyRules.daysLeft(amount: 1000, regimen: regimen(dose: nil)) == nil)
        #expect(SupplyRules.daysLeft(amount: 1000, regimen: regimen(times: [])) == nil)
        #expect(SupplyRules.daysLeft(amount: 1000, regimen: regimen(dose: 0)) == nil)
    }

    @Test func anUnknownUnitGivesNoDaysRatherThanAWrongNumber() {
        #expect(SupplyRules.dailyUse(regimen(unit: "tablet")) == nil)
    }

    @Test func aSlotInAnotherMeasureIsLeftOutNotMixed() {
        // 500 mg in the morning and 5 ml in the evening: only the mg count for an mg supply.
        let mixed = regimen(slotUnits: ["20:00": "ml"])
        #expect(SupplyRules.dailyUse(mixed) == 500)
    }

    @Test func dosesOnSomeDaysOnlyAreSpreadOverTheWeek() throws {
        let weekdays = regimen(times: ["08:00"], dose: 700, days: [1, 2, 3, 4, 5])
        #expect(try #require(SupplyRules.dailyUse(weekdays)) == 500)
        // Duplicate days count once.
        let twice = regimen(times: ["08:00"], dose: 700, days: [1, 1, 2, 3, 4, 5])
        #expect(SupplyRules.dailyUse(twice) == SupplyRules.dailyUse(weekdays))
    }

    @Test func daysLeftRoundsDownAndNeverGoesBelowZero() {
        let bd = regimen()  // 1000 mg a day
        #expect(SupplyRules.daysLeft(amount: 2999.9, regimen: bd) == 2)
        #expect(SupplyRules.daysLeft(amount: 3000, regimen: bd) == 3)
        #expect(SupplyRules.daysLeft(amount: -500, regimen: bd) == 0)
    }

    @Test func theReminderIsAtNineOnTheRightDayAcrossTheClockChange() throws {
        // Oslo, the spring change on 2027-03-28: 10 days left, remind at 3 → 7 days from now.
        let zone = try #require(TimeZone(identifier: "Europe/Oslo"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let now = try #require(
            calendar.date(from: DateComponents(year: 2027, month: 3, day: 24, hour: 22)))
        let state = SupplyRules.State(
            amount: 10_000, measure: .mass, pieces: nil, piece: nil, strength: nil,
            strengthUnit: nil, daysLeft: 10, notCounted: 0)
        let at = try #require(
            SupplyRules.reminderAt(
                state, reminderDays: 3, nowMs: Int64(now.timeIntervalSince1970 * 1000), zone: zone))
        let date = Date(timeIntervalSince1970: Double(at) / 1000)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        #expect(parts == DateComponents(year: 2027, month: 3, day: 31, hour: 9, minute: 0))
    }
}

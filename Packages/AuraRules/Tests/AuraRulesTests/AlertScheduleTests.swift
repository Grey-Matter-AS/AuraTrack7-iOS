// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Testing

@testable import AuraRules

struct AlertScheduleTests {
    @Test func theDefaultPlanSchedulesFourFiveAndTwelveMinutes() {
        let alerts = AlertSchedule.make(startMs: 0, plan: EmergencyPlan(), nowMs: 0)
        #expect(alerts.map(\.fireAtMs) == [240_000, 300_000, 720_000])
        #expect(alerts.map(\.kind) == [.warning, .alert, .autoStop])
    }

    @Test func onlyWhatIsStillAheadIsScheduled() {
        let alerts = AlertSchedule.make(startMs: 0, plan: EmergencyPlan(), nowMs: 250_000)
        #expect(alerts.map(\.kind) == [.alert, .autoStop])
    }

    @Test func aOneMinuteAlertHasNoSeparateWarning() {
        let plan = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: 1))
        #expect(
            AlertSchedule.make(startMs: 0, plan: plan, nowMs: 0).map(\.kind) == [.alert, .autoStop])
    }

    @Test func theAlertIsAlwaysBeforeTheAutoStop() {
        for minutes in 1...11 {
            let plan = EmergencyPlan(EmergencySettings(emergencyAlertMinutes: minutes))
            let alerts = AlertSchedule.make(startMs: 0, plan: plan, nowMs: 0)
            #expect(alerts == alerts.sorted { $0.fireAtMs < $1.fireAtMs })
        }
    }
}

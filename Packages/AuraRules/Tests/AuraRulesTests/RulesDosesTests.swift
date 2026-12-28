// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// rules-doses.json: dose status, which day a log belongs to, scheduled and missed doses.
struct RulesDosesTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("rules-doses").count == 21) }

    @Test(arguments: Vectors.cases("rules-doses"))
    func vector(_ item: VectorCase) throws {
        let id = item.id
        let zone = Vectors.zone(item.input["timeZone"]?.stringValue)
        let medications = (item.input["medications"]?.arrayValue ?? []).map {
            Medication(json: $0, zone: zone)
        }
        let changes = (item.input["changes"]?.arrayValue ?? []).map {
            MedicationChange(json: $0, zone: zone)
        }
        switch item.input["op"]?.stringValue {
        case "status":
            let day = try #require(item.input["day"]?.stringValue)
            let time = try #require(item.input["scheduledTime"]?.stringValue)
            let slot = try #require(LocalDates.instant(day: day, time: time, zone: zone))
            let logged = item.input["loggedAt"]?.stringValue.map { Vectors.instant($0, zone: zone) }
            #expect(
                DoseRules.status(slotMs: slot, loggedAtMs: logged).rawValue
                    == item.expected["status"]?.stringValue, "\(id)")
        case "slotDay":
            let takenText = try #require(item.input["takenAt"]?.stringValue)
            let time = try #require(item.input["scheduledTime"]?.stringValue)
            let taken = Vectors.instant(takenText, zone: zone)
            #expect(
                DoseRules.slotDay(scheduledTime: time, takenAtMs: taken, zone: zone)
                    == item.expected["day"]?.stringValue, "\(id)")
        case "scheduled":
            let day = try #require(item.input["day"]?.stringValue)
            let doses = DoseRules.scheduled(
                day: day, medications: medications,
                changes: changes, zone: zone)
            let expected = (item.expected["doses"]?.arrayValue ?? []).map {
                "\($0["time"]?.stringValue ?? "")=\($0["dose"]?.doubleValue ?? -1)"
            }
            #expect(doses.map { "\($0.time)=\($0.dose ?? -1)" } == expected, "\(id)")
        default:
            let logs = (item.input["logs"]?.arrayValue ?? []).map {
                DoseLog(
                    medicationId: $0["medicationId"]?.stringValue ?? "",
                    scheduledTime: $0["scheduledTime"]?.stringValue ?? "",
                    takenAtMs: Vectors.instant($0["takenAt"]?.stringValue ?? "", zone: zone))
            }
            let nowText = try #require(item.input["now"]?.stringValue)
            let drafts = DoseRules.planMissed(
                nowMs: Vectors.instant(nowText, zone: zone),
                medications: medications, changes: changes, logs: logs,
                assume: item.input["assume"]?.boolValue ?? false,
                assumeSince: item.input["assumeSince"]?.stringValue, zone: zone)
            let expected = (item.expected["drafts"]?.arrayValue ?? []).map {
                "\($0["date"]?.stringValue ?? "") \($0["scheduledTime"]?.stringValue ?? "") \($0["status"]?.stringValue ?? "")"
            }
            #expect(
                drafts.map { "\($0.day) \($0.scheduledTime) \($0.status.rawValue)" } == expected,
                "\(id)")
        }
    }
}

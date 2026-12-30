// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraRules

/// The settings, backup reminder, wellbeing and EEG diary vectors (docs/spec/rules.md; the files
/// `settings.json`, `wellbeing.json` and `eeg.json`).
@Suite struct PersonVectorTests {
    static let settings = Vectors.cases("settings")
    static let wellbeing = Vectors.cases("wellbeing")
    static let eeg = Vectors.cases("eeg")

    @Test func theFilesHaveCases() {
        #expect(Self.settings.count >= 28)
        #expect(Self.wellbeing.count >= 14)
        #expect(Self.eeg.count >= 17)
    }

    // MARK: Settings and the backup reminder

    @Test(arguments: settings)
    func settingsCase(_ vector: VectorCase) {
        let input = vector.input
        let expected = vector.expected
        let id = vector.id
        let records = (input["records"]?.arrayValue ?? []).map { json in
            SettingRecord(
                id: json["id"]?.stringValue ?? "", patientId: json["patientId"]?.stringValue ?? "",
                deviceId: json["deviceId"]?.stringValue ?? "",
                scope: json["scope"]?.stringValue ?? "", key: json["key"]?.stringValue ?? "",
                value: Self.aura(json["value"] ?? .null), order: json["order"]?.stringValue ?? "")
        }
        let patientId = input["patientId"]?.stringValue ?? ""
        let deviceId = input["deviceId"]?.stringValue ?? ""
        switch input["op"]?.stringValue {
        case "resolve":
            let resolved = Settings.resolve(records, patientId: patientId, deviceId: deviceId)
            for (key, want) in expected.objectValue ?? [:] {
                if key == "plan" {
                    let plan = resolved.plan
                    #expect(plan.alertMinutes == want["alertMinutes"]?.intValue, "\(id) plan")
                    #expect(plan.clusterMinCount == want["clusterMinCount"]?.intValue, "\(id)")
                    #expect(
                        plan.clusterWindowMinutes == want["clusterWindowMinutes"]?.intValue,
                        "\(id)")
                } else if want.isNull {
                    #expect(resolved.values[key] == nil, "\(id) \(key) is not read")
                } else {
                    #expect(resolved.values[key] == Self.aura(want), "\(id) \(key)")
                }
            }
        case "emergencyNumber":
            let content = EmergencyPlanContent(emergencyNumber: input["stored"]?.stringValue ?? "")
            let result = content.number(region: input["region"]?.stringValue)
            #expect(result.number == expected["number"]?.stringValue, "\(id)")
            #expect(result.fromRegion == expected["fromRegion"]?.boolValue, "\(id) fromRegion")
        case "holder":
            let holder = Settings.holder(
                records, key: input["key"]?.stringValue ?? "", patientId: patientId,
                deviceId: deviceId)
            #expect(holder?.id == expected["holder"]?.stringValue, "\(id)")
        case "backup":
            func ms(_ key: String) -> Int64 { Int64(input[key]?.doubleValue ?? 0) }
            let state = BackupReminder.state(
                nowMs: ms("nowMs"), enabled: input["enabled"]?.boolValue ?? false,
                intervalDays: input["intervalDays"]?.intValue ?? 0,
                lastBackupMs: ms("lastBackupMs"),
                snoozedUntilMs: ms("snoozedUntilMs"), firstUseMs: ms("firstUseMs"))
            #expect(state.due == expected["due"]?.boolValue, "\(id) due")
            #expect(state.days == expected["days"]?.intValue, "\(id) days")
        default:
            Issue.record("\(id): unknown op")
        }
    }

    // MARK: Wellbeing

    @Test(arguments: wellbeing)
    func wellbeingCase(_ vector: VectorCase) {
        let input = vector.input
        let expected = vector.expected
        let zone = Vectors.zone(input["timeZone"]?.stringValue)
        let id = vector.id
        let entries = (input["entries"]?.arrayValue ?? []).map { json in
            WellbeingEntry(
                id: json["id"]?.stringValue ?? "", patientId: json["patientId"]?.stringValue ?? "",
                recordedAtMs: Vectors.instant(json["recordedAt"]?.stringValue ?? "", zone: zone),
                dayKey: json["dayKey"]?.stringValue ?? "",
                moodCode: json["moodCode"]?.stringValue ?? "",
                feelings: (json["feelings"]?.arrayValue ?? []).compactMap(\.stringValue),
                factors: Self.answers(json["factors"]))
        }
        let defs = (input["defs"]?.arrayValue ?? []).compactMap(Self.factor)
        let now = input["now"]?.stringValue.map { Vectors.instant($0, zone: zone) } ?? 0
        switch input["op"]?.stringValue {
        case "factors":
            let own = (input["own"]?.arrayValue ?? []).compactMap(Self.factor)
            let usual = (input["usual"]?.arrayValue ?? []).compactMap(Self.factor)
            let want = (expected["factors"]?.arrayValue ?? []).compactMap(Self.factor)
            #expect(Wellbeing.factors(own: own, usual: usual) == want, "\(id)")
        case "clean":
            let cleaned = Wellbeing.clean(defs, Self.answers(input["raw"]))
            #expect(cleaned == Self.answers(expected["factors"]), "\(id)")
        case "reminderDue":
            let due = Wellbeing.reminderDue(
                nowMs: now, time: input["time"]?.stringValue ?? "", entries: entries, zone: zone)
            #expect(due == expected["due"]?.boolValue, "\(id)")
        case "reminderTimes":
            let times = Wellbeing.reminderTimes(
                nowMs: now, time: input["time"]?.stringValue ?? "", entries: entries, zone: zone,
                days: input["days"]?.intValue ?? 7)
            let want = (expected["times"]?.arrayValue ?? []).compactMap(\.stringValue).map {
                Vectors.instant($0, zone: zone)
            }
            #expect(times == want, "\(id)")
        case "scaleCounts", "feelingCounts":
            let counts =
                (input["op"]?.stringValue == "scaleCounts"
                ? Wellbeing.scaleCounts(entries, catalogue: Self.catalogue)
                : Wellbeing.feelingCounts(entries)).map { "\($0.code)=\($0.count)" }
            let want = (expected["counts"]?.arrayValue ?? []).map {
                "\($0["code"]?.stringValue ?? "")=\($0["count"]?.intValue ?? 0)"
            }
            #expect(counts == want, "\(id)")
        case "asked":
            let own = (input["own"]?.arrayValue ?? []).compactMap(Self.factor)
            let asked = Wellbeing.asked(
                own: own, catalogue: Self.catalogue,
                menstrualCycle: input["menstrualCycle"]?.boolValue ?? false,
                scheduledMedications: input["scheduledMedications"]?.boolValue ?? false)
            let want = (expected["codes"]?.arrayValue ?? []).compactMap(\.stringValue)
            #expect(asked.map(\.code) == want, "\(id)")
        case "scaleFromValence":
            let codes = (input["valences"]?.arrayValue ?? []).compactMap(\.doubleValue).map {
                Wellbeing.scaleCode(valence: $0, catalogue: Self.catalogue) ?? ""
            }
            let want = (expected["codes"]?.arrayValue ?? []).compactMap(\.stringValue)
            #expect(codes == want, "\(id)")
            for code in want {
                let value = Wellbeing.scaleValue(code, catalogue: Self.catalogue)
                #expect(
                    value.flatMap { Wellbeing.scaleCode(Double($0), catalogue: Self.catalogue) }
                        == code, "\(id) round trip")
            }
        case "cleanFeelings":
            let raw = (input["raw"]?.arrayValue ?? []).compactMap(\.stringValue)
            let want = (expected["feelings"]?.arrayValue ?? []).compactMap(\.stringValue)
            #expect(Wellbeing.cleanFeelings(raw, catalogue: Self.catalogue) == want, "\(id)")
        case "missedMedicationDays":
            let logs = (input["logs"]?.arrayValue ?? []).map {
                DoseLog(
                    medicationId: "m", scheduledTime: nil,
                    scheduledDay: $0["scheduledDay"]?.stringValue, takenAtMs: 0,
                    status: $0["status"]?.stringValue ?? "")
            }
            let want = Set((expected["days"]?.arrayValue ?? []).compactMap(\.stringValue))
            #expect(Wellbeing.missedMedicationDays(logs) == want, "\(id)")
        case "factorStats":
            let starts = (input["seizureStarts"]?.arrayValue ?? []).compactMap(\.stringValue).map {
                Vectors.instant($0, zone: zone)
            }
            let missed = input["missedDays"]?.arrayValue.map {
                Set($0.compactMap(\.stringValue))
            }
            let stats = Wellbeing.factorStats(
                defs: defs, entries: entries, seizureStartsMs: starts, zone: zone,
                missedDays: missed)
            let want = expected["stats"]?.arrayValue ?? []
            #expect(stats.map(\.code) == want.compactMap { $0["code"]?.stringValue }, "\(id)")
            for (stat, w) in zip(stats, want) {
                for (group, key) in [
                    (stat.seizureDays, "seizureDays"), (stat.otherDays, "otherDays"),
                ] {
                    let g = w[key]
                    #expect(group.days == g?["days"]?.intValue, "\(id) \(stat.code) \(key) days")
                    #expect(
                        group.present == g?["present"]?.intValue,
                        "\(id) \(stat.code) \(key) present")
                    #expect(
                        group.average == g?["average"]?.doubleValue,
                        "\(id) \(stat.code) \(key) average")
                }
            }
        default:
            Issue.record("\(id): unknown op")
        }
    }

    // MARK: EEG diary

    @Test(arguments: eeg)
    func eegCase(_ vector: VectorCase) {
        let input = vector.input
        let expected = vector.expected
        let zone = Vectors.zone(input["timeZone"]?.stringValue)
        let id = vector.id
        func at(_ value: JSONValue?) -> Int64? {
            value?.stringValue.map { Vectors.instant($0, zone: zone) }
        }
        let sessions = (input["sessions"]?.arrayValue ?? []).map { json in
            EegSession(
                id: json["id"]?.stringValue ?? "", patientId: json["patientId"]?.stringValue ?? "",
                startMs: at(json["startTime"]) ?? 0, actualEndMs: at(json["actualEndTime"]),
                durationPreset: json["durationPreset"]?.stringValue ?? "",
                status: json["status"]?.stringValue ?? "")
        }
        let moments = EegDiary.momentCodes(Self.catalogue)
        let activities = (input["activities"]?.arrayValue ?? []).map { json in
            EegActivity(
                id: json["id"]?.stringValue ?? "", patientId: json["patientId"]?.stringValue ?? "",
                sessionId: json["sessionId"]?.stringValue ?? "",
                kind: json["kind"]?.stringValue ?? "",
                activityCode: json["activityCode"]?.stringValue,
                startMs: at(json["startTime"]) ?? 0, endMs: at(json["endTime"]),
                durationSec: json["durationSec"]?.intValue,
                linkedSeizureId: json["linkedSeizureId"]?.stringValue,
                symptomCodes: (json["symptomCodes"]?.arrayValue ?? []).compactMap(\.stringValue),
                eventButton: json["eventButton"]?.boolValue)
        }
        let seizures = (input["seizures"]?.arrayValue ?? []).map { json in
            EegDiary.SeizureInput(
                id: json["id"]?.stringValue ?? "", patientId: json["patientId"]?.stringValue ?? "",
                startMs: at(json["start"]) ?? 0, seizureEndMs: at(json["seizureEnd"]),
                cancelled: json["cancelled"]?.boolValue ?? false,
                eegSessionId: json["eegSessionId"]?.stringValue)
        }
        switch input["op"]?.stringValue {
        case "plannedEnd":
            let end = EegDiary.plannedEnd(
                startMs: at(input["start"]) ?? 0, preset: input["preset"]?.stringValue ?? "",
                customHours: input["customHours"]?.doubleValue)
            #expect(end == at(expected["plannedEnd"]), "\(id)")
        case "active":
            let active = EegDiary.activeSession(
                sessions, patientId: input["patientId"]?.stringValue ?? "")
            #expect(active?.id == expected["active"]?.stringValue, "\(id)")
        case "links":
            let plan = EegDiary.planLinks(
                sessions: sessions, activities: activities, seizures: seizures,
                nowMs: at(input["now"]) ?? 0, momentCodes: moments)
            let links = plan.links.map {
                "\($0.seizureId)@\($0.sessionId) \($0.reference.startMs) \(String(describing: $0.reference.endMs)) \(String(describing: $0.reference.durationSec))"
            }
            let wantLinks = (expected["links"]?.arrayValue ?? []).map {
                "\($0["seizureId"]?.stringValue ?? "")@\($0["sessionId"]?.stringValue ?? "") \(at($0["start"]) ?? 0) \(String(describing: at($0["end"]))) \(String(describing: $0["durationSec"]?.intValue))"
            }
            #expect(links == wantLinks, "\(id) links")
            for link in plan.links {
                #expect(link.reference.kind == EegActivity.seizureReference, "\(id)")
                #expect(link.reference.linkedSeizureId == link.seizureId, "\(id)")
            }
            let stops = plan.stops.map { "\($0.activityId) \($0.endMs) \($0.durationSec)" }
            let wantStops = (expected["stops"]?.arrayValue ?? []).map {
                "\($0["activityId"]?.stringValue ?? "") \(at($0["end"]) ?? 0) \($0["durationSec"]?.intValue ?? -1)"
            }
            #expect(stops == wantStops, "\(id) stops")
            let refreshes = plan.refreshes.map {
                "\($0.activityId) \(String(describing: $0.endMs)) \(String(describing: $0.durationSec))"
            }
            let wantRefreshes = (expected["refreshes"]?.arrayValue ?? []).map {
                "\($0["activityId"]?.stringValue ?? "") \(String(describing: at($0["end"]))) \(String(describing: $0["durationSec"]?.intValue))"
            }
            #expect(refreshes == wantRefreshes, "\(id) refreshes")
        case "timeline":
            guard let session = sessions.first else {
                Issue.record("\(id): no session")
                return
            }
            let bars = EegDiary.timeline(
                entries: activities, session: session, nowMs: at(input["now"]) ?? 0,
                momentCodes: moments
            ).map { "\($0.id) \($0.startMs) \($0.endMs) \($0.isMark) \($0.endGiven) \($0.lane)" }
            let want = (expected["bars"]?.arrayValue ?? []).map {
                "\($0["id"]?.stringValue ?? "") \(at($0["start"]) ?? 0) \(at($0["end"]) ?? 0) \($0["mark"]?.boolValue ?? false) \($0["endGiven"]?.boolValue ?? false) \($0["lane"]?.intValue ?? -1)"
            }
            #expect(bars == want, "\(id) bars")
            let open = EegDiary.openEntries(
                activities, sessionId: session.id, momentCodes: moments
            ).map(\.id)
            #expect(
                open == (expected["open"]?.arrayValue ?? []).compactMap(\.stringValue),
                "\(id) open")
        case "edit":
            let start = at(input["start"]) ?? 0
            let entry = EegActivity(patientId: "p1", sessionId: "s1", startMs: start)
            let long = EegDiary.withLength(entry, seconds: input["lengthSec"]?.intValue ?? 0)
            #expect(long.endMs == at(expected["endAfterLength"]), "\(id) length")
            let ended = EegDiary.withEnd(long, endMs: at(input["newEnd"]))
            #expect(ended.durationSec == expected["lengthAfterEnd"]?.intValue, "\(id) end")
            let bad = EegDiary.withEnd(long, endMs: at(input["badEnd"]))
            #expect(bad.durationSec == expected["lengthAfterBadEnd"]?.intValue, "\(id) bad end")
            #expect(bad.endMs == start, "\(id) bad end held")
        case "recorderOffset":
            let phone = at(input["phone"]) ?? 0
            let offsets = (input["recorderTimes"]?.arrayValue ?? []).compactMap(\.stringValue).map {
                text -> Int in
                let p = text.split(separator: ":").compactMap { Int($0) }
                return EegDiary.recorderOffset(
                    phoneMs: phone, recorderSecondsOfDay: p[0] * 3600 + p[1] * 60 + p[2],
                    zone: zone)
            }
            #expect(
                offsets == (expected["offsets"]?.arrayValue ?? []).compactMap(\.intValue),
                "\(id)")
        case "doses":
            guard let session = sessions.first else {
                Issue.record("\(id): no session")
                return
            }
            let logs = (input["logs"]?.arrayValue ?? []).map {
                DoseLog(
                    id: $0["id"]?.stringValue ?? "", patientId: $0["patientId"]?.stringValue ?? "",
                    medicationId: "m", scheduledTime: nil, takenAtMs: at($0["takenAt"]) ?? 0,
                    status: $0["status"]?.stringValue ?? "")
            }
            let doses = EegDiary.doses(in: session, logs: logs, nowMs: at(input["now"]) ?? 0)
            #expect(
                doses.map(\.id) == (expected["doses"]?.arrayValue ?? []).compactMap(\.stringValue),
                "\(id)")
        default:
            Issue.record("\(id): unknown op")
        }
    }

    // MARK: Helpers

    // The shipped catalogue: the check-in's scale, feelings and factors, and the EEG list.
    static let catalogue: Catalogue = try! Catalogue.bundled()

    static func aura(_ value: JSONValue) -> AuraJSON {
        switch value {
        case .null: .null
        case .bool(let v): .bool(v)
        case .int(let v): .int(v)
        case .double(let v): .double(v)
        case .string(let v): .string(v)
        case .array(let v): .array(v.map(aura))
        case .object(let v): .object(v.mapValues(aura))
        }
    }

    static func factor(_ json: JSONValue) -> WellbeingFactor? {
        Wellbeing.factor(json: aura(json))
    }

    /// Answers as stored: `true` is a yes, a number is a number; `false` and anything else are
    /// not an answer.
    static func answers(_ json: JSONValue?) -> [String: FactorValue] {
        (json?.objectValue ?? [:]).compactMapValues { value in
            if value.boolValue == true { return .yes }
            return value.doubleValue.map(FactorValue.number)
        }
    }
}

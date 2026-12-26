// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// recording.json: reduce, derive and settle. A field a case does not list is not checked.
struct RecordingVectorTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("recording").count == 40) }

    private static func event(_ json: JSONValue) -> RecordingEvent {
        let late = json["late"]?.boolValue ?? false
        let kind: RecordingEvent.Kind
        switch json["kind"]?.stringValue {
        case "start":
            kind = .start(
                seizureId: json["seizureId"]?.stringValue ?? "",
                patientId: json["patientId"]?.stringValue ?? "",
                recordedBy: json["recordedBy"]?.stringValue == "carer" ? .carer : .person,
                timeZone: json["timeZone"]?.stringValue ?? "")
        case "end_aura": kind = .endAura(late: late)
        case "end_seizure": kind = .endSeizure(late: late)
        case "back_to_normal": kind = .backToNormal(late: late)
        case "auto_stop": kind = .autoStop
        case "finish": kind = .finish
        case "cancel": kind = .cancel
        case "quick_note": kind = .quickNote(label: json["label"]?.stringValue ?? "")
        default:
            kind = .symptom(
                code: json["code"]?.stringValue ?? "", phase: json["phase"]?.stringValue ?? "")
        }
        return RecordingEvent(
            id: json["id"]?.stringValue ?? "",
            atMs: Vectors.ms(fromSec: json["atSec"]?.doubleValue ?? 0),
            kind: kind)
    }

    private static func sec(_ ms: Int64?) -> JSONValue {
        guard let ms else { return .null }
        let diff = ms - Vectors.baseMs
        return diff % 1000 == 0 ? .int(Int(diff / 1000)) : .double(Double(diff) / 1000)
    }

    @Test(arguments: Vectors.cases("recording"))
    func vector(_ item: VectorCase) throws {
        let id = item.id
        let events = (item.input["events"]?.arrayValue ?? []).map(Self.event)
        var session = RecordingEngine.replay(events)
        let now = item.input["nowSec"]?.doubleValue.map(Vectors.ms(fromSec:))

        if let view = item.expected["view"] {
            let plan = EmergencyPlan(EmergencySettings(json: item.input["settings"]))
            let current = try #require(session)
            let nowMs = try #require(now)
            let derived = RecordingEngine.derive(current, nowMs: nowMs, plan: plan)
            #expect(derived.stage.rawValue == view["stage"]?.stringValue, "\(id)")
            #expect(derived.elapsedSec == view["elapsedSec"]?.intValue, "\(id)")
            #expect(derived.stageSec == view["stageSec"]?.intValue, "\(id)")
            #expect(derived.alert.rawValue == view["alert"]?.stringValue, "\(id)")
            #expect(derived.autoStopDue == view["autoStopDue"]?.boolValue, "\(id)")
            return
        }
        if let settle = item.input["settleEventId"]?.stringValue {
            let current = try #require(session)
            let nowMs = try #require(now)
            session = RecordingEngine.settle(current, nowMs: nowMs, eventId: settle)
        }
        let s = try #require(session)
        let e = try #require(item.expected["session"]?.objectValue)
        func check(_ key: String, _ actual: JSONValue) {
            if let want = e[key] { #expect(actual == want, "\(id) \(key)") }
        }
        check("status", .string(s.status.rawValue))
        check("seizureId", .string(s.seizureId))
        check("startSec", Self.sec(s.startMs))
        check("auraEndSec", Self.sec(s.auraEndMs))
        check("seizureEndSec", Self.sec(s.seizureEndMs))
        check("recoveryEndSec", Self.sec(s.recoveryEndMs))
        check("autoStopped", .bool(s.autoStopped))
        check("endedAtSec", Self.sec(s.endedAtMs))
        check(
            "late",
            .object([
                "auraEnd": .bool(s.auraEndLate), "seizureEnd": .bool(s.seizureEndLate),
                "recoveryEnd": .bool(s.recoveryEndLate),
            ]))
        check(
            "symptoms",
            .array(
                s.symptoms.map {
                    .object([
                        "code": .string($0.code), "phase": .string($0.phase),
                        "atSec": Self.sec($0.atMs),
                    ])
                }))
        check(
            "quickNotes",
            .array(
                s.quickNotes.map {
                    .object(["label": .string($0.label), "atSec": Self.sec($0.atMs)])
                }))
    }
}

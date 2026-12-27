// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Testing

@testable import AuraRules

/// The editor's vectors (docs/spec/editor.md, `editor.json`).
@Suite struct EditorVectorTests {
    static let cases = Vectors.cases("editor")
    static let catalogue = try! Catalogue.bundled()

    @Test func theFileHasCases() {
        #expect(Self.cases.count >= 30)
    }

    @Test(arguments: cases)
    func editorCase(_ vector: VectorCase) throws {
        let input = vector.input
        let expected = vector.expected
        switch input["op"]?.stringValue {
        case "entries":
            let items = (input["items"]?.arrayValue ?? []).map(Self.item)
            let got = SeizureEditing.entries(items).map(Self.entryJSON)
            #expect(got == expected["entries"]?.arrayValue, "\(vector.id)")
        case "draftGaps":
            let entries = (input["entries"]?.arrayValue ?? []).map(Self.entry)
            let record = Self.record(symptoms: entries)
            let draft = SeizureEditing.draft(from: record)
            let got: [JSONValue] = draft.items.map {
                .object([
                    "id": .string($0.id), "gap": .string($0.gap.rawValue),
                    "customMs": $0.customMs.map { .int(Int($0)) } ?? .null,
                ])
            }
            #expect(got == expected["gaps"]?.arrayValue, "\(vector.id)")
        case "patch":
            let original = (input["original"]?["afterFindings"]?.arrayValue ?? []).compactMap {
                FindingEntry(json: Self.aura($0))
            }
            let patch = SeizureEditing.patch(
                before: Self.draft(input["before"]), now: Self.draft(input["now"]),
                originalFindings: original)
            #expect(Self.patchJSON(patch) == expected["patch"], "\(vector.id)")
        case "recovery":
            let got = SeizureEditing.recoverySeconds(
                seizureEndMs: Self.ms(input["seizureEndSec"]),
                recoveryEndMs: Self.ms(input["recoveryEndSec"]))
            #expect(got == expected["recoverySec"]?.intValue, "\(vector.id)")
        case "withRecovery":
            let got = SeizureEditing.recoveryEnd(
                seizureEndMs: Self.ms(input["seizureEndSec"]),
                recoveryEndMs: Self.ms(input["recoveryEndSec"]),
                settingSec: input["setSec"]?.intValue)
            #expect(got == Self.ms(expected["recoveryEndSec"]), "\(vector.id)")
        case "chooseProfile":
            try chooseProfile(vector)
        case "profileRow":
            let profiles = (input["positions"]?.arrayValue ?? []).enumerated().map {
                SeizureProfile(id: "p\($0.offset)", name: "P", position: $0.element.intValue ?? 0)
            }
            let (row, more, over) = SeizureEditing.profileRow(profiles)
            #expect(row.map(\.position) == expected["row"]?.arrayValue?.compactMap(\.intValue))
            #expect(row.count + more.count == expected["shown"]?.intValue)
            #expect(over == expected["overLimit"]?.boolValue)
        case "move":
            let items = (input["items"]?.arrayValue ?? []).map(Self.item)
            let got = SeizureEditing.moved(
                items, id: input["id"]?.stringValue ?? "", to: input["to"]?.stringValue ?? "")
            let json: [JSONValue] = got.map {
                .object([
                    "id": .string($0.id), "phase": .string($0.phase),
                    "gap": .string($0.gap.rawValue),
                ])
            }
            #expect(json == expected["items"]?.arrayValue, "\(vector.id)")
        case "remove", "shift":
            let items = (input["items"]?.arrayValue ?? []).map(Self.item)
            let id = input["id"]?.stringValue ?? ""
            let got =
                input["op"]?.stringValue == "remove"
                ? SeizureEditing.removing(items, id: id)
                : SeizureEditing.shifted(items, id: id, by: input["by"]?.intValue ?? 0)
            #expect(got.map(Self.itemJSON) == expected["items"]?.arrayValue, "\(vector.id)")
        case "area":
            let got: [JSONValue] = (input["codes"]?.arrayValue ?? []).compactMap(\.stringValue).map
            {
                switch SeizureEditing.areaRule(code: $0, catalogue: Self.catalogue) {
                case .none: .object(["kind": .string("none")])
                case .ask: .object(["kind": .string("ask")])
                case .fixed(let area):
                    .object(["kind": .string("fixed"), "area": Self.json(area.json)])
                }
            }
            #expect(got == expected["rules"]?.arrayValue, "\(vector.id)")
        case "timelinePhases":
            let items = (input["itemPhases"]?.arrayValue ?? []).compactMap(\.stringValue)
                .enumerated().map { DraftItem(id: "i\($0.offset)", code: "x", phase: $0.element) }
            let got = SeizureEditing.timelinePhases(
                ilae: IlaeAnswers(json: input["ilae2025"]) ?? IlaeAnswers(), items: items)
            #expect(
                got.map(\.rawValue) == expected["phases"]?.arrayValue?.compactMap(\.stringValue),
                "\(vector.id)")
        case "usual":
            let seizures = (input["seizures"]?.arrayValue ?? []).map { seizure in
                (
                    profileId: seizure["profileId"]?.stringValue,
                    symptoms: (seizure["symptoms"]?.arrayValue ?? []).map {
                        SignItem(
                            code: $0["code"]?.stringValue ?? "",
                            phase: $0["phase"]?.stringValue ?? "")
                    }
                )
            }
            let got = SeizureEditing.usualSymptoms(
                seizures: seizures, profileId: input["profileId"]?.stringValue,
                phase: input["phase"]?.stringValue ?? "")
            #expect(got == expected["codes"]?.arrayValue?.compactMap(\.stringValue), "\(vector.id)")
        default:
            Issue.record("\(vector.id): unknown op")
        }
    }

    private func chooseProfile(_ vector: VectorCase) throws {
        let input = vector.input
        let expected = vector.expected
        let profiles = (input["profiles"]?.arrayValue ?? []).map { p in
            SeizureProfile(
                id: p["id"]?.stringValue ?? "", name: p["name"]?.stringValue ?? "",
                ilae: IlaeAnswers(json: p["ilae"]) ?? IlaeAnswers(),
                signs: (p["signs"]?.arrayValue ?? []).map {
                    SignItem(
                        code: $0["code"]?.stringValue ?? "", phase: $0["phase"]?.stringValue ?? "")
                }, position: p["position"]?.intValue ?? 0)
        }
        let d = input["draft"]
        let draft = SeizureDraft(
            items: (d?["items"]?.arrayValue ?? []).map(Self.item),
            ilae2025: IlaeAnswers(json: d?["ilae2025"]) ?? IlaeAnswers(),
            profile: d?["profile"].flatMap { ProfileSnapshot(json: Self.aura($0)) },
            profileItems: (d?["profileItems"]?.arrayValue ?? []).compactMap(\.stringValue))
        let to = input["to"]?.stringValue.flatMap { id in profiles.first { $0.id == id } }
        var counter = 0
        let next = SeizureEditing.choosingProfile(
            draft, to: to, profiles: profiles, catalogue: Self.catalogue,
            newId: {
                counter += 1
                return "new\(counter)"
            })
        let wantIlae = IlaeAnswers(json: expected["ilae2025"]) ?? IlaeAnswers()
        #expect(next.ilae2025 == wantIlae, "\(vector.id)")
        #expect(
            next.profile == expected["profile"].flatMap { ProfileSnapshot(json: Self.aura($0)) })
        let wantItems = expected["items"]?.arrayValue ?? []
        #expect(next.items.count == wantItems.count, "\(vector.id)")
        for (got, want) in zip(next.items, wantItems) {
            #expect(got.code == want["code"]?.stringValue, "\(vector.id)")
            #expect(got.phase == want["phase"]?.stringValue, "\(vector.id)")
            if let area = want["area"] {
                #expect(got.area == BodyArea(json: Self.aura(area)), "\(vector.id)")
            }
        }
        let kept = next.items.map(\.id).filter { !$0.hasPrefix("new") }
        #expect(kept == expected["keptIds"]?.arrayValue?.compactMap(\.stringValue), "\(vector.id)")
    }

    // MARK: Reading the cases

    static func ms(_ sec: JSONValue?) -> Int64? {
        guard let sec, !sec.isNull, let value = sec.doubleValue else { return nil }
        return Int64((value * 1000).rounded())
    }

    static func offset(_ json: JSONValue?) -> SymptomOffset {
        SymptomOffset(
            kind: json?["kind"]?.stringValue ?? "unknown",
            ms: json?["ms"]?.intValue.map(Int64.init))
    }

    static func item(_ json: JSONValue) -> DraftItem {
        DraftItem(
            id: json["id"]?.stringValue ?? "", code: json["code"]?.stringValue ?? "x",
            phase: json["phase"]?.stringValue ?? "",
            area: json["area"].flatMap { BodyArea(json: aura($0)) },
            gap: SymptomGap(rawValue: json["gap"]?.stringValue ?? "") ?? .unknown,
            customMs: json["customMs"]?.intValue.map(Int64.init),
            saved: json["saved"].flatMap { $0.isNull ? nil : offset($0) })
    }

    static func itemJSON(_ item: DraftItem) -> JSONValue {
        .object([
            "id": .string(item.id), "phase": .string(item.phase), "gap": .string(item.gap.rawValue),
            "customMs": item.customMs.map { .int(Int($0)) } ?? .null,
            "saved": item.saved.map { json($0.json) } ?? .null,
        ])
    }

    static func entry(_ json: JSONValue) -> SymptomEntry {
        SymptomEntry(
            id: json["id"]?.stringValue ?? "", code: "x", moment: 0,
            order: json["order"]?.intValue ?? 0, sincePrevious: offset(json["sincePrevious"]),
            isFirst: json["isFirst"]?.boolValue ?? false, phase: json["phase"]?.stringValue ?? "")
    }

    static func entryJSON(_ e: SymptomEntry) -> JSONValue {
        .object([
            "id": .string(e.id), "order": .int(e.order), "moment": .int(e.moment),
            "isFirst": .bool(e.isFirst), "sincePrevious": json(e.sincePrevious.json),
        ])
    }

    static func record(symptoms: [SymptomEntry]) -> SeizureRecord {
        SeizureRecord(
            id: "s",
            fields: [
                "phases": .object(["start": .object(["at": .int(0), "source": .string("timed")])]),
                "symptoms": .array(symptoms.map(\.json)),
            ])!
    }

    /// A draft from the case's shorthand: times in seconds from Start.
    static func draft(_ json: JSONValue?) -> SeizureDraft {
        let phases = json?["phases"]
        func mark(_ name: String) -> Int64? { ms(phases?[name]?["atSec"]) }
        var sources: [PhaseKey: String] = [:]
        for key in PhaseKey.allCases {
            sources[key] = phases?[key.rawValue]?["source"]?.stringValue ?? PhaseSource.timed
        }
        return SeizureDraft(
            status: json?["status"]?.stringValue ?? "recorded", startMs: mark("start") ?? 0,
            auraEndMs: mark("auraEnd"), seizureEndMs: mark("seizureEnd"),
            recoveryEndMs: mark("recoveryEnd"), sources: sources,
            ilae2025: IlaeAnswers(json: json?["ilae2025"].map(aura)) ?? IlaeAnswers(),
            triggers: (json?["triggers"]?.arrayValue ?? []).compactMap(\.stringValue),
            findings: (json?["findings"]?.arrayValue ?? []).compactMap(\.stringValue),
            customFindings: (json?["customFindings"]?.arrayValue ?? []).compactMap(\.stringValue),
            notes: json?["notes"]?.stringValue ?? "",
            prodromeSec: json?["prodromeSec"]?.doubleValue,
            notBackYet: json?["notBackYet"]?.boolValue ?? false)
    }

    /// The patch in the cases' shorthand: phase marks as seconds from Start.
    static func patchJSON(_ patch: [String: AuraJSON]) -> JSONValue {
        var out: [String: JSONValue] = [:]
        for (key, value) in patch {
            if key == "phases", let phases = value.objectValue {
                out[key] = .object(
                    phases.mapValues { mark in
                        guard let m = PhaseMark(json: mark) else { return .null }
                        return .object([
                            "atSec": .int(Int(m.atMs / 1000)), "source": .string(m.source),
                        ])
                    })
            } else {
                out[key] = json(value)
            }
        }
        return .object(out)
    }

    static func json(_ value: AuraJSON) -> JSONValue {
        switch value {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .int(i)
        case .double(let d): .double(d)
        case .string(let s): .string(s)
        case .array(let a): .array(a.map(json))
        case .object(let o): .object(o.mapValues(json))
        }
    }

    static func aura(_ value: JSONValue) -> AuraJSON {
        switch value {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .int(i)
        case .double(let d): .double(d)
        case .string(let s): .string(s)
        case .array(let a): .array(a.map(aura))
        case .object(let o): .object(o.mapValues(aura))
        }
    }
}

extension VectorCase: CustomTestStringConvertible {
    public var testDescription: String { id }
}

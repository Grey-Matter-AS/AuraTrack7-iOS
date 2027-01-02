// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import AuraVectors
import Foundation
import Testing

@testable import AuraReports

private func placeJSON(_ place: BodyPlace?) -> JSONValue {
    guard let place else { return .null }
    return .object([
        "part": .string(place.part), "side": place.side.map(JSONValue.string) ?? .null,
    ])
}

private func place(_ json: JSONValue?) -> BodyPlace? {
    guard let json, let part = json["part"]?.stringValue else { return nil }
    return BodyPlace(part: part, side: json["side"]?.stringValue)
}

private func places(_ json: JSONValue?) -> [BodyPlace] {
    (json?.arrayValue ?? []).compactMap { place($0) }
}

private func problemsJSON(_ problems: [CSVProblem]) -> JSONValue {
    .array(
        problems.map {
            .object([
                "section": .string($0.section), "line": .int($0.line), "reason": .string($0.reason),
            ])
        })
}

/// csv-reading, csv-dates, csv-tokens and csv-ids (written in N2), read by the N14/N15 code.
struct CSVReadingVectorTests {
    @Test func theFilesHaveTheirCases() {
        #expect(Vectors.cases("csv-reading").count == 14)
        #expect(Vectors.cases("csv-dates").count == 19)
        #expect(Vectors.cases("csv-tokens").count == 15)
        #expect(Vectors.cases("csv-ids").count == 3)
    }

    @Test(arguments: Vectors.cases("csv-reading"))
    func reading(_ item: VectorCase) {
        let i = item.input
        let e = item.expected
        let text = i["text"]?.stringValue ?? ""
        switch i["op"]?.stringValue {
        case "rows":
            let delimiter = Character(i["delimiter"]?.stringValue ?? ",")
            let rows = CSVReader.rows(text, delimiter: delimiter).map {
                JSONValue.object([
                    "cells": .array($0.cells.map(JSONValue.string)), "line": .int($0.line),
                ])
            }
            #expect(JSONValue.array(rows) == e["rows"], "\(item.id)")
        case "delimiter":
            #expect(String(CSVReader.delimiter(text)) == e["delimiter"]?.stringValue, "\(item.id)")
        case "blocks":
            let read = CSVReader.blocks(text)
            let blocks = read.blocks.map { block in
                JSONValue.object([
                    "section": .string(block.section),
                    "rows": .array(
                        block.rows.map {
                            .object([
                                "line": .int($0.line),
                                "values": .object($0.values.mapValues(JSONValue.string)),
                            ])
                        }),
                ])
            }
            #expect(JSONValue.array(blocks) == e["blocks"], "\(item.id)")
            #expect(
                JSONValue.array(read.unknownSections.map(JSONValue.string))
                    == e["unknownSections"], "\(item.id)")
            #expect(problemsJSON(read.problems) == e["problems"], "\(item.id)")
        case "cleanCell":
            let cleaned = (i["cells"]?.arrayValue ?? []).compactMap(\.stringValue).map(
                CSVFormat.cleanCell)
            #expect(JSONValue.array(cleaned.map(JSONValue.string)) == e["cleaned"], "\(item.id)")
        default:
            Issue.record("\(item.id): unknown op")
        }
    }

    @Test(arguments: Vectors.cases("csv-dates"))
    func dates(_ item: VectorCase) {
        let i = item.input
        let e = item.expected
        let column = i["column"]?.stringValue ?? ""
        func check<T>(_ read: CSVReader.Read<T>, key: String, _ show: (T) -> JSONValue) {
            switch read {
            case .value(let value): #expect(show(value) == e[key], "\(item.id)")
            case .problem(let reason):
                #expect(reason == e["problem"]?.stringValue, "\(item.id)")
            }
        }
        switch i["op"]?.stringValue {
        case "day":
            let order = CSVReader.DateOrder(rawValue: i["order"]?.stringValue ?? "") ?? .dmy
            check(
                CSVReader.day(i["text"]?.stringValue ?? "", order: order, column: column),
                key: "date", JSONValue.string)
        case "clock":
            check(
                CSVReader.clock(i["text"]?.stringValue ?? "", column: column), key: "time",
                JSONValue.string)
        case "instant":
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            check(
                CSVReader.instant(
                    day: i["date"]?.stringValue ?? "", time: i["time"]?.stringValue ?? "",
                    zone: Vectors.zone(i["timeZone"]?.stringValue), column: column),
                key: "instantUtc"
            ) {
                .string(formatter.string(from: Date(timeIntervalSince1970: Double($0) / 1000)))
            }
        default:
            Issue.record("\(item.id): unknown op")
        }
    }

    @Test(arguments: Vectors.cases("csv-tokens"))
    func tokens(_ item: VectorCase) {
        let i = item.input
        let e = item.expected
        switch i["op"]?.stringValue {
        case "placeToken":
            let token = place(i["place"]).map(CSVFormat.placeToken) ?? ""
            #expect(token == e["token"]?.stringValue, "\(item.id)")
        case "placesToken":
            #expect(
                CSVFormat.placesToken(places(i["places"])) == e["token"]?.stringValue,
                "\(item.id)")
        case "parsePlace":
            #expect(
                placeJSON(CSVFormat.parsePlace(i["token"]?.stringValue ?? "")) == e["place"],
                "\(item.id)")
        case "symptomToken":
            #expect(
                CSVFormat.symptomToken(
                    code: i["code"]?.stringValue ?? "", places: places(i["places"]),
                    direction: i["direction"]?.stringValue, phase: i["phase"]?.stringValue)
                    == e["token"]?.stringValue, "\(item.id)")
        case "parseSymptom":
            let parsed = CSVFormat.parseSymptom(i["token"]?.stringValue ?? "")
            #expect(parsed.code == e["code"]?.stringValue, "\(item.id)")
            #expect(JSONValue.array(parsed.places.map(placeJSON)) == e["places"], "\(item.id)")
            #expect(
                (parsed.direction.map(JSONValue.string) ?? .null) == e["direction"], "\(item.id)")
            #expect((parsed.phase.map(JSONValue.string) ?? .null) == e["phase"], "\(item.id)")
            #expect(parsed.badPhase == e["badPhase"]?.stringValue, "\(item.id)")
        case "findingToken":
            #expect(
                CSVFormat.findingToken(
                    code: i["code"]?.stringValue ?? "", places: places(i["places"]))
                    == e["token"]?.stringValue, "\(item.id)")
        case "parseFinding":
            let parsed = CSVFormat.parseFinding(i["token"]?.stringValue ?? "")
            #expect(parsed.code == e["code"]?.stringValue, "\(item.id)")
            #expect(JSONValue.array(parsed.places.map(placeJSON)) == e["places"], "\(item.id)")
        default:
            Issue.record("\(item.id): unknown op")
        }
    }

    @Test(arguments: Vectors.cases("csv-ids"))
    func ids(_ item: VectorCase) {
        let parts = (item.input["parts"]?.arrayValue ?? []).compactMap(\.stringValue)
        let id = CSVFormat.derivedId(parts)
        #expect(id == item.expected["id"]?.stringValue, "\(item.id)")
        if let other = item.expected["differsFrom"]?.stringValue {
            #expect(id != other, "\(item.id)")
        }
        #expect(CSVFormat.derivedId(parts) == id, "the same row gives the same id")
    }
}

/// csv-writing.json: the export, and the round trip through the import (N14, N15).
struct CSVWritingVectorTests {
    @Test func theFileHasItsCases() { #expect(Vectors.cases("csv-writing").count == 20) }

    private let oslo = TimeZone(identifier: "Europe/Oslo")!

    private func plan(_ text: String, existing: CSVExisting = CSVExisting()) -> CSVImportPlan {
        CSVImport.plan(
            text: text, order: .dmy, zone: oslo, careCircleId: "house-1", patientId: "p1",
            existing: existing)
    }

    @Test(arguments: Vectors.cases("csv-writing"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        switch i["op"]?.stringValue {
        case "cell":
            #expect(
                CSVFormat.quoted(i["text"]?.stringValue ?? "") == e["cell"]?.stringValue, "\(id)")
        case "number":
            #expect(CSVFormat.number(i["value"]?.doubleValue) == e["text"]?.stringValue, "\(id)")
        case "template":
            #expect(CSVWriter.text(CSVExportData(), zone: oslo) == e["text"]?.stringValue, "\(id)")
        case "seizureRow":
            let seizure = Vectors.seizure(try #require(i["seizure"]), zone: oslo)
            let row = CSVWriter.seizureRow(seizure)
            for (key, wanted) in e["row"]?.objectValue ?? [:] {
                #expect(row[key].map(JSONValue.string) == wanted, "\(id) \(key)")
            }
        case "roundTrip":
            let seizure = Vectors.seizure(try #require(i["seizure"]), zone: oslo)
            var data = CSVExportData()
            data.seizures = [seizure]
            let made = plan(CSVWriter.text(data, zone: oslo))
            #expect(made.problems.isEmpty, "\(id) \(made.problems)")
            let record = try #require(made.records.first)
            let back = try #require(SeizureRecord(id: record.id, fields: record.values))
            let same =
                back.id == seizure.id && back.phases == seizure.phases
                && back.symptoms.map(\.code) == seizure.symptoms.map(\.code)
                && back.symptoms.map(\.phase) == seizure.symptoms.map(\.phase)
                && back.symptoms.map(\.places) == seizure.symptoms.map(\.places)
                && back.symptoms.map(\.direction) == seizure.symptoms.map(\.direction)
                && back.spread.steps.map(\.place) == seizure.spread.steps.map(\.place)
                && back.spread.toWholeBody == seizure.spread.toWholeBody
                && back.afterFindings == seizure.afterFindings
                && back.triggerCodes == seizure.triggerCodes && back.notes == seizure.notes
                && back.ilae2025 == seizure.ilae2025 && back.status == seizure.status
                && back.recordedBy == seizure.recordedBy && back.timeZone == seizure.timeZone
                && back.prodromeSecondsBefore == seizure.prodromeSecondsBefore
            #expect(same == e["same"]?.boolValue, "\(id)")
        case "importTwice":
            let seizure = Vectors.seizure(try #require(i["seizure"]), zone: oslo)
            var data = CSVExportData()
            data.seizures = [seizure]
            let text = CSVWriter.text(data, zone: oslo)
            let first = plan(text)
            let firstBlock = try #require(first.blocks.first { $0.section == "SEIZURES" })
            #expect(firstBlock.ready == e["first"]?["ready"]?.intValue, "\(id)")
            #expect(firstBlock.alreadyThere == e["first"]?["alreadyThere"]?.intValue, "\(id)")
            let existing = CSVExisting(keys: Set(first.records.map { "\($0.type)/\($0.id)" }))
            let second = plan(text, existing: existing)
            let secondBlock = try #require(second.blocks.first { $0.section == "SEIZURES" })
            #expect(secondBlock.ready == e["second"]?["ready"]?.intValue, "\(id)")
            #expect(secondBlock.alreadyThere == e["second"]?["alreadyThere"]?.intValue, "\(id)")
        case "import":
            var existing = CSVExisting()
            if let at = i["existingSeizureMinute"]?.stringValue {
                existing.seizureMinutes = [
                    "p1|\(CSVExisting.minute(Vectors.instant(at, zone: oslo)))"
                ]
            }
            let made = plan(i["text"]?.stringValue ?? "", existing: existing)
            let block = try #require(made.blocks.first, "\(id)")
            #expect(block.unaccounted == 0, "\(id)")
            for key in ["ready", "alreadyThere", "rejected"] {
                guard let wanted = e[key]?.intValue else { continue }
                let actual =
                    key == "ready"
                    ? block.ready
                    : key == "alreadyThere"
                        ? block.alreadyThere
                        : block.rejected
                #expect(actual == wanted, "\(id) \(key)")
            }
            if let wanted = e["problems"] {
                #expect(problemsJSON(made.problems) == wanted, "\(id)")
            }
        default:
            Issue.record("\(id): unknown op")
        }
    }

    /// Every row is accounted for, whatever the file holds.
    @Test func everyRowIsAccountedFor() {
        let text =
            "SEIZURES\nid,date,time\n,2026-03-02,10:00\n,2026-02-30,10:00\n,2026-03-02,10:00\n\nNOTES\na\nb\n\nEEG_SESSIONS\nid\ne1\n"
        let made = plan(text)
        for block in made.blocks { #expect(block.unaccounted == 0) }
        #expect(made.unknownSections == ["NOTES"])
        let seizures = made.blocks.first { $0.section == "SEIZURES" }
        #expect(seizures?.ready == 1)
        #expect(seizures?.rejected == 1)
        #expect(seizures?.alreadyThere == 1)
    }
}

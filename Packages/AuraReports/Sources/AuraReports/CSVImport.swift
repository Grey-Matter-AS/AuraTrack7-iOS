// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// A record the import would write.
public struct CSVImportRecord: Sendable, Equatable {
    public var type: String
    public var id: String
    public var values: [String: AuraJSON]
}

/// One block's count: every row is ready, already there, or rejected (docs/spec/csv.md#ids).
public struct CSVBlockReport: Sendable, Equatable {
    public var section: String
    public var found = 0
    public var ready = 0
    public var alreadyThere = 0
    public var rejected = 0

    /// Rows that are none of the three: always 0.
    public var unaccounted: Int { found - ready - alreadyThere - rejected }
}

/// What is in the app already, for the duplicate check.
public struct CSVExisting: Sendable {
    /// `type/id` of every record, deleted ones included: a record in the app is never changed.
    public var keys: Set<String>
    /// Seizure starts as `patient|minute`.
    public var seizureMinutes: Set<String>
    /// Between-seizure symptoms as `patient|minute|code`.
    public var betweenMinutes: Set<String>
    /// Check-ins as `patient|minute`.
    public var wellbeingMinutes: Set<String>

    public init(
        keys: Set<String> = [], seizureMinutes: Set<String> = [], betweenMinutes: Set<String> = [],
        wellbeingMinutes: Set<String> = []
    ) {
        self.keys = keys
        self.seizureMinutes = seizureMinutes
        self.betweenMinutes = betweenMinutes
        self.wellbeingMinutes = wellbeingMinutes
    }

    public static func minute(_ ms: Int64) -> Int64 { Int64((Double(ms) / 60_000).rounded(.down)) }
}

/// Check first, write after (docs/spec/csv.md#ids-duplicates-and-the-report): the plan lists
/// every block's counts and every problem with its line; nothing is written until the person
/// confirms, then all its records in one go.
public struct CSVImportPlan: Sendable, Equatable {
    public var records: [CSVImportRecord] = []
    public var blocks: [CSVBlockReport] = []
    public var problems: [CSVProblem] = []
    public var unknownSections: [String] = []
    /// The first seizure rows' starts as read, so a wrong date order shows early.
    public var firstStarts: [Int64] = []
    /// The file says it was made by a newer version (D-34): nothing is imported.
    public var newerVersion = false
}

public enum CSVImport {
    /// Blocks this version imports. The others are counted and each row rejected with a reason.
    public static let importedBlocks: Set<String> = [
        "SEIZURES", "BETWEEN_SEIZURES", "WELLBEING_ENTRIES",
    ]

    public static func plan(
        text: String, order: CSVReader.DateOrder, zone: TimeZone, careCircleId: String,
        patientId: String, existing: CSVExisting
    ) -> CSVImportPlan {
        let read = CSVReader.blocks(text)
        var plan = CSVImportPlan()
        plan.problems = read.problems
        plan.unknownSections = read.unknownSections
        // The data version, when the file has one (D-34): newer or unreadable stops everything.
        if let block = read.blocks.first(where: { $0.section == CSVFormat.versionTitle }) {
            let text = block.rows.first?[CSVFormat.versionColumn] ?? ""
            guard block.rows.count == 1, let version = Int(text), version == AuraData.version
            else {
                if let version = Int(text), version > AuraData.version {
                    plan.newerVersion = true
                } else {
                    plan.problems.append(
                        CSVProblem(
                            section: CSVFormat.versionTitle, line: block.rows.first?.line ?? 0,
                            reason:
                                "dataVersion: \"\(text)\" is not a version this app reads; nothing is imported"
                        ))
                }
                return plan
            }
        }
        var seen = existing
        for block in read.blocks where block.section != CSVFormat.versionTitle {
            var report = CSVBlockReport(section: block.section)
            for row in block.rows {
                report.found += 1
                guard importedBlocks.contains(block.section) else {
                    plan.problems.append(
                        CSVProblem(
                            section: block.section, line: row.line,
                            reason:
                                "this block is not imported; medications and the EEG diary move with a backup"
                        ))
                    report.rejected += 1
                    continue
                }
                var problems: [String] = []
                let made: (CSVImportRecord, String)?
                switch block.section {
                case "SEIZURES":
                    made = seizure(
                        row, order: order, zone: zone, careCircle: careCircleId,
                        patient: patientId, problems: &problems)
                case "BETWEEN_SEIZURES":
                    made = between(
                        row, order: order, zone: zone, careCircle: careCircleId,
                        patient: patientId, problems: &problems)
                default:
                    made = wellbeing(
                        row, order: order, zone: zone, careCircle: careCircleId,
                        patient: patientId, problems: &problems)
                }
                guard problems.isEmpty, let (record, duplicateKey) = made else {
                    for reason in problems {
                        plan.problems.append(
                            CSVProblem(section: block.section, line: row.line, reason: reason))
                    }
                    report.rejected += 1
                    continue
                }
                let key = "\(record.type)/\(record.id)"
                let set: WritableKeyPath<CSVExisting, Set<String>> =
                    switch record.type {
                    case SeizureRecord.type: \.seizureMinutes
                    case InterictalEvent.type: \.betweenMinutes
                    default: \.wellbeingMinutes
                    }
                if seen.keys.contains(key) || seen[keyPath: set].contains(duplicateKey) {
                    report.alreadyThere += 1
                    continue
                }
                seen.keys.insert(key)
                seen[keyPath: set].insert(duplicateKey)
                if record.type == SeizureRecord.type, plan.firstStarts.count < 3,
                    let start = record.values["phases"]?.objectValue?["start"]?.objectValue?["at"]?
                        .intValue
                {
                    plan.firstStarts.append(Int64(start))
                }
                plan.records.append(record)
                report.ready += 1
            }
            plan.blocks.append(report)
        }
        return plan
    }

    // MARK: Reading values

    private static func value<T>(_ read: CSVReader.Read<T>, _ problems: inout [String]) -> T? {
        switch read {
        case .value(let value): return value
        case .problem(let reason):
            problems.append(reason)
            return nil
        }
    }

    private static func seconds(
        _ row: CSVBlockRow, _ column: String, max: Int = Int.max, _ problems: inout [String]
    ) -> Int? {
        let text = row[column]
        guard !text.isEmpty else { return nil }
        guard let number = Int(text), number >= 0, number <= max else {
            problems.append("\(column): \"\(text)\" is not a whole number of seconds")
            return nil
        }
        return number
    }

    private static func flag(
        _ row: CSVBlockRow, _ column: String, empty: Bool, _ problems: inout [String]
    ) -> Bool {
        switch row[column].lowercased() {
        case "": return empty
        case "true", "yes", "1": return true
        case "false", "no", "0": return false
        default:
            problems.append("\(column): \"\(row[column])\" is not true or false")
            return empty
        }
    }

    private static func recordedBy(_ row: CSVBlockRow, _ problems: inout [String]) -> String {
        let text = row["recordedBy"]
        guard !text.isEmpty else { return "self" }
        guard ["self", "carer"].contains(text) else {
            problems.append("recordedBy: \"\(text)\" is not self or carer")
            return "self"
        }
        return text
    }

    private static func id(_ row: CSVBlockRow, derived parts: [String]) -> String {
        let given = row["id"]
        return CSVFormat.isUUID(given) ? given.lowercased() : CSVFormat.derivedId(parts)
    }

    private static func mark(_ ms: Int64?) -> AuraJSON {
        guard let ms else { return .null }
        return .object(["at": .int(Int(ms)), "source": .string(PhaseSource.enteredLater)])
    }

    private static func importedFrom(_ row: CSVBlockRow) -> AuraJSON {
        .object(row.values.mapValues(AuraJSON.string))
    }

    // MARK: Blocks

    private static func seizure(
        _ row: CSVBlockRow, order: CSVReader.DateOrder, zone: TimeZone, careCircle: String,
        patient: String, problems: inout [String]
    ) -> (CSVImportRecord, String)? {
        let zoneName = row["timeZone"].isEmpty ? zone.identifier : row["timeZone"]
        guard let rowZone = TimeZone(identifier: zoneName) else {
            problems.append("timeZone: \"\(row["timeZone"])\" is not a time zone")
            return nil
        }
        let day = value(CSVReader.day(row["date"], order: order, column: "date"), &problems)
        let time = value(CSVReader.clock(row["time"], column: "time"), &problems)
        guard let day, let time,
            let start = value(
                CSVReader.instant(day: day, time: time, zone: rowZone, column: "time"), &problems)
        else { return nil }

        let aura = seconds(row, "auraEnd", &problems)
        let end = seconds(row, "seizureEnd", &problems) ?? seconds(row, "lengthSeconds", &problems)
        let recovery = seconds(row, "recoveryEnd", &problems)
        let warning = seconds(row, "warningSecondsBefore", max: 7 * 24 * 3600, &problems)
        func at(_ sec: Int?) -> Int64? { sec.map { start + Int64($0) * 1000 } }

        var symptoms: [SymptomEntry] = []
        for (index, token) in CSVFormat.list(row["symptomCodes"]).enumerated() {
            let parsed = CSVFormat.parseSymptom(token)
            if let bad = parsed.badPhase {
                problems.append(
                    "symptomCodes: phase \"\(bad)\" is not prodrome, aura, seizure or recovery")
            }
            guard !parsed.code.isEmpty else {
                problems.append("symptomCodes: \"\(token)\" has no code")
                continue
            }
            symptoms.append(
                SymptomEntry(
                    id: "csv#\(index)", code: parsed.code, places: parsed.places,
                    direction: parsed.direction, moment: index,
                    order: index, sincePrevious: .unknown, isFirst: index == 0,
                    phase: parsed.phase ?? SymptomPhase.seizure.rawValue))
        }
        let customLabels = CSVFormat.list(row["afterFindings"])
        let findings = CSVFormat.list(row["afterFindingCodes"]).enumerated().map {
            index, token in
            let parsed = CSVFormat.parseFinding(token)
            return FindingEntry(
                code: parsed.code,
                customLabel: parsed.code == FindingEntry.customCode && index < customLabels.count
                    ? String(customLabels[index].prefix(FindingEntry.maxLabel)) : nil,
                places: parsed.places)
        }
        let status = row["status"].isEmpty ? "recorded" : row["status"]
        if !["recorded", "complete"].contains(status) {
            problems.append("status: \"\(status)\" cannot be imported (recorded or complete)")
        }
        let by = recordedBy(row, &problems)
        let stopped = flag(row, "autoStopped", empty: false, &problems)
        let later = flag(row, "enteredLater", empty: true, &problems)
        let locked = flag(row, "recordedWhileLocked", empty: false, &problems)
        var steps: [SpreadStep] = []
        for token in CSVFormat.list(row["spreadCodes"]) {
            guard let place = CSVFormat.parsePlace(token) else {
                problems.append("spreadCodes: \"\(token)\" has no code")
                continue
            }
            steps.append(SpreadStep(place: place))
        }
        let spread = SeizureSpread(
            steps: steps, toWholeBody: flag(row, "spreadToWholeBody", empty: false, &problems))
        let ilaeColumns = [
            "ilae2025Start", "ilae2025Remembered", "ilae2025Responded",
            "ilae2025BilateralTonicClonic", "ilae2025Observable", "ilae2025Kind",
        ]
        func optional(_ column: String) -> String? { row[column].isEmpty ? nil : row[column] }
        let ilae: AuraJSON =
            ilaeColumns.allSatisfy({ row[$0].isEmpty })
            ? .null
            : IlaeAnswers(
                seizureClass: optional("ilae2025Start"), recall: optional("ilae2025Remembered"),
                responsive: optional("ilae2025Responded"),
                bilateralTonicClonic: optional("ilae2025BilateralTonicClonic"),
                observable: optional("ilae2025Observable"), generalized: optional("ilae2025Kind")
            ).json
        let profile: AuraJSON =
            row["profile"].isEmpty
            ? .null
            : ProfileSnapshot(
                id: CSVFormat.derivedId([careCircle, "csv", "profile", patient, row["profile"]]),
                name: row["profile"]
            ).json
        guard problems.isEmpty else { return nil }

        let minute = String(time.prefix(5))
        let id = id(row, derived: [careCircle, "csv", "seizure", patient, "\(day) \(minute)"])
        let values: [String: AuraJSON] = [
            "patientId": .string(patient), "recordedBy": .string(by),
            "timeZone": .string(rowZone.identifier),
            "phases": .object([
                "start": mark(start), "auraEnd": mark(at(aura)), "seizureEnd": mark(at(end)),
                "recoveryEnd": mark(at(recovery)),
            ]),
            "status": .string(status), "isEmergencyStop": .bool(stopped && end == nil),
            "cancelled": .bool(false), "recordedWhileLocked": .bool(locked),
            "recordedOnWatch": .bool(false), "isManualEntry": .bool(later),
            "symptoms": .array(symptoms.map(\.json)), "quickNotes": .array([]),
            "ilae2025": ilae, "profile": profile, "afterFindings": .array(findings.map(\.json)),
            "prodromeSecondsBefore": warning.map { .int($0) } ?? .null,
            "recoveryOngoing": .bool(false),
            "triggerCodes": .array(CSVFormat.list(row["triggerCodes"]).map(AuraJSON.string)),
            "notes": .string(row["notes"]), "video": .null, "eegSessionId": .null,
            "place": .null, "heartRate": .null, "spread": spread.json,
            "importedFrom": importedFrom(row),
        ]
        return (
            CSVImportRecord(type: SeizureRecord.type, id: id, values: values),
            "\(patient)|\(CSVExisting.minute(start))"
        )
    }

    private static func between(
        _ row: CSVBlockRow, order: CSVReader.DateOrder, zone: TimeZone, careCircle: String,
        patient: String, problems: inout [String]
    ) -> (CSVImportRecord, String)? {
        let day = value(CSVReader.day(row["date"], order: order, column: "date"), &problems)
        let time = value(CSVReader.clock(row["time"], column: "time"), &problems)
        let code = row["symptomCode"]
        if code.isEmpty { problems.append("symptomCode: empty") }
        let by = recordedBy(row, &problems)
        guard let day, let time,
            let at = value(
                CSVReader.instant(day: day, time: time, zone: zone, column: "time"), &problems),
            problems.isEmpty
        else { return nil }
        let id = id(
            row,
            derived: [
                careCircle, "csv", InterictalEvent.type, patient, "\(day) \(time.prefix(5))", code,
            ])
        var values = InterictalEvent(
            id: id, patientId: patient, occurredAtMs: at, timeZone: zone.identifier,
            symptomCode: code, places: CSVFormat.parsePlaces(row["placeCodes"]),
            direction: row["direction"].isEmpty ? nil : row["direction"], notes: row["notes"],
            recordedBy: by
        ).fields
        values["importedFrom"] = importedFrom(row)
        return (
            CSVImportRecord(type: InterictalEvent.type, id: id, values: values),
            "\(patient)|\(CSVExisting.minute(at))|\(code)"
        )
    }

    private static func wellbeing(
        _ row: CSVBlockRow, order: CSVReader.DateOrder, zone: TimeZone, careCircle: String,
        patient: String, problems: inout [String]
    ) -> (CSVImportRecord, String)? {
        let parts = row["recordedAt"].split(separator: " ", maxSplits: 1).map(String.init)
        guard parts.count == 2 else {
            problems.append(
                "recordedAt: \"\(row["recordedAt"])\" is not a date and time (write it like 2026-04-03 14:05)"
            )
            return nil
        }
        let day = value(CSVReader.day(parts[0], order: order, column: "recordedAt"), &problems)
        let time = value(CSVReader.clock(parts[1], column: "recordedAt"), &problems)
        let mood = row["moodCode"]
        if mood.isEmpty { problems.append("moodCode: empty") }
        // A file without the feelings column (written before N12d) has none.
        let feelings = CSVFormat.list(row["feelingCodes"])
        let fromHealth = CSVFormat.list(row["fromHealth"])
        var factors: [String: FactorValue] = [:]
        for token in CSVFormat.list(row["factorCodes"]) {
            let pieces = token.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2 {
                if let number = Double(pieces[1]) {
                    factors[pieces[0]] = .number(number)
                } else {
                    problems.append("factorCodes: \"\(token)\" has a value that is not a number")
                }
            } else {
                factors[token] = .yes
            }
        }
        guard let day, let time,
            let at = value(
                CSVReader.instant(day: day, time: time, zone: zone, column: "recordedAt"),
                &problems),
            problems.isEmpty
        else { return nil }
        let dayKey = row["day"].isEmpty ? day : row["day"]
        let id = id(
            row,
            derived: [careCircle, "csv", WellbeingEntry.type, patient, "\(day) \(time.prefix(5))"])
        var values = WellbeingEntry(
            id: id, patientId: patient, recordedAtMs: at, dayKey: dayKey, moodCode: mood,
            feelings: feelings, factors: factors, notes: row["notes"], fromHealth: fromHealth
        ).fields
        values["importedFrom"] = importedFrom(row)
        return (
            CSVImportRecord(type: WellbeingEntry.type, id: id, values: values),
            "\(patient)|\(CSVExisting.minute(at))"
        )
    }
}

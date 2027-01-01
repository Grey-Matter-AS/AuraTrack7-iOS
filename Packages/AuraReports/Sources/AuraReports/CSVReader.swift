// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// A problem with a line of the file and its reason (docs/spec/csv.md).
public struct CSVProblem: Sendable, Equatable {
    /// The block title, or `file` for a row outside any block.
    public var section: String
    public var line: Int
    public var reason: String

    public init(section: String, line: Int, reason: String) {
        self.section = section
        self.line = line
        self.reason = reason
    }
}

/// A row of a block: its line and its cells by heading name.
public struct CSVBlockRow: Sendable, Equatable {
    public var line: Int
    public var values: [String: String]

    public subscript(_ column: String) -> String { values[column] ?? "" }
}

public struct CSVBlock: Sendable, Equatable {
    public var section: String
    public var rows: [CSVBlockRow]
}

/// Reading the app's own CSV (docs/spec/csv.md#reading-the-file). Nothing is guessed: a value it
/// cannot read is a problem with its line, never dropped.
public enum CSVReader {
    /// Rows with the line each starts on (RFC 4180 quoting; CRLF, LF or CR; a final line break
    /// makes no empty row).
    public static func rows(_ text: String, delimiter: Character) -> [(cells: [String], line: Int)]
    {
        var result: [(cells: [String], line: Int)] = []
        var cells: [String] = []
        var cell = ""
        var quoted = false
        var line = 1
        var rowLine = 1
        var characters = Array(text)
        if characters.first == "\u{FEFF}" { characters.removeFirst() }
        var index = 0
        var rowHasContent = false
        func endRow() {
            cells.append(cell)
            result.append((cells, rowLine))
            cells = []
            cell = ""
            rowHasContent = false
        }
        while index < characters.count {
            let c = characters[index]
            if quoted {
                if c == "\"" {
                    if index + 1 < characters.count, characters[index + 1] == "\"" {
                        cell.append("\"")
                        index += 1
                    } else {
                        quoted = false
                    }
                } else {
                    if c == "\n" || c == "\r\n" { line += 1 }
                    if c == "\r" {
                        line += 1
                        if index + 1 < characters.count, characters[index + 1] == "\n" {
                            cell.append("\r")
                            index += 1
                            cell.append("\n")
                            index += 1
                            continue
                        }
                    }
                    cell.append(c)
                }
            } else if c == "\"" {
                quoted = true
                rowHasContent = true
            } else if c == delimiter {
                cells.append(cell)
                cell = ""
                rowHasContent = true
            } else if c == "\n" || c == "\r" || c == "\r\n" {
                if c == "\r", index + 1 < characters.count, characters[index + 1] == "\n" {
                    index += 1
                }
                endRow()
                line += 1
                rowLine = line
            } else {
                cell.append(c)
                rowHasContent = true
            }
            index += 1
        }
        if rowHasContent || !cell.isEmpty || !cells.isEmpty { endRow() }
        return result
    }

    /// Comma, semicolon or tab, by counting them outside quotes in the first 200 lines.
    public static func delimiter(_ text: String) -> Character {
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0]
        var quoted = false
        var lines = 0
        for c in text {
            if c == "\"" {
                quoted.toggle()
            } else if !quoted {
                if c == "\n" || c == "\r\n" {
                    lines += 1
                    if lines >= 200 { break }
                } else if counts[c] != nil {
                    counts[c, default: 0] += 1
                }
            }
        }
        let comma = counts[","] ?? 0
        let semicolon = counts[";"] ?? 0
        let tab = counts["\t"] ?? 0
        if semicolon > comma && semicolon >= tab { return ";" }
        if tab > comma { return "\t" }
        return ","
    }

    /// A block title: one filled cell of letters and `_` that is a known title in any case, or
    /// an unknown one written in capitals.
    private static func title(_ cells: [String]) -> String? {
        let filled = cells.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard filled.count == 1, let only = filled.first,
            only.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == "_") })
        else { return nil }
        let upper = only.uppercased()
        if CSVFormat.titles.contains(upper) || upper == CSVFormat.versionTitle || only == upper {
            return upper
        }
        return nil
    }

    /// The blocks of a file, the unknown titles, and rows outside any block.
    public static func blocks(_ text: String) -> (
        blocks: [CSVBlock], unknownSections: [String], problems: [CSVProblem]
    ) {
        let delimiter = delimiter(text)
        var blocks: [CSVBlock] = []
        var unknown: [String] = []
        var problems: [CSVProblem] = []
        var current: String?
        var known = false
        var headings: [String]?
        for (cells, line) in rows(text, delimiter: delimiter) {
            let blank = cells.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty }
            if blank {
                current = nil
                headings = nil
                continue
            }
            if headings == nil || current == nil, let found = title(cells) {
                current = found
                headings = nil
                known = CSVFormat.titles.contains(found) || found == CSVFormat.versionTitle
                if known {
                    blocks.append(CSVBlock(section: found, rows: []))
                } else {
                    unknown.append(found)
                }
                continue
            }
            guard current != nil else {
                problems.append(
                    CSVProblem(
                        section: "file", line: line,
                        reason: "is not under a block title such as SEIZURES"))
                continue
            }
            guard let names = headings else {
                headings = cells.map { $0.trimmingCharacters(in: .whitespaces) }
                continue
            }
            guard known else { continue }
            var values: [String: String] = [:]
            for (index, name) in names.enumerated() where !name.isEmpty && values[name] == nil {
                values[name] = index < cells.count ? CSVFormat.cleanCell(cells[index]) : ""
            }
            blocks[blocks.count - 1].rows.append(CSVBlockRow(line: line, values: values))
        }
        return (blocks, unknown, problems)
    }

    // MARK: Dates and times (docs/spec/csv.md#dates-and-times)

    public enum DateOrder: String, Sendable {
        case dmy, mdy, ymd
    }

    public enum Read<Value: Sendable>: Sendable {
        case value(Value)
        case problem(String)
    }

    /// A day as `YYYY-MM-DD`, or the problem.
    public static func day(_ text: String, order: DateOrder, column: String) -> Read<String> {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let notADate = Read<String>.problem(
            "\(column): \"\(trimmed)\" is not a date (write it like 2026-04-03)")
        func numbers(_ separators: Set<Character>) -> [String] {
            trimmed.split(whereSeparator: { separators.contains($0) }).map(String.init)
        }
        let digitsOnly = { (parts: [String]) in
            parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        }
        var y = 0
        var m = 0
        var d = 0
        let separators = trimmed.filter { "-/.".contains($0) }
        guard separators.count == 2, Set(separators).count == 1, let sep = separators.first else {
            return notADate
        }
        let parts = numbers([sep])
        let values = parts.compactMap { Int($0) }
        guard parts.count == 3, digitsOnly(parts), values.count == 3 else { return notADate }
        if parts[0].count == 4, parts[1].count <= 2, parts[2].count <= 2 {
            (y, m, d) = (values[0], values[1], values[2])
        } else if parts[2].count == 4, parts[0].count <= 2, parts[1].count <= 2 {
            let a = values[0]
            let b = values[1]
            y = values[2]
            if sep == "." {
                (d, m) = (a, b)
            } else {
                switch order {
                case .dmy: (d, m) = (a, b)
                case .mdy: (m, d) = (a, b)
                case .ymd:
                    return .problem(
                        "\(column): \"\(trimmed)\" could be read two ways; write it as year-month-day, like 2026-04-03"
                    )
                }
            }
        } else {
            return notADate
        }
        var components = DateComponents()
        (components.year, components.month, components.day) = (y, m, d)
        let calendar = CSVFormat.calendar(.gmt)
        guard (1...12).contains(m), (1...31).contains(d),
            let date = calendar.date(from: components),
            calendar.dateComponents([.year, .month, .day], from: date) == components
        else { return .problem("\(column): \"\(trimmed)\" is not a real date") }
        return .value(String(format: "%04d-%02d-%02d", y, m, d))
    }

    /// A time as `HH:MM:SS`, or the problem.
    public static func clock(_ text: String, column: String) -> Read<String> {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        var body = trimmed.uppercased()
        var meridiem: String?
        for suffix in ["AM", "PM"] where body.hasSuffix(suffix) {
            meridiem = suffix
            body = String(body.dropLast(2)).trimmingCharacters(in: .whitespaces)
        }
        let parts = body.split(
            omittingEmptySubsequences: false, whereSeparator: { $0 == ":" || $0 == "." }
        ).map(String.init)
        let shapeOK =
            (2...3).contains(parts.count)
            && parts.allSatisfy {
                (1...2).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber }
            }
            && parts.dropFirst().allSatisfy { $0.count == 2 }
        guard shapeOK else {
            return .problem("\(column): \"\(trimmed)\" is not a time (write it like 14:05)")
        }
        var hour = Int(parts[0]) ?? -1
        let minute = Int(parts[1]) ?? -1
        let second = parts.count == 3 ? Int(parts[2]) ?? -1 : 0
        let notATime = Read<String>.problem("\(column): \"\(trimmed)\" is not a time")
        if let meridiem {
            guard (1...12).contains(hour) else { return notATime }
            hour = meridiem == "AM" ? hour % 12 : hour % 12 + 12
        }
        guard (0...23).contains(hour), (0...59).contains(minute), (0...59).contains(second) else {
            return notATime
        }
        return .value(String(format: "%02d:%02d:%02d", hour, minute, second))
    }

    /// The instant of a local day and time in a zone. A time that did not exist is a problem; a
    /// time that happened twice is the first.
    public static func instant(day: String, time: String, zone: TimeZone, column: String)
        -> Read<Int64>
    {
        let d = day.split(separator: "-").compactMap { Int($0) }
        let t = time.split(separator: ":").compactMap { Int($0) }
        guard d.count == 3, t.count >= 2 else {
            return .problem("\(column): \"\(time)\" is not a time (write it like 14:05)")
        }
        let calendar = CSVFormat.calendar(zone)
        var midnight = DateComponents()
        (midnight.year, midnight.month, midnight.day) = (d[0], d[1], d[2])
        guard let dayStart = calendar.date(from: midnight) else {
            return .problem("date: \"\(day)\" is not a real date")
        }
        var wanted = DateComponents()
        (wanted.hour, wanted.minute, wanted.second) = (t[0], t[1], t.count > 2 ? t[2] : 0)
        let shown = String(format: "%02d:%02d", t[0], t[1])
        guard
            let found = calendar.nextDate(
                after: dayStart.addingTimeInterval(-1), matching: wanted,
                matchingPolicy: .strict, repeatedTimePolicy: .first, direction: .forward),
            calendar.dateComponents([.year, .month, .day], from: found).day == d[2]
        else {
            return .problem("\(column): \(shown) did not exist on that day (the clocks changed)")
        }
        return .value(Int64((found.timeIntervalSince1970 * 1000).rounded()))
    }
}

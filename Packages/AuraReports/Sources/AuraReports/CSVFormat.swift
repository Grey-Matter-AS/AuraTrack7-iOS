// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import CryptoKit
import Foundation

/// The app's own CSV format: cells, blocks, dates, tokens and ids (docs/spec/csv.md). Shared by
/// the export (`CSVWriter`) and the import (`CSVReader`), so a file the app writes always reads
/// back the same.
public enum CSVFormat {
    /// The first block of an export: one column, `dataVersion`, and one row (D-34). A file with a
    /// newer data version is refused before anything is written; a file without the block (made
    /// by hand in a spreadsheet) is read row by row as before.
    public static let versionTitle = "AURATRACK"
    public static let versionColumn = "dataVersion"

    /// The block titles in the order the export writes them.
    public static let titles = [
        "SEIZURES", "BETWEEN_SEIZURES", "MEDICATIONS", "MEDICATION_LOGS", "MEDICATION_CHANGES",
        "WELLBEING_ENTRIES", "EEG_SESSIONS", "EEG_ACTIVITIES",
    ]

    static let regimenColumns = [
        "name", "activeIngredient", "form", "formCode", "dose", "unit", "frequency",
        "scheduledTimes", "scheduledDays", "slotDoses", "slotUnits",
    ]

    /// Each block's columns (docs/spec/csv.md#the-file).
    public static let columns: [String: [String]] = [
        "SEIZURES": [
            "id", "date", "time", "timeZone", "profile", "ilae2025Type", "ilae2025Start",
            "ilae2025Remembered", "ilae2025Responded", "ilae2025BilateralTonicClonic",
            "ilae2025Observable", "ilae2025Kind", "lengthSeconds", "recoverySeconds", "auraEnd",
            "seizureEnd", "recoveryEnd", "symptoms", "symptomCodes", "triggers", "triggerCodes",
            "afterFindings", "afterFindingCodes", "afterFindingPlaces", "spread", "spreadCodes",
            "spreadToWholeBody", "warningSecondsBefore",
            "notes", "recordedBy", "status", "autoStopped", "enteredLater", "recordedWhileLocked",
            "video",
        ],
        "BETWEEN_SEIZURES": [
            "id", "date", "time", "symptom", "symptomCode", "places", "placeCodes", "direction",
            "notes", "recordedBy",
        ],
        "MEDICATIONS": [
            "id", "name", "activeIngredient", "form", "formCode", "dose", "unit", "frequency",
            "scheduledTimes", "scheduledDays", "slotDoses", "slotUnits", "rescue",
            "showInEmergency", "reminder", "active", "startedAt", "stoppedAt",
        ],
        "MEDICATION_LOGS": [
            "id", "medicationId", "medication", "takenAt", "scheduledTime", "status", "dose",
            "unit", "note",
        ],
        "MEDICATION_CHANGES": [
            "id", "medicationId", "medication", "type", "effectiveAt", "changedFields",
            "fromDose", "toDose", "note",
        ] + regimenColumns,
        "WELLBEING_ENTRIES": [
            "id", "recordedAt", "day", "mood", "moodCode", "feelings", "feelingCodes", "factors",
            "factorCodes", "notes", "fromHealth",
        ],
        "EEG_SESSIONS": [
            "id", "startTime", "plannedEndTime", "actualEndTime", "durationPreset", "customHours",
            "title", "status", "notes", "recorderOffsetSec",
        ],
        "EEG_ACTIVITIES": [
            "id", "sessionId", "kind", "activity", "activityCode", "customText", "mood",
            "moodCode", "feelings", "feelingCodes", "startTime", "endTime", "durationSec",
            "linkedSeizureId", "symptoms", "symptomCodes", "eventButton", "notes",
        ],
    ]

    // MARK: Cells

    /// The export's formula guard: a `'` before text starting with `=`, `+`, `-` or `@`.
    public static func guarded(_ text: String) -> String {
        guard let first = text.first, "=+-@".contains(first) else { return text }
        return "'" + text
    }

    /// The import's side: trims, then removes exactly the one `'` the export added.
    public static func cleanCell(_ cell: String) -> String {
        let trimmed = cell.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 2, trimmed.first == "'",
            let second = trimmed.dropFirst().first, "=+-@".contains(second)
        {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    /// A cell as written: guarded, and quoted when it holds the delimiter, a quote or a line
    /// break (quotes doubled).
    public static func quoted(_ text: String, delimiter: Character = ",") -> String {
        let value = guarded(text)
        guard value.contains(where: { $0 == delimiter || $0 == "\"" || $0 == "\n" || $0 == "\r" })
        else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// A number as the export writes it: no decimals when whole, `.` as the decimal mark.
    public static func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "" }
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return String(value)
    }

    // MARK: Tokens (docs/spec/csv.md#tokens)

    /// A place: `part` or `part:side` (N8c).
    public static func placeToken(_ place: BodyPlace) -> String {
        place.side.map { "\(place.part):\($0)" } ?? place.part
    }

    public static func parsePlace(_ token: String) -> BodyPlace? {
        let pieces = token.split(separator: ":", maxSplits: 1).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        guard let part = pieces.first, !part.isEmpty else { return nil }
        let side = pieces.count > 1 && !pieces[1].isEmpty ? pieces[1] : nil
        return BodyPlace(part: part, side: side)
    }

    /// Several places, joined by `+`.
    public static func placesToken(_ places: [BodyPlace]) -> String {
        places.map(placeToken).joined(separator: "+")
    }

    public static func parsePlaces(_ token: String) -> [BodyPlace] {
        token.split(separator: "+").compactMap { parsePlace(String($0)) }
    }

    /// `code@places~direction#phase`; each part only when there is one.
    public static func symptomToken(
        code: String, places: [BodyPlace], direction: String? = nil, phase: String?
    ) -> String {
        var token = code
        if !places.isEmpty { token += "@" + placesToken(places) }
        if let direction { token += "~" + direction }
        if let phase, !phase.isEmpty { token += "#" + phase }
        return token
    }

    public struct ParsedSymptom: Sendable, Equatable {
        public var code: String
        public var places: [BodyPlace]
        public var direction: String?
        public var phase: String?
        /// A phase that is not one of the four: kept and reported.
        public var badPhase: String?
    }

    public static func parseSymptom(_ token: String) -> ParsedSymptom {
        var rest = token.trimmingCharacters(in: .whitespaces)
        var phase: String?
        var bad: String?
        if let hash = rest.lastIndex(of: "#") {
            let text = String(rest[rest.index(after: hash)...]).trimmingCharacters(in: .whitespaces)
            rest = String(rest[..<hash])
            if SymptomPhase(rawValue: text) != nil { phase = text } else { bad = text }
        }
        var direction: String?
        if let tilde = rest.lastIndex(of: "~") {
            let text = String(rest[rest.index(after: tilde)...]).trimmingCharacters(
                in: .whitespaces)
            direction = text.isEmpty ? nil : text
            rest = String(rest[..<tilde])
        }
        var places: [BodyPlace] = []
        if let at = rest.firstIndex(of: "@") {
            places = parsePlaces(String(rest[rest.index(after: at)...]))
            rest = String(rest[..<at])
        }
        return ParsedSymptom(
            code: rest.trimmingCharacters(in: .whitespaces), places: places, direction: direction,
            phase: phase, badPhase: bad)
    }

    public static func findingToken(code: String, places: [BodyPlace]) -> String {
        places.isEmpty ? code : code + "@" + placesToken(places)
    }

    public static func parseFinding(_ token: String) -> (code: String, places: [BodyPlace]) {
        let trimmed = token.trimmingCharacters(in: .whitespaces)
        guard let at = trimmed.firstIndex(of: "@") else { return (trimmed, []) }
        return (
            String(trimmed[..<at]).trimmingCharacters(in: .whitespaces),
            parsePlaces(String(trimmed[trimmed.index(after: at)...]))
        )
    }

    /// Several values in one cell are separated by `|`.
    public static func list(_ cell: String) -> [String] {
        cell.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter {
            !$0.isEmpty
        }
    }

    // MARK: Ids (docs/spec/csv.md#ids-duplicates-and-the-report)

    /// SHA-256 of the parts joined by a zero byte, the first 16 bytes as a version-5 UUID.
    public static func derivedId(_ parts: [String]) -> String {
        var bytes = Array(SHA256.hash(data: Data(parts.joined(separator: "\u{0}").utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let chars = Array(hex)
        func slice(_ a: Int, _ b: Int) -> String { String(chars[a..<b]) }
        return
            "\(slice(0, 8))-\(slice(8, 12))-\(slice(12, 16))-\(slice(16, 20))-\(slice(20, 32))"
    }

    public static func isUUID(_ text: String) -> Bool {
        UUID(uuidString: text) != nil
    }

    // MARK: Local times

    static func calendar(_ zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    /// `YYYY-MM-DD` and `HH:MM:SS` of an instant in a zone.
    public static func localParts(_ ms: Int64, zone: TimeZone) -> (date: String, time: String) {
        let c = calendar(zone).dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return (
            String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0),
            String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
        )
    }

    /// `YYYY-MM-DD HH:MM:SS`, local; empty for none.
    public static func localDateTime(_ ms: Int64?, zone: TimeZone) -> String {
        guard let ms else { return "" }
        let parts = localParts(ms, zone: zone)
        return "\(parts.date) \(parts.time)"
    }
}
